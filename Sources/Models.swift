import Foundation
import SwiftUI

// Port 1:1 từ src/api.ts (bản RN cũ, xem lịch sử git trước commit chuyển native) — field name phải
// khớp tuyệt đối JSON backend trả về (không có CodingKeys riêng, tên property Swift = tên field JSON).

/// Giờ mở/đóng cửa quán — xem GamificationConfig.GioMoCua/GioDongCua bên Backend.
struct GioMoBanDto: Decodable {
    // Phút trong ngày + câu báo do máy chủ gửi (30/12/2026: quán bán 6h30–21h30).
    let tuPhut: Int
    let denPhut: Int
    let cauDongCua: String
    // Hotline quán — nút "Liên hệ nhân viên để huỷ đơn" (OrderDetailView) dùng gọi điện, staff chỉnh
    // qua AppQuanLyIOS (GamificationConfig), 2026-09-28.
    let hotlineQuan: String

    /// So theo giờ VN thật (Asia/Ho_Chi_Minh), không phải giờ hệ thống máy khách — phòng trường hợp
    /// máy đặt sai múi giờ. Server vẫn là nơi chặn thật (DatMonAsync); đây chỉ để hiện banner/khoá
    /// nút sớm cho UX, không phải chốt chặn duy nhất.
    var dangMoCua: Bool {
        let cal = Calendar(identifier: .gregorian)
        var vn = cal
        vn.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        let luc = vn.dateComponents([.hour, .minute], from: Date())
        let phut = (luc.hour ?? 0) * 60 + (luc.minute ?? 0)
        return phut >= tuPhut && phut < denPhut
    }
}

struct ApiEnvelope<T: Decodable>: Decodable {
    let isSuccess: Bool
    let message: String?
    let data: T?
    let warnings: [String]?
}

struct ActionResult { let success: Bool; let message: String? }

// ---- Auth ----

struct LoginRequest: Encodable { let soDienThoai: String; let matKhau: String; let thietBi: String?; let nenTang: String?; let thietBiId: String? }
struct OtpConfirmRequest: Encodable { let soDienThoai: String; let otp: String; let matKhau: String; let tenHienThi: String?; let thietBi: String?; let nenTang: String?; let thietBiId: String? }
struct RefreshRequest: Encodable { let refreshToken: String; let thietBi: String?; let nenTang: String?; let thietBiId: String? }

struct KhachHangLoginResponse: Decodable {
    let thanhCong: Bool?
    let message: String?
    let token: String?
    let refreshToken: String?
    let khachHangId: String?
    let tenKhachHang: String?
    let avatarUrl: String?
}

enum LoginResult {
    case success(KhachHangLoginResponse)
    case rejected(String)
    case networkError
}

struct PhienDangNhapKhachHang: Decodable, Identifiable {
    let id: String
    let thietBi: String?
    let nenTang: String?
    let ngayTao: String
    let hetHan: String
    let laThietBiHienTai: Bool
}

// ---- Catalog ----

struct SanPhamBienThe: Decodable, Identifiable, Hashable {
    let id: String
    let tenBienThe: String
    let giaBan: Double
    let macDinh: Bool
}

/// Equatable: cột món (CotMonView) so dữ liệu để biết khi nào phải vẽ lại ô đang hiện.
struct SanPham: Decodable, Identifiable, Equatable {
    let id: String
    let ten: String
    let ngungBan: Bool
    let nhomSanPhamId: String?
    let hinhAnh: String?
    let bienThe: [SanPhamBienThe]
    let timKiem: String?
    let storeFoodId: Int?
    let khongLenStore: Bool
    /// Nhân viên đánh dấu thủ công qua Desktop — hiện trong dải "Món quán đề xuất" đầu tab Thực đơn.
    let noiBat: Bool
    /// Ảnh ly tách nền (app tự vẽ nền theo theme, xem AnhMonView) — nil nếu món chưa có.
    var hinhAnhCat: String? = nil
}

struct NhomSanPham: Decodable, Identifiable, Equatable { let id: String; let ten: String }
/// Danh sách tên đường dùng gợi ý khi khách gõ địa chỉ giao hàng — cùng nguồn TenDuong Desktop dùng
/// cho TenDuongBox (nhân viên tạo đơn), xem CheckoutView.diaChiSuggestions.
struct ToaDoDiaChi: Decodable {
    let lat: Double; let long: Double
    /// khu-vuc: true = đầu hẻm ("Hẻm N đường X" ≈ số N) → vẽ ghim mờ (19/12/2026). Backend cũ không gửi → nil.
    var dauHem: Bool? = nil
}
struct TenDuong: Decodable, Identifiable { let id: String; let ten: String }

/// Dịp lễ đang trang trí app (màu/câu chúc) — nguồn DUY NHẤT là voucher lễ tết tương ứng ở Backend
/// (DipLeDto), KHÔNG tự tính ngày ở client nữa (tránh lệch ngày giữa app trang trí và voucher giảm
/// giá thật). ma quyết định màu/emoji (xem SeasonalTheme), ten/moTa dùng làm câu chúc banner — sửa ở
/// AppQuanLyIOS (Voucher) là app tự đổi theo. Xem APIClient.getDipLe.
struct DipLe: Codable, Equatable {
    let ma: String
    let ten: String
    let moTa: String?
    /// Hạng tối thiểu để dùng voucher của dịp (vd "Bạc") — xem SeasonalEvent.bannerSubtitle.
    var hangToiThieu: String?
    /// Đường dẫn ảnh màn chào (kèm ?v=hash) — xem ManChaoCache. Chỉ có ở /dip-le/hien-thi.
    var anhManChao: String?
    /// Dịp này có đổi icon không — app đổi icon SAU màn chào nếu icon trên máy chưa khớp (xem SeasonalEvent.doiIconSauManChao).
    var doiIcon: Bool?
    /// "yyyy-MM-ddT..." — bản lưu máy quá ngày này thì bỏ (xem SeasonalEvent.dipLuuMay).
    var ngayKetThuc: String?
}

/// Server quyết định icon + giao diện dịp lễ hôm nay (DipLeLich ở Backend, cửa sổ trước/sau lễ khác nhau
/// nên 2 thứ có thể là 2 dịp khác nhau). maIcon nil = icon quán, trừ khi giuIcon (khoảng trống ngắn giữa 2
/// dịp) — khi đó máy đang hiện icon nào cứ giữ.
struct DipLeHienThi: Decodable, Equatable {
    let maIcon: String?
    var giuIcon: Bool = false
    let giaoDien: DipLe?
    /// Ảnh màn chào của dịp đang có icon (tải sẵn trước ngày giao diện) — xem ManChaoCache.
    var anhManChaoIcon: String?

    private enum CodingKeys: String, CodingKey { case maIcon, giuIcon, giaoDien, anhManChaoIcon }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        maIcon = try c.decodeIfPresent(String.self, forKey: .maIcon)
        giuIcon = try c.decodeIfPresent(Bool.self, forKey: .giuIcon) ?? false
        giaoDien = try c.decodeIfPresent(DipLe.self, forKey: .giaoDien)
        anhManChaoIcon = try c.decodeIfPresent(String.self, forKey: .anhManChaoIcon)
    }
}

/// Voucher khả dụng cho khách hiện tại — chỉ những cái ĐANG đủ điều kiện (xem
/// DatHangService.GetVoucherKhaDungAsync), không có dieuKien/dangHoatDong vì đó là chi tiết nội bộ.
struct Voucher: Codable, Identifiable, Equatable {
    let id: String
    /// Tên/mô tả đã bỏ mức giảm (chỉ ở /voucher/chon — sheet "Chọn voucher", khối trái thẻ đã ghi mức giảm). nil = dùng ten/moTa.
    var tenNgan: String?
    var moTaNgan: String?
    let ma: String
    let ten: String
    let moTa: String?
    let soTienGiam: Double
    // "SoTien" (mặc định) | "PhanTram" — xem VoucherLoaiGiam bên Backend.
    var loaiGiam: String = "SoTien"
    var phanTramGiam: Double?
    // Trần giảm tối đa — chỉ có ý nghĩa khi loaiGiam == "PhanTram". Xem VoucherEntity.GiamToiDa.
    var giamToiDa: Double?
    var donToiThieu: Double?
    /// Bậc giảm theo giá trị đơn, thấp → cao — nil = voucher một mức. Xem VoucherBacGiam bên Backend.
    var bacGiam: [VoucherBac]?
    // Số ly (dòng đồ uống, không tính topping) tối thiểu — chỉ có ý nghĩa khi DieuKien=SoLuongToiThieu
    // nội bộ. nil với voucher loại khác. Xem VoucherKhaDungDto.SoLuongToiThieu.
    var soLuongToiThieu: Int?
    // true khi voucher CHỈ dùng được khi giỏ có ít nhất 1 dòng Size L (DieuKien=UpsizeMonMoi nội bộ) —
    // KHÔNG ảnh hưởng số tiền giảm (vẫn cố định soTienGiam như voucher thường), chỉ để CheckoutView tự
    // ẩn voucher này khi giỏ hàng không có Size L. Xem VoucherKhaDungDto.ChiApDungKhiCoSizeL.
    var chiApDungKhiCoSizeL: Bool = false
    // true khi voucher CHỈ dùng được khi giỏ có ít nhất 1 dòng Size XL (DieuKien=UpsizeXL nội bộ) —
    // cùng cách hoạt động chiApDungKhiCoSizeL, chỉ khác biến thể yêu cầu. Xem
    // VoucherKhaDungDto.ChiApDungKhiCoSizeXL.
    var chiApDungKhiCoSizeXL: Bool = false
    // true khi voucher CHỈ dùng được khi giỏ có ít nhất 1 dòng topping (DieuKien=ToppingMienPhi nội
    // bộ) — KHÔNG ảnh hưởng số tiền giảm (vẫn cố định soTienGiam như voucher thường, khớp
    // UpsizeMonMoi). Xem VoucherKhaDungDto.ChiApDungKhiCoTopping.
    var chiApDungKhiCoTopping: Bool = false
    // true khi voucher CHỈ dùng được khi giỏ có ít nhất 1 dòng SẢN PHẨM khách CHƯA TỪNG đặt trước đây
    // (DieuKien=MonMoiTraiNghiem nội bộ) — cần đối chiếu sanPhamId từng dòng giỏ với danh sách
    // APIClient.getSanPhamDaTungDat() (CheckoutView tự tải), KHÔNG chỉ nhìn giỏ hiện tại như 2 cờ trên.
    // Xem VoucherKhaDungDto.ChiApDungKhiCoMonMoi.
    var chiApDungKhiCoMonMoi: Bool = false
    // true khi voucher CHỈ dùng được cho đơn tạo từ nút "Đặt lại" (DieuKien=DatLai nội bộ) — khác 3 cờ
    // trên (đều nhìn giỏ hàng hiện tại), cờ này CheckoutView tự biết ngay từ cart.laDatLai, không cần
    // tải thêm dữ liệu gì. Xem VoucherKhaDungDto.ChiApDungKhiDatLai.
    var chiApDungKhiDatLai: Bool = false
    /// Câu hỏi khi giỏ nhỏ hơn giá trị voucher (phần dư mất) — nil = không hỏi. Xem CartStore.tienDuVoucher.
    var canhBaoDu: VoucherCanhBaoDu?

    /// Số tiền giảm thực tế cho đơn hiện tại — PhanTram tính trên tổng tiền hàng (làm tròn LÊN hàng
    /// nghìn đồng rồi chặn trần giamToiDa), SoTien (kể cả UpsizeMonMoi/ToppingMienPhi) thì cố định
    /// soTienGiam — khớp DatHangService.TinhSoTienGiam bên Backend.
    func soTienGiamThucTe(tongTienHang: Double, cartItems: [CartItem] = []) -> Double {
        if let bacGiam, !bacGiam.isEmpty { return bacGiam.last { $0.donTu <= tongTienHang }?.giam ?? 0 }
        guard loaiGiam == "PhanTram" else { return soTienGiam }
        let giam = ceil(tongTienHang * (phanTramGiam ?? 0) / 100 / 1000) * 1000
        if let giamToiDa, giamToiDa > 0 { return min(giam, giamToiDa) }
        return giam
    }

    /// Mức giảm cao nhất — voucher theo bậc lấy bậc trên cùng.
    var mucCaoNhat: Double { bacGiam?.map(\.giam).max() ?? soTienGiam }

    /// Nhãn giảm giá dạng RATE (không phải tiền quy đổi cho 1 đơn cụ thể) — khớp
    /// VoucherCuaToi.nhanGiamGia, dùng làm headline ở sheet "Chọn voucher" (CheckoutView) để cùng 1
    /// voucher không hiện 2 con số khác nhau giữa tab Voucher và lúc đặt hàng.
    var nhanGiamGia: String {
        loaiGiam == "PhanTram" ? "-\(Int(phanTramGiam ?? 0))%" : "-\(formatTien(mucCaoNhat))"
    }

    /// "Tối đa Xđ" khi voucher % có trần giảm — khớp VoucherCuaToi.nhanGiamToiDa, hiện Y HỆT tab
    /// Voucher (không hiện số tiền quy đổi riêng cho đơn hiện tại).
    var nhanGiamToiDa: String? {
        if let bacGiam, !bacGiam.isEmpty { return chu("Tối đa, tuỳ đơn") }
        guard loaiGiam == "PhanTram", let giamToiDa, giamToiDa > 0 else { return nil }
        return chu("Tối đa \(formatTien(giamToiDa))")
    }

    /// Giá trị giảm THAM KHẢO (không phụ thuộc giỏ hàng hiện tại) — khớp công thức
    /// VoucherCuaToi.giaTriGiamThamKhao, dùng làm khoá sắp xếp DỰ PHÒNG ở VoucherPickerSheet cho
    /// voucher KHÔNG có donToiThieu (topping/upsize/đặt lại...) khi chưa đủ điều kiện.
    var giaTriGiamThamKhao: Double {
        loaiGiam == "PhanTram" ? (giamToiDa ?? 0) : mucCaoNhat
    }
}

/// Voucher của tài khoản cho tab Ưu đãi — CẢ đã dùng lẫn chưa, khác Voucher (chỉ còn dùng được) ở
/// CheckoutView. Xem DatHangService.GetVoucherCuaToiAsync.
/// GET /dat-hang/voucher/chon — sheet "Chọn voucher": thứ tự nhóm, thứ tự voucher và dòng lý do do backend quyết định
/// (chủ quán 2026-11-17: đổi thứ tự không phải đẩy app). Xem VoucherChonDto bên Backend.
struct VoucherChon: Codable {
    var thuTuNhom: [String] = []
    /// Thứ tự toàn bộ voucher (Id) — dùng khi thuTuNhom = ["tatCa"] (không chia nhóm, xếp đúng thứ tự kéo-thả ở AppQuanLyIOS).
    var thuTuId: [String]?
    var khaDung: [Voucher] = []
    var chuaDung: [VoucherCuaToi] = []
    /// Voucher đã dùng hẳn (server từ 22/11/2026; bản server cũ không có).
    var daDung: [VoucherCuaToi]?
}

/// "Voucher dư 14.000đ sẽ mất — Bạn có muốn để dành không?" (chủ quán 28/12/2026). Câu chữ do backend gửi (VoucherCanhBaoDu.cs),
/// {tien} = phần dư, app tự thay. hanCuoi = hôm nay hết hạn: nút đầu là "Thêm món" (về giỏ, giữ voucher) thay vì "Để dành".
struct VoucherCanhBaoDu: Codable, Equatable {
    let tieuDe: String
    let noiDung: String
    let nutDeDanh: String
    let nutVanDung: String
    var hanCuoi: Bool?
}

/// 1 bậc của voucher giảm theo giá trị đơn ("Voucher Tết", chủ quán 28/12/2026): đơn từ donTu thì giảm giam.
struct VoucherBac: Codable, Equatable {
    let donTu: Double
    let giam: Double
}

struct VoucherCuaToi: Codable, Identifiable {
    let id: String
    /// Tên/mô tả đã bỏ mức giảm (chỉ ở /voucher/chon — sheet "Chọn voucher", khối trái thẻ đã ghi mức giảm). nil = dùng ten/moTa.
    var tenNgan: String?
    var moTaNgan: String?
    var thuTu: Int?
    let ma: String
    let ten: String
    let moTa: String?
    let soTienGiam: Double
    var loaiGiam: String = "SoTien"
    var phanTramGiam: Double?
    var giamToiDa: Double?
    var donToiThieu: Double?
    /// Bậc giảm theo giá trị đơn, thấp → cao — nil = voucher một mức. Xem VoucherBacGiam bên Backend.
    var bacGiam: [VoucherBac]?
    let daSuDung: Bool
    // Có giá trị (vd 2) khi voucher cho phép dùng NHIỀU HƠN 1 lần/tài khoản (UpsizeMonMoi/
    // ToppingMienPhi) — nil với voucher loại khác (1 lần hoặc không giới hạn).
    var soLanToiDa: Int?
    // Số lần ĐÃ dùng — chỉ có ý nghĩa khi soLanToiDa != nil.
    var soLanDaDung: Int?
    // true = voucher CHƯA tới ngày bắt đầu, server gửi kèm để khách BIẾT TRƯỚC (vd voucher dịp lễ
    // hiện trước vài ngày). KHÔNG dùng được — server vẫn từ chối áp dụng, nên hiện dạng xem trước.
    var chuaBatDau: Bool = false
    // Ngày bắt đầu có hiệu lực, chuỗi ISO — server chỉ gửi khi chuaBatDau = true. Để String chứ KHÔNG
    // để Date: app dùng JSONDecoder() trần (không set dateDecodingStrategy) nên Date sẽ decode hỏng,
    // mà hỏng 1 field là hỏng CẢ struct -> mất sạch danh sách voucher. Mọi field ngày khác trong file
    // này cũng là String vì lý do đó.
    var ngayBatDau: String?
    /// Giải thích ngắn cần làm gì để mở khoá — chỉ có giá trị ở danh sách "Sắp có"
    /// (APIClient.getVoucherSapCo), nil với voucher đã liên quan tới khách (getVoucherCuaToi).
    var lyDoChuaKhaDung: String?
    /// Hạng tối thiểu yêu cầu (vd "Bạc") — nil = không giới hạn hạng. Thêm 2026-10-04 cùng đợt gắn
    /// HangToiThieu cho voucher lễ tết/sinh nhật, để card tự hiện nhãn "Yêu cầu hạng X trở lên" thay vì
    /// khách không biết vì sao voucher chưa dùng được dù đã tới ngày (xem VoucherTicketCard.hangYeuCau).
    var hangToiThieu: String?
    /// Voucher quà sinh nhật — màn chúc mừng sinh nhật (ChucMungSinhNhatView). nil với backend cũ.
    var laSinhNhat: Bool?

    /// Giá trị giảm THAM KHẢO để sắp xếp (không phải số tiền giảm thực tế cho 1 đơn cụ thể — tab
    /// Voucher không có ngữ cảnh giỏ hàng như VoucherPickerSheet) — PhanTram dùng trần giamToiDa (số
    /// tiền tối đa khách có thể được giảm, đã hiện sẵn ở nhãn "Tối đa Xđ" trên card), SoTien dùng thẳng
    /// soTienGiam.
    var giaTriGiamThamKhao: Double {
        loaiGiam == "PhanTram" ? (giamToiDa ?? 0) : mucCaoNhat
    }

    /// "Từ 23/09" — nhãn cho voucher chưa tới ngày, nil với voucher dùng được ngay.
    var nhanSapDienRa: String? {
        guard chuaBatDau, let ngayBatDau else { return nil }
        let inF = DateFormatter()
        inF.dateFormat = "yyyy-MM-dd"
        inF.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
        guard let date = inF.date(from: String(ngayBatDau.prefix(10))) else { return nil }
        let out = DateFormatter()
        out.dateFormat = "dd/MM"
        out.locale = Locale(identifier: "vi_VN")
        return chu("Từ \(out.string(from: date))")
    }

    /// "Dùng được tối đa 2 lần/tài khoản" hoặc "Đã dùng 1/2 lần" — chỉ có khi soLanToiDa != nil.
    var nhanSoLan: String? {
        guard let soLanToiDa else { return nil }
        let daDung = soLanDaDung ?? 0
        return daDung > 0 ? chu("Đã dùng \(daDung)/\(soLanToiDa) lần") : chu("Dùng được tối đa \(soLanToiDa) lần/tài khoản")
    }

    /// Mức giảm cao nhất — voucher theo bậc lấy bậc trên cùng.
    var mucCaoNhat: Double { bacGiam?.map(\.giam).max() ?? soTienGiam }

    /// Nhãn giảm giá cho tab Ưu đãi — không có đơn cụ thể để tính số tiền thật cho voucher %,
    /// nên hiện "-X%" thay vì "-0đ" (khớp cách AppQuanLyIOS hiện cho staff).
    var nhanGiamGia: String {
        loaiGiam == "PhanTram" ? "-\(Int(phanTramGiam ?? 0))%" : "-\(formatTien(mucCaoNhat))"
    }

    /// "Tối đa Xđ" khi voucher % có trần giảm — nil khi không áp dụng (SoTien hoặc không giới hạn).
    var nhanGiamToiDa: String? {
        if let bacGiam, !bacGiam.isEmpty { return chu("Tối đa, tuỳ đơn") }
        guard loaiGiam == "PhanTram", let giamToiDa, giamToiDa > 0 else { return nil }
        return chu("Tối đa \(formatTien(giamToiDa))")
    }
}
struct Topping: Decodable, Identifiable { let id: String; let ten: String; let gia: Double; let ngungBan: Bool }

// ---- Đặt món ----

struct DatMonToppingItem: Encodable { let toppingId: String; let soLuong: Int }
struct DatMonItem: Encodable {
    let sanPhamBienTheId: String; let soLuong: Int; let ghiChu: String?; let toppings: [DatMonToppingItem]
    /// Tiền "Pha kèm" app đang hiện cho dòng này (nil = không) — server kiểm lại, hết giờ thì báo HET_PHA_KEM.
    var giamPhaKem: Double? = nil
}

/// GET /dat-hang/uu-dai-sap-toi — tab "Event" ở dải đề xuất (28/12/2026): tên tab, thứ tự, chữ đều do server gửi.
struct UuDaiSapToi: Decodable, Equatable {
    struct Dong: Decodable, Equatable {
        let ngay: String   // "06/02" — nhãn góc trên trái hình
        let nhan: String   // "-15%" / "Đến 30K" — nhãn góc dưới phải hình
        let ten: String
        let moTa: String   // chạm thẻ mới hiện
        let hinhAnh: String?
    }
    let tieuDe: String
    let uuDai: [Dong]
}

/// GET /dat-hang/menu/pha-kem — xem PhaKemStore.
struct PhaKemMon: Decodable {
    let sanPhamId: String; let giamGia: Double; let conGiay: Int
    /// Số ly tối đa được giảm mỗi đơn (server 15/12/2026; server cũ không gửi → mặc định 2).
    let toiDaLyMoiDon: Int?
}
struct DatMonRequest: Encodable {
    let items: [DatMonItem]
    let ghiChu: String?
    let diaChiText: String
    let soDienThoaiText: String?
    let deliveryLat: Double?
    let deliveryLong: Double?
    /// Khách tự kéo ghim / bấm "Dùng vị trí hiện tại" — backend mới được cập nhật toạ độ địa chỉ đã lưu.
    let ghimDoKhachChinh: Bool
    let clientOrderId: String?
    let nhanTaiQuan: Bool
    let dungVi: Bool
    let hinhThucThanhToan: String?
    let voucherId: String?
    /// Giỏ hàng hiện tại đến từ nút "Đặt lại" (tab Hoá đơn) — dùng cho voucher DieuKien=DatLai. Xem
    /// CartStore.laDatLai/markDatLai().
    let laDatLai: Bool
    /// Shipper bấm "Mua hộ" — server tự kiểm tra shipper, ép nhận tại quán, giảm 5% (hoặc voucher nếu lớn hơn).
    let muaHo: Bool
}
struct DatMonResponse: Decodable { let id: String; let thanhTien: Double }

/// Thay hẳn WebView nhúng trang HTML thanh toán — xem ThanhToanInfoDto (backend)/ThanhToanView.
struct ThanhToanInfoDto: Decodable {
    let amount: Double
    let billAddInfo: String
    let bankName: String
    let bankAccountNo: String
    let bankAccountName: String
    let bankAppCode: String
    let tenKhachHangText: String?
}

/// Màn Nạp Xu (GET /dat-hang/nap-xu) — gói cố định + nội dung chuyển khoản riêng của khách. Backend chỉ
/// cộng Xu khi số tiền về ĐÚNG 1 gói (NapXuService), nên QR luôn khoá sẵn số tiền của gói.
struct NapXuInfoDto: Decodable {
    let maNap: String
    let noiDungChuyenKhoan: String
    let bankName: String
    let bankAccountNo: String
    let bankAccountName: String
    let bankAppCode: String
    /// Khách chưa nạp lần nào — các gói đã tính sẵn x2 Xu tặng. Optional: backend cũ chưa có field này.
    let lanDau: Bool?
    let goi: [GoiNapXu]
}

struct GoiNapXu: Decodable, Hashable {
    let soTien: Double
    let phanTramTang: Int
    let soXuTang: Double
    let tongXuNhan: Double
}

struct UocTinhShipRequest: Encodable { let lat: Double; let long: Double; let tongTienDon: Double; let soLuong: Int }
struct TuyenDuongPoint: Decodable { let lat: Double; let long: Double }
struct UocTinhShip: Decodable {
    // Backend LUÔN trả giá trị từ 2026-09-14 (không còn mốc "đơn đủ lớn thì miễn phí bất kể xa gần"
    // bỏ qua OSRM) — vẫn để optional cho an toàn kiểu dữ liệu, xem DatHangService.UocTinhPhiShip.
    let khoangCachKm: Double?
    let phiShip: Double
    let shopLat: Double
    let shopLong: Double
    let tuyenDuong: [TuyenDuongPoint]?
    /// Km miễn phí theo kiểu cũ (không còn ảnh hưởng phí ship cố định) — giữ field để decode.
    /// PHẢI để optional: field mới thêm 2026-10-01, nếu app build này chạy trước khi Backend deploy
    /// bản có field này thì JSON thiếu field — optional tránh decode cả response bị lỗi (trước đây
    /// từng có incident key reorder/field thiếu làm vỡ toàn bộ parse).
    let kmMienPhi: Double?
    /// Tách kmMienPhi thành phần theo ly + phần theo hạng (backend mới trả; bản cũ thì nil).
    let kmTheoLy: Double?
    let kmTheoHang: Double?
    /// Phí ship GỐC (coi như không có ưu đãi miễn phí) — hiện gạch ngang cạnh phiShip thật. Cùng lý
    /// do optional như kmMienPhi ở trên.
    let phiShipGoc: Double?
    /// Hạng THÁNG TRƯỚC thực sự dùng để cộng km vào kmMienPhi — KHÁC hạng hiện tại
    /// (KhachHangSession.shared.hang). PHẢI dùng field này khi nói về lý do miễn phí, không dùng
    /// hạng hiện tại (phát hiện 2026-10-01: khách hạng tháng trước khác hạng tháng này, hiện nhầm
    /// hạng gây khó hiểu dù số km/tiền vẫn tính đúng).
    let hangThangTruoc: String?
}

struct DonHangKhachItemTopping: Decodable, Identifiable, Hashable {
    let toppingId: String
    let ten: String
    let gia: Double
    let soLuong: Int
    var id: String { toppingId }
}

struct DonHangKhachItem: Decodable, Identifiable, Hashable {
    let sanPhamBienTheId: String
    let tenSanPham: String
    let tenBienThe: String
    let soLuong: Int
    let donGia: Double
    let ghiChu: String?
    let toppings: [DonHangKhachItemTopping]
    let hinhAnh: String?
    // SanPham gốc (khác sanPhamBienTheId là biến thể/size) — giữ lại khi "Đặt lại" để voucher
    // MonMoiTraiNghiem tự kiểm tra đúng "món mới" ở giỏ hàng mới. nil nếu dòng cũ chưa gắn.
    let sanPhamId: String?
    var id: String { sanPhamBienTheId }
}

enum TrangThaiDon: String, Decodable, Hashable, CaseIterable {
    // "Huy" thêm 2026-09-23 — khách tự huỷ đơn (HuyDonAsync bên Backend, chỉ cho phép khi quán CHƯA
    // xác nhận). Đơn gốc đã bị XOÁ CỨNG khỏi HoaDons (hoàn tồn kho), backend dựng lại DTO này từ
    // snapshot AuditLogs.Detail (xem GetDonDaHuyAsync) — field vẫn đủ để hiện card + chi tiết, chỉ
    // KHÔNG có action "Đặt lại"/"Thanh toán" ý nghĩa (xem OrderStatusView.actionRow).
    // "DaGiao" thêm 04/12/2026: Esc + 30 phút = Đã giao; Đã giao + đủ tiền/ghi nợ = Hoàn tất. Backend chỉ
    // gửi "DaGiao" khi app báo hỗ trợ (?coDaGiao=true ở APIClient.getDonCuaToi).
    case choXacNhan = "ChoXacNhan", daXacNhan = "DaXacNhan", dangGiao = "DangGiao", daGiao = "DaGiao", hoanTat = "HoanTat", huy = "Huy"

    /// Giá trị lạ (server thêm trạng thái mới sau này) không được làm hỏng cả danh sách đơn — rơi về
    /// "Đang chuẩn bị" thay vì ném lỗi decode.
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = TrangThaiDon(rawValue: raw) ?? .daXacNhan
    }

    var nhan: String {
        switch self {
        case .choXacNhan: return chu("Chờ quán xác nhận")
        case .daXacNhan: return chu("Đang chuẩn bị")
        case .dangGiao: return chu("Đang giao")
        case .daGiao: return chu("Đã giao")
        case .hoanTat: return chu("Hoàn tất")
        case .huy: return chu("Đã huỷ")
        }
    }

    /// Nhãn NGẮN 1-2 chữ riêng cho stepper NGANG kiểu Long Châu (OrderDetailView.timeline, tham khảo
    /// ảnh chụp 2026-09-28) — `nhan` (đầy đủ) quá dài để nhét vừa 4 cột ngang trên màn hình điện
    /// thoại, chỉ dùng nhanNgan ở đúng chỗ này, mọi nơi khác (badge trạng thái card đơn...) vẫn dùng
    /// `nhan` như cũ.
    var nhanNgan: String {
        switch self {
        case .choXacNhan: return chu("Đặt hàng")
        case .daXacNhan: return chu("Đã xác nhận")
        case .dangGiao: return chu("Đang giao")
        case .daGiao: return chu("Đã giao")
        case .hoanTat: return chu("Hoàn tất")
        case .huy: return chu("Đã huỷ")
        }
    }

    var mau: Color {
        switch self {
        case .choXacNhan: return Theme.warning
        // Cố định navy (giá trị Theme.primary GỐC trước khi đổi theo hạng khách 2026-09-16) — màu
        // trạng thái đơn phải cố định như 3 trạng thái khác, không được ăn theo Theme.primary nữa vì
        // giờ nó đổi theo hạng (vàng/đen/xám...), làm badge "Đã xác nhận" lẫn với màu CTA/hạng.
        case .daXacNhan: return Color(red: 0x1E / 255, green: 0x4E / 255, blue: 0x8C / 255)
        case .dangGiao: return Color(red: 0x19 / 255, green: 0x76 / 255, blue: 0xD2 / 255)
        case .daGiao: return Color(red: 0x00 / 255, green: 0x89 / 255, blue: 0x7B / 255) // teal — giao rồi, chờ thu đủ tiền
        case .hoanTat: return Theme.success
        case .huy: return Theme.textFaint
        }
    }

    /// Nhóm 3 tab: Đang xử lý/Đang giao/Đã giao. Đơn "Đã huỷ" KHÔNG còn tab riêng (bỏ 2026-09-28,
    /// feedback "tab đơn hàng bỏ mục đã huỷ đi") — trả về nil để filteredOrders (OrderStatusView) tự
    /// loại khỏi mọi tab, đơn huỷ chỉ còn xem được qua link trực tiếp (thông báo/chi tiết cũ) nếu có.
    /// "Đang xử lý" gộp choXacNhan+daXacNhan (chưa giao), vì khách không cần phân biệt kỹ 2 bước nội
    /// bộ đó ở tầng lọc nhanh — bấm vào card vẫn thấy đúng nhãn "Chờ quán xác nhận"/"đang chuẩn bị".
    var nhom: NhomDonHang? {
        switch self {
        case .choXacNhan, .daXacNhan: return .dangXuLy
        case .dangGiao: return .dangGiao
        case .daGiao, .hoanTat: return .daGiao
        case .huy: return nil
        }
    }
}

enum NhomDonHang: String, CaseIterable, Identifiable {
    case dangXuLy, dangGiao, daGiao
    var id: String { rawValue }

    var nhan: String {
        switch self {
        case .dangXuLy: return chu("Đang xử lý")
        case .dangGiao: return chu("Đang giao")
        case .daGiao: return chu("Đã giao")
        }
    }
}

struct DonHangKhach: Decodable, Identifiable, Hashable {
    let id: String
    let maHoaDon: String
    let ngayGio: String
    let tongTien: Double
    let giamGia: Double
    let thanhTien: Double
    let daThu: Double
    let conLai: Double
    let tenMonSummary: String
    let phanLoai: String?
    let tenBan: String?
    // Cờ THẬT khách chọn lúc đặt đơn ("Giao tận nơi"/"Nhận tại quán" ở CheckoutView) — thêm 2026-09-28
    // để quyết định hiện địa chỉ giao hàng thay vì chỉ đoán qua diaChiText có rỗng hay không (an toàn
    // gấp đôi: CheckoutView đã tự clear diaChiText khi chọn "Nhận tại quán", nhưng field này phản ánh
    // ĐÚNG lựa chọn thật của khách thay vì suy diễn gián tiếp). false ở đơn Tại Chỗ/Mv do staff tự tạo
    // (không đi qua cờ này) — đừng dùng riêng lẻ, luôn kết hợp với diaChiText.
    let nhanTaiQuan: Bool
    let diaChiText: String?
    let soDienThoaiText: String?
    let ghiChu: String?
    let items: [DonHangKhachItem]
    let trangThai: TrangThaiDon
    // Mốc thời gian từng bước timeline (OrderDetailView) — nil nghĩa là đơn chưa tới bước đó. Cùng
    // dạng ISO thô như ngayGio, format bằng formatThongBaoTime khi hiện.
    let ngayXacNhanOnline: String?
    let ngayShip: String?
    // Esc + 30 phút (04/12/2026) — nil với backend cũ hoặc đơn chưa tới bước Đã giao.
    let ngayDaGiao: String?
    let ngayHoanTat: String?
    // Thực tế đã thu bằng chuyển khoản hay không (nil = chưa thu đồng nào) — KHÁC "hình thức thanh
    // toán" khách tự khai lúc đặt đơn (gắn tiền tố vào ghiChu, có thể lệch thực tế lúc thu tiền).
    let daThuBangChuyenKhoan: Bool?
    // Phần đã thu trả bằng Xu (nil với backend cũ chưa trả field này). Dòng Xu không phải chuyển khoản
    // nên daThuBangChuyenKhoan = false → trước đây đơn trả bằng Xu hiện nhầm "Tiền mặt" (25/10).
    let daThuBangXu: Double?
    // Phần Xu QUÁN TẶNG trong daThuBangXu (đơn từ 01/12/2026) → hiện "Phần trả bằng Xu tặng không tích Xu".
    let daThuBangXuTang: Double?
    // Đơn được tính vào hạng/điểm (chỉ đơn đặt qua app, 26/10) — nil với backend cũ.
    let tinhHang: Bool?
    // Đơn app Xu x2 (đơn quầy x0,5) → hiện 2 huân chương.
    let xuGapDoi: Bool?

    /// Nhãn trạng thái hiển thị — "Hoàn tất" nhưng còn ghi nợ (conLai > 0) thì đổi thành "Ghi nợ" để
    /// biết ngay đơn đã giao xong nhưng CHƯA thu đủ tiền (feedback 2026-09-28). Chỉ áp dụng đúng
    /// trạng thái hoanTat — các trạng thái khác (đang xử lý/đang giao) giữ nguyên nhãn gốc dù conLai>0
    /// (đằng nào cũng chưa thu, không cần cảnh báo riêng).
    var trangThaiNhan: String {
        trangThai == .hoanTat && conLai > 0 ? chu("Ghi nợ") : trangThai.nhan
    }
    var trangThaiMau: Color {
        trangThai == .hoanTat && conLai > 0 ? Theme.danger : trangThai.mau
    }

    /// PhanLoai THẬT SỰ có thể là đơn giao hàng — "Ship"/"AppDatHang" là 2 loại duy nhất khách/shipper
    /// có thể chọn giao tận nơi. "Tại Chỗ"/"Mv" (staff tạo trực tiếp tại quầy) KHÔNG BAO GIỜ là giao
    /// hàng dù DiaChiText có giá trị — bug thật phát hiện 2026-09-28 (ảnh chụp thật, khách "Nguyễn Hoà
    /// App"): DiaChiText là ĐỊA CHỈ NHÀ lưu sẵn trong hồ sơ khách, Desktop tự mang theo khi staff tạo
    /// đơn Tại Chỗ cho khách quen — KHÔNG có nghĩa "giao tới đó", chỉ là dữ liệu còn sót trên hồ sơ.
    /// nhanTaiQuan cũng vậy — cờ này CHỈ có ý nghĩa ở CheckoutView (app khách), staff tạo đơn Tại Chỗ/
    /// Mv không hề đụng tới field này nên luôn mặc định false, KHÔNG được coi là tín hiệu "không tại
    /// quán".
    private var coThePhaiGiaoHang: Bool {
        phanLoai == "Ship" || phanLoai == "AppDatHang"
    }

    /// true khi đơn thực sự giao hàng có địa chỉ thật — dùng ở OrderDetailView để tách hiện "Nhận
    /// hàng tại" + "Số điện thoại" thành 2 dòng riêng (chi tiết hơn dòng gộp "Giao hàng tại: ..." ở
    /// card danh sách), cùng điều kiện với hinhThucNhanHangText để không lệch nhau.
    var laGiaoHangCoDiaChi: Bool {
        coThePhaiGiaoHang && !nhanTaiQuan && !(diaChiText?.trimmingCharacters(in: .whitespaces).isEmpty ?? true)
    }

    /// Nhãn hình thức nhận hàng — MỘT NGUỒN DUY NHẤT dùng chung OrderStatusView (card danh sách) và
    /// OrderDetailView (chi tiết), thay vì mỗi màn tự viết lại logic riêng (bug từng xảy ra 2026-09-28:
    /// sửa đúng 1 chỗ, chỗ kia vẫn hiện sai).
    var hinhThucNhanHangText: String {
        if laGiaoHangCoDiaChi, let diaChi = diaChiText?.trimmingCharacters(in: .whitespaces) {
            return chu("Giao hàng tại: \(diaChi)")
        }
        switch phanLoai {
        case "Ship": return chu("Giao hàng")
        case "Mv": return chu("Mang về")
        // tenBan đơn Mh là "Mh 3 ly" (Backend tự đặt) — rơi xuống default sẽ hiện "Bàn Mh 3 ly".
        case "Mh": return chu("Mua hộ — nhận tại quán")
        default: return tenBan.map { chu("Tại quán — Bàn \($0)") } ?? chu("Tại quán")
        }
    }

    /// Card danh sách đơn: phân loại hiện bằng ICON thay chữ (feedback 27/10), chỉ giữ phần chi tiết
    /// (tên bàn / địa chỉ giao). Cùng nhánh với hinhThucNhanHangText.
    var phanLoaiIcon: String {
        if laGiaoHangCoDiaChi { return "shippingbox.fill" }
        switch phanLoai {
        case "Ship": return "shippingbox.fill"
        case "Mv": return "takeoutbag.and.cup.and.straw.fill"
        case "Mh": return "cart.fill"
        default: return "storefront.fill"
        }
    }

    var phanLoaiChiTiet: String? {
        if laGiaoHangCoDiaChi { return diaChiText?.trimmingCharacters(in: .whitespaces) }
        switch phanLoai {
        case "Ship", "Mv": return nil
        case "Mh": return chu("Mua hộ")
        default: return tenBan.map { chu("Bàn \($0)") }
        }
    }
}

// ---- Địa chỉ ----

struct DiaChiKhachHang: Decodable, Identifiable {
    let id: String
    let diaChi: String
    let isDefault: Bool
    let lat: Double?
    let long: Double?
    // false = địa chỉ do quán nhập từ Desktop — khách chỉ được dùng, không xoá được (backend cũng
    // chặn nếu app lỡ gọi xoaDiaChi, nhưng ẩn nút ở đây cho khỏi bấm hụt).
    let coTheXoa: Bool
}

// ---- Thông báo ----

enum LoaiThongBao: String, Decodable { case donHang = "DonHang", khuyenMai = "KhuyenMai" }
struct ThongBao: Decodable, Identifiable {
    let id: String
    let loai: LoaiThongBao
    let tieude: String
    let noiDung: String
    let ngayTao: String
    let hoaDonId: String?
    /// Mã đơn (vd "HD1937dae8") kèm theo noiDung — dùng để tô màu riêng đoạn mã trong câu, khớp cách
    /// OrderStatusView tô "#maHoaDon". nil ở tin KhuyenMai (không gắn 1 đơn cụ thể).
    let maHoaDon: String?
}

// ---- Ví / gamification ----

/// Voucher thưởng lên hạng (LenHangBac/Vang/KimCuong bên Backend) gắn với 1 mốc hạng cụ thể — xem
/// KhachHangViDto.VoucherHangHienTai/VoucherHangTiepTheo.
struct HangVoucherThuong: Decodable {
    let ten: String
    var loaiGiam: String = "SoTien"
    let soTienGiam: Double
    var phanTramGiam: Double?
    var giamToiDa: Double?

    /// "-10%" hoặc "-5.000đ" — cùng công thức nhanGiamGia của Voucher/VoucherCuaToi.
    var nhanGiamGia: String {
        loaiGiam == "PhanTram" ? "-\(Int(phanTramGiam ?? 0))%" : "-\(formatTien(soTienGiam))"
    }

    /// "(tối đa Xđ)" khi voucher % có trần giảm, nil khi không áp dụng.
    var nhanGiamToiDa: String? {
        guard loaiGiam == "PhanTram", let giamToiDa, giamToiDa > 0 else { return nil }
        return chu("tối đa \(formatTien(giamToiDa))")
    }
}

struct KhachHangVi: Decodable {
    /// Tên phải hiện trên header: biệt danh, không có thì tên quán lưu (28/12/2026). Nil = backend cũ chưa gửi.
    var tenKhachHang: String? = nil
    let soDu: Double
    /// Tách soDu cho 2 ô "Xu tặng | Xu nạp" ở thẻ Ví Xu (09/12/2026) — server kẹp sẵn, luôn cộng đúng soDu.
    /// Nil = backend cũ chưa có → không vẽ 2 ô.
    var soDuXuTang: Double? = nil
    var soDuXuNap: Double? = nil
    let diemThangNay: Double
    let diemThangTruoc: Double
    let duocNhanVoucher: Bool
    let daNhanVoucher: Bool
    let tongNo: Double
    /// Tài khoản shipper (khách "… App" có AppDriverId) — chỉ khi true mới hiện nút "Mua hộ" ở Giỏ hàng.
    /// Optional để không vỡ decode khi backend chưa có field này.
    let laShipper: Bool?
    let tongChiTieuThangNay: Double
    let hang: String
    // Hạng tính theo chi tiêu THÁNG TRƯỚC — chỉ để hiển thị tham khảo cạnh "Điểm tháng trước", KHÁC
    // hang (hạng đang xét trong tháng hiện tại, dùng cho card lớn + voucher).
    var hangThangTruoc: String = ""
    /// Được freeship theo chi tiêu (backend 2026-10-28, tính cả đơn ngoài app). Nil = backend cũ chưa có cờ.
    var mienShip: Bool? = nil
    /// Chữ trong nút Nạp ở ô Xu nạp ("Nạp 🎁 x2" / "Nạp 🎁", 28/12/2026) — server quyết định, nil thì ghi "Nạp".
    var nutNapXu: String? = nil
    /// Nhãn trên dòng "Mời bạn bè" (03/12/2026): chưa mời ai "+20.000 Xu", đã mời "Có quà" — nil thì dùng NoiDung moiBanTheNhan.
    var nhanMoiBan: String? = nil
    /// Ngày 1 tháng sau có freeship không (chi tiêu tháng này đủ ngưỡng) — chỉ màn "Xem trước ngày 1" dùng.
    var mienShipThangSau: Bool? = nil
    // Null nếu đã ở hạng cao nhất (Kim Cương) trong tháng này.
    let hangTiepTheo: String?
    let conLaiDeLenHang: Double
    // 0-1, tiến độ trong khoảng [ngưỡng hạng hiện tại, ngưỡng hangTiepTheo] — chỉ có ý nghĩa khi
    // hangTiepTheo != nil.
    let phanTramTienDoLenHang: Double
    // Voucher khớp ĐÚNG hạng hiện tại — có giá trị = khách ĐÃ ĐẠT hạng này tháng này, dùng được
    // tháng sau. Nil nếu hạng "Thành Viên" hoặc staff chưa bật voucher LenHang* cho mốc này.
    let voucherHangHienTai: HangVoucherThuong?
    // Voucher khớp hangTiepTheo — dùng cho câu mời "còn Xđ để nhận voucher Y".
    let voucherHangTiepTheo: HangVoucherThuong?
    // SanPhamId khách TỰ CHỌN yêu thích (nút tim ở MenuView) — thay cho cách cũ tính động theo món
    // mua nhiều nhất.
    var yeuThichSanPhamIds: [String] = []
    // Thưởng hạng bằng Xu (từ 11/2026): giữ hạng tới cuối tháng → ngày 1 nhận thuongXuHangHienTai; lên
    // hangTiepTheo → nhận thuongXuHangTiepTheo. Optional để không vỡ decode với backend cũ.
    var thuongXuHangHienTai: Double? = nil
    // Tách theo nguồn (08/11/2026): Xu từ đơn đặt qua app (×1) và đơn mua tại quán (×0,5) — 2 hộp quà trên thẻ hạng.
    var xuDonAppThangNay: Double? = nil
    var xuDonQuayThangNay: Double? = nil
    var thuongXuHangTiepTheo: Double? = nil
    // Cấp trong hạng (30/10/2026): "Bạc II", "Vàng III"… — hiện tên này; màu thẻ/biểu tượng vẫn theo `hang`.
    // Cấp kế tiếp = mốc 300k kế tiếp (mỗi cấp thêm 10k Xu). Backend cũ không có thì dùng hạng như trước.
    var hangDayDu: String? = nil
    var capTiepTheo: String? = nil
    var conLaiDeLenCap: Double? = nil
    var phanTramTienDoCap: Double? = nil
    var thuongXuCapTiepTheo: Double? = nil
    // Quà hạng tháng này (chờ nhận hoặc đã nhận) — màn chúc mừng (ChucMungHangView) + dòng hạn dùng.
    var thuongHangThang: ThuongHangThang? = nil
    // Xếp hạng shipper tháng này (chỉ có khi laShipper) — top 3 cuối tháng nhận Xu.
    var topShipper: TopShipperThang? = nil
    var thuongTopShipper: ThuongTopShipper? = nil
    // Top khách (08/11/2026): khách không shipper, cả tháng 100% đặt qua app — cùng kiểu dữ liệu với Top shipper.
    var topKhach: TopShipperThang? = nil
    var thuongTopKhach: ThuongTopShipper? = nil
    // Từ 01/01/2027 quà tháng (tích điểm + Top) là voucher — màn chúc mừng "…đ" 1 lần theo id.
    var quaVoucherThang: [QuaVoucherThang]? = nil
}

struct QuaVoucherThang: Decodable, Equatable {
    let id: String
    let loai: String      // "thang" | "top"
    let ten: String
    let soTien: Double
    let hetHan: String
    /// "Hạn sử dụng còn 30 ngày" — máy chủ tính (01/01/2027). nil = máy chủ cũ → ghép ngày từ hetHan.
    var hanChu: String? = nil
}

struct TopShipperThang: Decodable {
    let viTri: Int
    let soShipper: Int
    let thuongXu: Double
    // Chi tiêu thêm để lên viTriTiepTheo; 0 = đang đứng đầu
    let conLaiDeLenHang: Double
    let viTriTiepTheo: Int
    let thuongXuViTriTiepTheo: Double
}

struct ThuongHangThang: Decodable, Equatable, Identifiable {
    let id: String
    let hang: String
    /// "Vàng II" — tên có cấp cho tiêu đề màn chúc mừng (30/10/2026); `hang` vẫn chọn màu/biểu tượng.
    var hangDayDu: String? = nil
    let thangDat: String
    let soXu: Double
    let conLai: Double
    let hetHan: String
    // false = đang chờ khách bấm "Nhận ngay" (chưa cộng ví). Nil = backend cũ (đã tự cộng).
    var daNhan: Bool? = nil
    /// true = hệ thống tự cộng ngày 1 (từ 12/2026) — hiện màn chúc mừng 1 lần, nút "Tuyệt vời".
    var tuDong: Bool? = nil
}

// Quà Top shipper tháng trước — chỉ tài khoản shipper; màn chúc mừng riêng, bấm "Nhận ngay" mới cộng.
struct ThuongTopShipper: Decodable, Equatable {
    let viTri: Int
    let thangDat: String
    let soXu: Double
    var daNhan: Bool? = nil
    var id: String? = nil
    var tuDong: Bool? = nil
}

struct ViGiaoDich: Decodable, Identifiable {
    let id: String
    let soTienThayDoi: Double
    let soDuTruoc: Double
    let soDuSau: Double
    let tenLoai: String
    let hoaDonId: String?
    let thoiGian: String
    let ghiChu: String?
    /// Ảnh món đầu tiên của hoá đơn liên quan — chỉ có khi hoaDonId khác nil (giao dịch trừ Xu thanh
    /// toán đơn). Dùng thay icon mũi tên trong LichSuViView, giống pattern Shopee.
    let hinhAnhSanPhamDauTien: String?
}

struct CongNoLichSu: Decodable, Identifiable {
    let hoaDonId: String
    let maHoaDon: String
    let ngayNo: String
    let thanhTien: Double
    let daThu: Double
    let conLai: Double
    let phanLoai: String
    let tenMonSummary: String
    let diaChiText: String?

    var id: String { hoaDonId }
}


struct SinhNhatInfo: Decodable { let ngaySinh: String?; let dangTrongThangSinhNhat: Bool; let coTheSua: Bool }
struct CapNhatNgaySinhRequest: Encodable { let ngaySinh: String }

struct DoiMatKhauRequest: Encodable { let matKhauCu: String; let matKhauMoi: String }

struct CapNhatTenHienThiRequest: Encodable { let tenHienThi: String? }

struct VongQuayResult: Decodable { let label: String; let soTienThuong: Double; let trung: Bool; var soLuotConLai: Int = 0 }

/// GET /dat-hang/vong-quay/thong-tin
struct VongQuayInfo: Decodable { let soLuotConLai: Int }


/// GET /dat-hang/vong-quay/mo-ta — danh sách ô thưởng (label + trọng số thật) để vẽ bánh xe quay.
struct VongQuayMoTaItem: Decodable { let label: String; let trongSo: Int }

/// GET /dat-hang/diem-danh
struct DiemDanhInfo: Decodable {
    let ngayTiepTheo: Int
    let daDiemDanhHomNay: Bool
    let thuongThuong: Double
    let thuongNgay7: Double
    /// Mức giảm voucher ngày 7 do server ghi sẵn ("-10%" / "-5K"); nil = không có voucher (bản server cũ / tắt voucher).
    var voucherNgay7: String? = nil
}

/// POST /dat-hang/diem-danh
struct DiemDanhResult: Decodable { let ngay: Int; let thuong: Double }

struct PushTokenRequest: Encodable { let apnsDeviceToken: String? }

// MARK: - Mời bạn (02/12/2026) — GET /dat-hang/moi-ban. Số Xu/điều kiện do backend cấu hình, câu chữ ở NoiDung.

struct MoiBanCuaToi: Decodable {
    let bat: Bool
    let xuNguoiMoi: Double
    let xuNguoiDuocMoi: Double
    let donToiThieu: Double
    let toiDaMoiThang: Int
    let sdtCuaToi: String
    let duocNhapNguoiMoi: Bool
    let nguoiMoiCuaToi: MoiBanDong?
    let banDaMoi: [MoiBanDong]
    let tongXuDaNhan: Double
    let tongXuSeNhan: Double?    // 03/12 — server cũ không có
}

struct MoiBanDong: Decodable, Identifiable {
    var id: String { ten + ngayTao }
    let ten: String
    let ngayTao: String          // giờ VN, không có Z
    let trangThai: Int           // 0 chờ đơn đầu tiên, 1 đã thưởng
    let xu: Double
    let ngayXuLy: String?
    let ghiChu: String?
}
