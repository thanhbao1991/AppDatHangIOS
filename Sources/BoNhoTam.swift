import Foundation

/// Bộ nhớ tạm (chỉ trong RAM, mất khi tắt app) cho tab Tài khoản / Ưu đãi — 09/11/2026, chủ quán: mở tab phải nhìn
/// vòng xoay chờ /vi. Mở lại tab thì hiện ngay dữ liệu lần trước, rồi tải lại lặng lẽ thay vào.
/// Xoá cùng Prefs.clear() (đăng xuất/hết phiên) để không lộ dữ liệu khách trước sang tài khoản sau.
///
/// 10/11/2026 (ảnh chủ quán đổi tài khoản Hân ↔ Hoà): đăng xuất xoá bộ nhớ RỒI SettingsView.onDisappear mới chạy
/// luuBoNhoTam() → ghi lại dữ liệu khách cũ → tài khoản sau mở tab thấy ví/địa chỉ/công nợ của khách trước, rương Xu
/// chạy "+N" sai. Giờ mọi dữ liệu gắn với khách sở hữu (Prefs.khachHangId lúc ghi); đọc khi khách đã đổi → coi như trống.
enum BoNhoTam {
    /// Mọi dữ liệu nằm chung 1 khối dưới 1 khoá (04/12/2026: trước là các static var trần, ghi từ luồng nền lúc giao diện
    /// đang đọc → nguy cơ văng app, xem AnToan.swift).
    private struct Kho {
        var chuSoHuu: String?
        var vi: KhachHangVi?
        var diaChiList: [DiaChiKhachHang]?
        var ngaySinhInfo: SinhNhatInfo?
        var soLuotConLai: Int?
        var diemDanh: DiemDanhInfo?
        var donCuaToi: [DonHangKhach]?
        var thongBao: [ThongBao]?
        var bangXepHang: BangXepHang?
        var ghiChuGoiY: GhiChuGoiY?
        var suuTap: SuuTap?

        /// Gọi ở đầu mọi lần đọc/ghi: khách đổi → xoá sạch, nhận chủ mới.
        mutating func dungChu() {
            let hienTai = Prefs.khachHangId
            if chuSoHuu != hienTai { self = Kho(chuSoHuu: hienTai) }
        }
    }

    private static let kho = BienAnToan(Kho())

    private static func doc<T>(_ k: KeyPath<Kho, T>) -> T {
        kho.sua { (x: inout Kho) -> T in
            x.dungChu()
            return x[keyPath: k]
        }
    }

    private static func ghi<T>(_ k: WritableKeyPath<Kho, T>, _ v: T) {
        kho.sua { (x: inout Kho) -> Void in
            x.dungChu()
            x[keyPath: k] = v
        }
    }

    static var vi: KhachHangVi? {
        get { doc(\.vi) }
        set { ghi(\.vi, newValue) }
    }
    static var diaChiList: [DiaChiKhachHang]? {
        get { doc(\.diaChiList) }
        set { ghi(\.diaChiList, newValue) }
    }
    static var ngaySinhInfo: SinhNhatInfo? {
        get { doc(\.ngaySinhInfo) }
        set { ghi(\.ngaySinhInfo, newValue) }
    }
    static var soLuotConLai: Int? {
        get { doc(\.soLuotConLai) }
        set { ghi(\.soLuotConLai, newValue) }
    }
    static var diemDanh: DiemDanhInfo? {
        get { doc(\.diemDanh) }
        set { ghi(\.diemDanh, newValue) }
    }
    static var donCuaToi: [DonHangKhach]? {
        get { doc(\.donCuaToi) }
        set { ghi(\.donCuaToi, newValue) }
    }
    static var thongBao: [ThongBao]? {
        get { doc(\.thongBao) }
        set { ghi(\.thongBao, newValue) }
    }
    static var bangXepHang: BangXepHang? {
        get { doc(\.bangXepHang) }
        set { ghi(\.bangXepHang, newValue) }
    }
    /// Câu ghi chú tự gõ của khách (GoiYGhiChu) — tải khi mở Thực đơn, đặt đơn xong xoá để lần mở món sau tải lại.
    static var ghiChuGoiY: GhiChuGoiY? {
        get { doc(\.ghiChuGoiY) }
        set { ghi(\.ghiChuGoiY, newValue) }
    }
    static var suuTap: SuuTap? {
        get { doc(\.suuTap) }
        set { ghi(\.suuTap, newValue) }
    }

    static func xoa() {
        // Ghi muộn sau đăng xuất (onDisappear) vẫn mang khachHangId cũ → lần đọc của khách mới sẽ tự bỏ.
        kho.value = Kho(chuSoHuu: Prefs.khachHangId)
    }
}
