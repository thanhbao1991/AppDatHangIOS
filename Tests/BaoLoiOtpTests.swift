import XCTest
@testable import AppDatHangIOS

/// 04/12/2026: nhớ bước nhập mã OTP qua lần app bị tắt + biến dùng chung an toàn đa luồng.
final class BaoLoiOtpTests: XCTestCase {
    override func setUp() {
        super.setUp()
        OtpDangCho.xoa()
    }

    override func tearDown() {
        OtpDangCho.xoa()
        super.tearDown()
    }

    func testOtpDangCho_LuuRoiKhoiPhuc_XoaThiHet() {
        XCTAssertNil(OtpDangCho.conHieuLuc())
        OtpDangCho.luu(phone: "0901234567", laDangKy: true)
        let p = OtpDangCho.conHieuLuc()
        XCTAssertEqual(p?.phone, "0901234567")
        XCTAssertEqual(p?.laDangKy, true)
        OtpDangCho.xoa()
        XCTAssertNil(OtpDangCho.conHieuLuc())
    }

    func testBienAnToan_NhieuLuongCungCong_KhongMat() {
        let dem = BienAnToan(0)
        DispatchQueue.concurrentPerform(iterations: 2000) { _ in
            dem.sua { (x: inout Int) -> Void in x += 1 }
        }
        XCTAssertEqual(dem.value, 2000)
    }

    func testBoNhoTam_DocGhiNhieuLuong_KhongVang() {
        DispatchQueue.concurrentPerform(iterations: 500) { i in
            if i % 2 == 0 { BoNhoTam.soLuotConLai = i } else { _ = BoNhoTam.soLuotConLai }
        }
        BoNhoTam.xoa()
        XCTAssertNil(BoNhoTam.soLuotConLai)
    }
}
