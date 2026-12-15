import XCTest
@testable import AppDatHangIOS

/// 15/12/2026: máy ảo iPhone (chỉ CI dùng) không được gửi báo lỗi lên máy chủ thật. UI test giết app giữa các bài từng
/// làm "Cần xử lý" báo nhầm "1 khách bị văng app liên tục" (máy x86_64, bản 1.0.21 (1)). Unit test chạy trên máy ảo nên
/// kiểm được: bỏ điều kiện `BaoLoi.laMayAo` thì bài này đỏ.
final class BaoLoiMayAoTests: XCTestCase {
    func testMayAo_CoBaoLoiDangCho_KhongGuiRequestNao() async throws {
        try XCTSkipUnless(BaoLoi.laMayAo, "Chỉ kiểm được khi chạy trên máy ảo")
        let soLanGui = BienAnToan(0)
        URLProtocol.registerClass(MockURLProtocol.self)
        MockURLProtocol.handler = { req in
            if req.url?.path.hasSuffix("/dat-hang/bao-loi") == true {
                soLanGui.sua { (n: inout Int) -> Void in n += 1 }
            }
            return (200, Data())
        }
        defer {
            URLProtocol.unregisterClass(MockURLProtocol.self)
            MockURLProtocol.handler = nil
            // Báo lỗi giả vẫn nằm trong hàng chờ (máy ảo không gửi) — xoá khỏi bộ nhớ máy cho sạch.
            UserDefaults.standard.removeObject(forKey: "baoLoi.hangCho")
        }

        BaoLoi.them(loai: "crash", tomTat: "báo lỗi giả của unit test")
        await BaoLoi.gui()

        XCTAssertEqual(soLanGui.value, 0)
    }
}
