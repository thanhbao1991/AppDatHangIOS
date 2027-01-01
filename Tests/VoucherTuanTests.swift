import XCTest
@testable import AppDatHangIOS

/// Vé dưới bục Voucher tuần phải đúng giải máy chủ tính cho từng người, không theo số cột (rà 1.0.28, 01/01/2027).
final class VoucherTuanTests: XCTestCase {
    private let giai = ["-20%", "-15%", "-10%"]

    private func d(_ viTri: Int, _ giaiChu: String?) -> RCDongBangDto {
        RCDongBangDto(viTri: viTri, ten: "K\(viTri)", diem: 100 - viTri, laBan: false, giaiChu: giaiChu, avatarUrl: nil)
    }

    func test_binhThuong_vaTuanChuaAiChoi() {
        XCTAssertEqual(RotChuanView.veTrenBuc([d(1, "-20%"), d(2, "-15%"), d(3, "-10%"), d(4, nil)], giai: giai), ["-20%", "-15%", "-10%"])
        XCTAssertEqual(RotChuanView.veTrenBuc([], giai: giai), ["-20%", "-15%", "-10%"])
        XCTAssertEqual(RotChuanView.veTrenBuc([], giai: []), [])
    }

    /// Hạng 2 chung máy với hạng 1: không có giải, giải dồn cho người kế.
    func test_haiTaiKhoanChungMay_giaiDonChoNguoiKe() {
        XCTAssertEqual(RotChuanView.veTrenBuc([d(1, "-20%"), d(2, nil), d(3, "-15%"), d(4, "-10%")], giai: giai), ["-20%", nil, "-15%"])
        XCTAssertEqual(RotChuanView.veTrenBuc([d(1, "-20%"), d(2, nil)], giai: giai), ["-20%", nil, "-15%"])
    }
}
