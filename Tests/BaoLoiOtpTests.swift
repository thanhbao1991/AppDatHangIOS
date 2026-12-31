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

    /// 31/12/2026: nhập đúng mã rồi app bị tắt → lần mở sau còn nhớ mã để vào thẳng màn đặt mật khẩu.
    func testOtpDangCho_NhoMaDung_GuiLaiThiQuen() {
        OtpDangCho.luu(phone: "0901234567", laDangKy: true)
        XCTAssertNil(OtpDangCho.conHieuLuc()?.maDung)
        let guiLuc = OtpDangCho.conHieuLuc()?.guiLuc
        OtpDangCho.nhoMaDung("1234")
        let p = OtpDangCho.conHieuLuc()
        XCTAssertEqual(p?.maDung, "1234")
        XCTAssertEqual(p?.phone, "0901234567")
        XCTAssertEqual(p?.laDangKy, true)
        XCTAssertEqual(p?.guiLuc, guiLuc, "nhớ mã không được kéo dài hạn của bước đang dở")
        OtpDangCho.luu(phone: "0901234567", laDangKy: true)
        XCTAssertNil(OtpDangCho.conHieuLuc()?.maDung, "gửi lại mã thì mã cũ không còn dùng")
    }

    /// Khách đã đóng màn đăng nhập (xoá bước dở) trong lúc server đang kiểm mã → không được ghi lại.
    func testOtpDangCho_DaXoa_NhoMaDungKhongDungLai() {
        OtpDangCho.nhoMaDung("1234")
        XCTAssertNil(OtpDangCho.conHieuLuc())
    }

    /// Bước dở do bản app cũ lưu (chưa có maDung) vẫn đọc được sau khi cập nhật app.
    func testOtpDangCho_DocDuocBanCu() throws {
        struct BanCu: Encodable { let phone: String; let laDangKy: Bool; let guiLuc: Date }
        let data = try JSONEncoder().encode(BanCu(phone: "0901234567", laDangKy: false, guiLuc: Date()))
        UserDefaults.standard.set(data, forKey: "otpDangCho")
        XCTAssertEqual(OtpDangCho.conHieuLuc()?.phone, "0901234567")
        XCTAssertNil(OtpDangCho.conHieuLuc()?.maDung)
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
