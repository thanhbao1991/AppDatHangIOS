import XCTest
@testable import AppDatHangIOS

/// Chặn URLSession.shared ở tầng URLProtocol (chép mẫu AppQuanLyIOS/Tests/APIClientRefreshTests.swift, đã chạy CI).
/// canInit CHỈ nhận đúng host backend — app chủ tự gọi API lúc khởi động cho tiến trình test, nhận hết thì bắt nhầm
/// traffic lạ (memory feedback_mock_urlprotocol_host_filter). Vì vậy các bài dưới không đếm số request.
final class MockURLProtocol: URLProtocol {
    /// Trả (status, body) cho 1 request — set lại mỗi bài. status <= 0 = giả rớt mạng (URLError.notConnectedToInternet).
    static var handler: ((URLRequest) -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == URL(string: Prefs.apiBase)?.host
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = MockURLProtocol.handler, let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        let (status, data) = handler(request)
        if status <= 0 {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private enum MauTraLoi {
    // khachHangId null: saveSession chỉ ghi khi có — không để lại khoá thongBaoLastSeen lạ cho PrefsTests.
    static let refreshOk = Data("""
    {"isSuccess":true,"message":null,"data":{"thanhCong":true,"message":null,"token":"token-moi","refreshToken":"refresh-moi","khachHangId":null,"tenKhachHang":"Khách Test","avatarUrl":null},"warnings":null}
    """.utf8)
    static let okSauRefresh = Data("""
    {"isSuccess":true,"message":"ok-sau-refresh","data":null,"warnings":null}
    """.utf8)
}

/// 09/12/2026: trước đây xin token mới thất bại VÌ BẤT CỨ LÝ DO GÌ (rớt mạng, máy chủ 5xx/429, Wi-Fi quán cà phê bắt
/// đăng nhập trả trang HTML) đều xoá phiên + đá về màn đăng nhập, bắt khách nhận OTP lại — 30 ngày có 4 lần khách iOS
/// bị đăng xuất dù phiên trên máy chủ còn hiệu lực. Giờ CHỈ đăng xuất khi máy chủ trả lời dứt khoát token không còn
/// hiệu lực (401/400).
final class APIClientRefreshTests: XCTestCase {
    override func setUp() {
        super.setUp()
        URLProtocol.registerClass(MockURLProtocol.self)
        MockURLProtocol.handler = nil
        Prefs.clear()
    }

    override func tearDown() {
        URLProtocol.unregisterClass(MockURLProtocol.self)
        MockURLProtocol.handler = nil
        Prefs.clear()
        super.tearDown()
    }

    /// Đang đăng nhập bằng token hết hạn (API trả 401) → app phải xin token mới; /refresh trả `refreshStatus`.
    private func giaLapTokenHetHan(refreshStatus: Int, refreshBody: Data = Data()) {
        Prefs.token = "token-het-han"
        Prefs.refreshToken = "refresh-con-han"
        MockURLProtocol.handler = { req in
            if req.url?.path == "/api/khachhang-auth/refresh" { return (refreshStatus, refreshBody) }
            if req.value(forHTTPHeaderField: "Authorization") == "Bearer token-het-han" { return (401, Data()) }
            return (200, MauTraLoi.okSauRefresh)
        }
    }

    private func khongDuocBaoHetPhien() -> XCTestExpectation {
        let e = expectation(forNotification: .sessionExpired, object: nil)
        e.isInverted = true
        return e
    }

    func test_refreshRotMang_giuPhien_khongDangXuat() async {
        giaLapTokenHetHan(refreshStatus: -1)
        let hetPhien = khongDuocBaoHetPhien()

        let env = await APIClient.shared.getNapXuInfo()

        await fulfillment(of: [hetPhien], timeout: 0.5)
        XCTAssertFalse(env.isSuccess)
        XCTAssertEqual(env.message, "Không kết nối được server.")
        XCTAssertEqual(Prefs.token, "token-het-han", "rớt mạng lúc xin token mới không được xoá phiên")
        XCTAssertEqual(Prefs.refreshToken, "refresh-con-han")
    }

    func test_refreshMayChuLoi503_giuPhien_khongDangXuat() async {
        giaLapTokenHetHan(refreshStatus: 503)
        let hetPhien = khongDuocBaoHetPhien()

        let env = await APIClient.shared.getNapXuInfo()

        await fulfillment(of: [hetPhien], timeout: 0.5)
        XCTAssertFalse(env.isSuccess)
        XCTAssertEqual(env.message, "Server đang gặp sự cố, vui lòng thử lại sau ít phút.")
        XCTAssertEqual(Prefs.token, "token-het-han")
        XCTAssertEqual(Prefs.refreshToken, "refresh-con-han")
    }

    // Wi-Fi bắt đăng nhập (quán cà phê, khách sạn) trả trang HTML với mã 200 — không phải câu trả lời của máy chủ.
    func test_refreshTraTrangLa_giuPhien_khongDangXuat() async {
        giaLapTokenHetHan(refreshStatus: 200, refreshBody: Data("<html>Dang nhap Wi-Fi</html>".utf8))
        let hetPhien = khongDuocBaoHetPhien()

        let env = await APIClient.shared.getNapXuInfo()

        await fulfillment(of: [hetPhien], timeout: 0.5)
        XCTAssertFalse(env.isSuccess)
        XCTAssertEqual(env.message, "Không kết nối được server.")
        XCTAssertEqual(Prefs.token, "token-het-han")
        XCTAssertEqual(Prefs.refreshToken, "refresh-con-han")
    }

    // Máy chủ từ chối thật (refresh token bị thu hồi/hết hạn/đăng xuất ở máy khác) → vẫn đăng xuất như cũ.
    func test_refreshBiTuChoi401_xoaPhienVaBaoHetPhien() async {
        giaLapTokenHetHan(refreshStatus: 401)
        let hetPhien = expectation(forNotification: .sessionExpired, object: nil)
        // App chủ có thể cùng lúc gọi API bằng token cũ → mỗi lượt chờ chung refresh đều báo hết phiên.
        hetPhien.assertForOverFulfill = false

        let env = await APIClient.shared.getNapXuInfo()

        await fulfillment(of: [hetPhien], timeout: 2)
        XCTAssertFalse(env.isSuccess)
        XCTAssertEqual(env.message, "Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại.")
        XCTAssertNil(Prefs.token)
        XCTAssertNil(Prefs.refreshToken)
    }

    func test_401_refreshThanhCong_tuGoiLaiVoiTokenMoi() async {
        giaLapTokenHetHan(refreshStatus: 200, refreshBody: MauTraLoi.refreshOk)

        let env = await APIClient.shared.getNapXuInfo()

        XCTAssertTrue(env.isSuccess)
        XCTAssertEqual(env.message, "ok-sau-refresh")
        XCTAssertEqual(Prefs.token, "token-moi")
        XCTAssertEqual(Prefs.refreshToken, "refresh-moi")
    }
}
