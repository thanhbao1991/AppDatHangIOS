import XCTest
@testable import AppDatHangIOS

/// Khách nhập sai SĐT, quán gọi không được → app đang chờ mã hỏi server và hiện câu báo (02/01/2027).
final class SdtKhongDungTests: XCTestCase {
    override func setUp() { super.setUp(); URLProtocol.registerClass(MockURLProtocol.self) }

    override func tearDown() {
        URLProtocol.unregisterClass(MockURLProtocol.self)
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    private func hoi(_ ma: Int, _ json: String) async -> String? {
        MockURLProtocol.handler = { _ in (ma, Data(json.utf8)) }
        return await APIClient.shared.sdtKhongDung("0849496752")
    }

    func test_docCauBao() async {
        let cau = await hoi(200, #"{"isSuccess":true,"message":null,"data":"Bạn vui lòng kiểm tra lại SĐT 0849496752."}"#)
        XCTAssertEqual(cau, "Bạn vui lòng kiểm tra lại SĐT 0849496752.")
    }

    /// Đang chờ quán gọi đọc mã: "Gửi lại mã" kèm câu của máy chủ; gửi được thật / máy chủ cũ thì không có.
    func test_cauGuiLaiMa() async {
        for (truong, mong) in [(#","thongBaoGuiLai":"Zalo không gửi được mã.""#, "Zalo không gửi được mã."), (#","thongBaoGuiLai":null"#, nil), ("", nil)] as [(String, String?)] {
            MockURLProtocol.handler = { _ in (200, Data(#"{"isSuccess":true,"message":"ok","data":{"moPhong":false,"otp":"","boQuaMa":false\#(truong)}}"#.utf8)) }
            let r = await APIClient.shared.guiOtp("0849496752")
            XCTAssertTrue(r.isSuccess)
            XCTAssertEqual(r.data?.thongBaoGuiLai, mong)
        }
    }

    func test_chuaBao_mayChuCu_matMang_khongHienGi() async {
        for (ma, json) in [(200, #"{"isSuccess":true,"message":null,"data":null}"#), (404, ""), (429, ""), (0, "")] {
            let cau = await hoi(ma, json)
            XCTAssertNil(cau, "mã \(ma)")
        }
    }
}
