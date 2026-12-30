import XCTest
@testable import AppDatHangIOS

final class NoiDungTests: XCTestCase {
    // Chưa tải được từ backend vẫn phải có câu mặc định (không để màn trống).
    func test_coCauMacDinh() {
        for k in ["napXuGhiChu", "xoaTaiKhoanMoTa", "hangGhiChu", "hopQuaTaiTro", "chucMungHangTieuDe", "chucMungHangPhu", "chucMungTopTieuDe", "chucMungTopPhu",
                  "shipMienPhiGhiChu", "muaHoGiam", "muaHoGiuVoucher", "tangLuotQuaKhiHoanThanh", "napLanDauTieuDe",
                  "voucherKhongApDung", "donTinhHangGiaiThich", "xuTangKhongTichXu", "sinhNhatDaNhan",
                  "otpNhapMa", "qrNhacNoiDung", "napXuGiuNoiDung", "viXuTang", "viXuNap"] {
            XCTAssertFalse(NoiDung.text(k).isEmpty, k)
        }
        // 17/11/2026 (app gọn gàng): cố ý để trống → màn ẩn dòng đó.
        for k in ["napLanDauMoTa", "otpGhiChu", "viXuTangPhu", "viXuNapPhu"] {
            XCTAssertEqual(NoiDung.text(k), "", k)
        }
        XCTAssertTrue(NoiDung.hopQuaTaiTro.contains("Apple"))
        XCTAssertEqual(NoiDung.text("khongCo"), "")
        // {noiDung} để app thay mã nạp riêng của khách
        XCTAssertTrue(NoiDung.text("napXuGiuNoiDung").contains("{noiDung}"))
    }

    // Thứ tự ngăn tab Ưu đãi do máy chủ gửi (27/12/2026): mã lạ/trùng bỏ qua, thiếu thì thêm cuối — không bao giờ mất ngăn.
    func test_thuTuNganUuDai() {
        typealias N = UuDaiVoucherView.Ngan
        XCTAssertEqual(N.theoThuTu("uuDai,troChoi,voucher"), [.uuDai, .troChoi, .voucher])
        XCTAssertEqual(N.theoThuTu("troChoi, la,troChoi"), [.troChoi, .uuDai, .voucher])
        XCTAssertEqual(N.theoThuTu(""), [.uuDai, .voucher, .troChoi])
        // Sưu tập (31/12/2026): chỉ hiện khi máy chủ gửi mã.
        XCTAssertEqual(N.theoThuTu("uuDai,troChoi,suuTap,voucher"), [.uuDai, .troChoi, .suuTap, .voucher])
    }
}
