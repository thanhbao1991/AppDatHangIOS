import Foundation

/// Port từ CartContext.tsx (bản RN cũ).
struct CartTopping: Identifiable, Hashable, Codable { let id: String; let ten: String; let gia: Double; let soLuong: Int }

struct CartItem: Identifiable, Hashable, Codable {
    let id: UUID
    let sanPhamBienTheId: String
    let tenSanPham: String
    let tenBienThe: String
    let giaBan: Double
    var soLuong: Int
    var ghiChu: String?
    let toppings: [CartTopping]
    /// Ảnh menu — hiện thumbnail ở CheckoutView giống itemRow bên HoaDonDetailView (AppQuanLyIOS).
    let hinhAnh: String?
    /// SanPham gốc (khác sanPhamBienTheId là biến thể/size) — dùng để CheckoutView tự kiểm tra voucher
    /// MonMoiTraiNghiem (giỏ có món khách CHƯA TỪNG đặt) mà không cần tải cả menu. nil nếu không rõ
    /// (không nên xảy ra ở luồng thêm mới từ MenuView, chỉ có thể ở dữ liệu giỏ cũ trước bản này).
    var sanPhamId: String?

    /// Giảm "Pha kèm" mỗi ly đang còn hiệu lực (0 khi không) — tính sống theo PhaKemBang, hết giờ tự về giá thường.
    /// Số ly THẬT được giảm do CartStore.lyPhaKem quyết (tối đa PhaKemBang.toiDaMoiDon ly/đơn) — thành tiền dòng
    /// lấy qua CartStore.thanhTien(_:), không tính thẳng trên CartItem.
    var giamPhaKem: Double { PhaKemBang.giam(sanPhamId) }
    /// Giá 1 ly gồm topping, CHƯA trừ Flash Sale.
    var donGiaGoc: Double { giaBan + toppings.reduce(0) { $0 + $1.gia * Double($1.soLuong) } }
}

@MainActor
final class CartStore: ObservableObject {
    @Published private(set) var items: [CartItem] = [] {
        didSet {
            persist()
            validateSelectedVoucher()
        }
    }
    /// true khi giỏ hàng HIỆN TẠI được tạo nguyên vẹn từ nút "Đặt lại" (tab Hoá đơn), chưa bị sửa tay
    /// gì thêm — dùng cho voucher DieuKien=DatLai (Voucher.chiApDungKhiDatLai). Mọi thao tác sửa giỏ
    /// (thêm/xoá/sửa dòng) đều reset về false để khách không "mượn" 1 lần đặt lại rồi tự ý thêm bớt
    /// vẫn tính là đặt lại.
    @Published private(set) var laDatLai = false {
        didSet { persist() }
    }

    // MARK: - Ưu đãi (voucher + Xu) — 2026-09-27: chuyển lên CartStore để khách CHỌN NGAY tại tab Giỏ
    // hàng (tham khảo Long Châu) thay vì phải sang CheckoutView mới thấy. CheckoutView dùng lại NGUYÊN
    // state này (không giữ bản sao riêng) để 2 màn luôn khớp nhau, không cần đồng bộ lại lúc chuyển
    // trang. KHÔNG persist (như items/laDatLai) — chọn lại mỗi phiên là chấp nhận được, tránh phải xử
    // lý voucher hết hạn/hết lượt khi khôi phục từ UserDefaults sau nhiều ngày.
    @Published var selectedVoucher: Voucher?
    @Published var dungXu = false
    /// Ghi chú chung cho cả đơn — nhập ở tab Giỏ hàng, CheckoutView chỉ đọc lại. Không persist.
    @Published var ghiChuDon = ""
    @Published private(set) var vouchers: [Voucher] = []
    /// Voucher CHƯA dùng được (chưa tới ngày / chưa đủ hạng-điều kiện) — chỉ để hiện thêm ở sheet "Chọn voucher" cho khách
    /// biết có gì đang chờ (chủ quán 2026-11-17: "hiển thị tất cả voucher, trừ voucher đã sử dụng"). Không chọn được.
    @Published private(set) var voucherChuaDung: [VoucherCuaToi] = []
    @Published private(set) var voucherDaDung: [VoucherCuaToi] = []
    /// Thứ tự nhóm trên sheet "Chọn voucher" do backend quyết định (dungDuoc/chuaDung/thieuDieuKien).
    @Published private(set) var thuTuNhomVoucher: [String] = []
    @Published private(set) var thuTuIdVoucher: [String] = []
    @Published private(set) var vi: KhachHangVi?
    private var sanPhamDaTungDat: [String] = []
    private var daTaiMonTungDat = false
    /// SanPhamId món không pha chế (nước lon, ăn vặt, nhóm Khác...) — voucher bỏ qua hẳn các dòng này,
    /// khớp DatHangService.GetSanPhamKhongApDungVoucherIdsAsync bên Backend (2026-10-20).
    @Published private(set) var spKhongApDungVoucher: Set<String> = []
    private var uuDaiLoaded = false

    /// Giỏ hàng lưu qua UserDefaults (JSON) — trước đây thuần in-memory nên tắt app (không chỉ gỡ
    /// cài) là mất sạch giỏ, khách đang chọn dở món phải làm lại từ đầu.
    private static let storageKey = "cart.items.v1"
    private static let laDatLaiKey = "cart.laDatLai.v1"

    init() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let saved = try? JSONDecoder().decode([CartItem].self, from: data) else { return }
        items = saved
        laDatLai = UserDefaults.standard.bool(forKey: Self.laDatLaiKey)
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
        UserDefaults.standard.set(laDatLai, forKey: Self.laDatLaiKey)
    }

    var totalCount: Int { items.reduce(0) { $0 + $1.soLuong } }
    var totalPrice: Double { items.reduce(0) { $0 + thanhTien($1) } }

    /// Số ly của dòng được giảm Flash Sale: mỗi đơn tối đa PhaKemBang.toiDaMoiDon ly, chia theo thứ tự dòng —
    /// khớp DatHangService.DatMonAsync (server cũng chia đúng thứ tự này).
    func lyPhaKem(_ item: CartItem) -> Int {
        var con = PhaKemBang.toiDaMoiDon
        for it in items where it.giamPhaKem > 0 {
            let ly = min(max(it.soLuong, 0), con)
            if it.id == item.id { return ly }
            con -= ly
        }
        return 0
    }

    func thanhTien(_ item: CartItem) -> Double {
        item.donGiaGoc * Double(item.soLuong) - item.giamPhaKem * Double(lyPhaKem(item))
    }

    /// Nhãn (đã qua chu — backend đổi câu được) "⚡ Flash Sale, giảm 3K/ly" hoặc "… giảm 3K × 2 ly" khi dòng vượt số ly được giảm. nil = dòng không giảm.
    func nhanPhaKem(_ item: CartItem) -> String? {
        let ly = lyPhaKem(item)
        guard ly > 0 else { return nil }
        let giam = formatTienShort(item.giamPhaKem).uppercased()
        return ly < item.soLuong ? chu("⚡ Flash Sale, giảm \(giam) × \(ly) ly") : chu("⚡ Flash Sale, giảm \(giam)/ly")
    }

    func addItem(sanPhamBienTheId: String, tenSanPham: String, tenBienThe: String, giaBan: Double, soLuong: Int, ghiChu: String?, toppings: [CartTopping], hinhAnh: String? = nil, sanPhamId: String? = nil) {
        items.append(CartItem(id: UUID(), sanPhamBienTheId: sanPhamBienTheId, tenSanPham: tenSanPham, tenBienThe: tenBienThe, giaBan: giaBan, soLuong: soLuong, ghiChu: ghiChu, toppings: toppings, hinhAnh: hinhAnh, sanPhamId: sanPhamId))
        laDatLai = false
    }

    func removeItem(_ id: UUID) {
        items.removeAll { $0.id == id }
        laDatLai = false
    }

    /// soLuong <= 0 xoá luôn dòng — khớp hành vi nút "-" ở CheckoutScreen khi về 0.
    func setQuantity(_ id: UUID, soLuong: Int) {
        if soLuong <= 0 { removeItem(id); return }
        if let idx = items.firstIndex(where: { $0.id == id }) { items[idx].soLuong = soLuong }
        laDatLai = false
    }

    /// Sửa lại 1 dòng đã có trong giỏ (đổi size/topping/ghi chú/số lượng) — dùng khi khách bấm vào
    /// món ở CheckoutView để mở lại ProductPickerSheet ở chế độ sửa, thay vì thêm dòng mới.
    func updateItem(_ id: UUID, sanPhamBienTheId: String, tenBienThe: String, giaBan: Double, soLuong: Int, ghiChu: String?, toppings: [CartTopping]) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        items[idx] = CartItem(id: id, sanPhamBienTheId: sanPhamBienTheId, tenSanPham: items[idx].tenSanPham, tenBienThe: tenBienThe, giaBan: giaBan, soLuong: soLuong, ghiChu: ghiChu, toppings: toppings, hinhAnh: items[idx].hinhAnh, sanPhamId: items[idx].sanPhamId)
        laDatLai = false
    }

    /// Đánh dấu giỏ hàng HIỆN TẠI đến nguyên vẹn từ nút "Đặt lại" — gọi NGAY SAU khi nạp xong toàn bộ
    /// dòng hàng của đơn cũ (addItem() ở trên tự reset về false, nên phải gọi hàm này SAU CÙNG).
    func markDatLai() {
        laDatLai = true
    }

    func clear() {
        items.removeAll()
        laDatLai = false
        selectedVoucher = nil
        dungXu = false
        ghiChuDon = ""
    }

    /// Đăng xuất: bỏ dữ liệu gắn với tài khoản cũ (ví Xu, voucher) để người đăng nhập sau không thấy
    /// của người trước, và cho phép tải lại ưu đãi ở phiên đăng nhập mới. Giỏ hàng do clear() lo.
    func resetUuDaiTheoTaiKhoan() {
        selectedVoucher = nil
        dungXu = false
        vi = nil
        vouchers = []
        voucherChuaDung = []
        voucherDaDung = []
        thuTuNhomVoucher = []
        sanPhamDaTungDat = []
        daTaiMonTungDat = false
        uuDaiLoaded = false
    }

    var soDuXu: Double { vi?.soDu ?? 0 }
    var laShipper: Bool { vi?.laShipper ?? false }

    /// Giảm tự động của đơn Mua hộ — 5% làm tròn 1000, khớp MuaHoGiamGia.Giam5PhanTram bên Backend.
    func giamMuaHo(tongTienHang: Double) -> Double {
        (tongTienHang * 0.05 / 1000).rounded() * 1000
    }

    /// Voucher hợp lệ để hiện cho khách chọn — UpsizeMonMoi (chiApDungKhiCoSizeL) cần giỏ có ít nhất 1
    /// dòng Size L, UpsizeXL (chiApDungKhiCoSizeXL) cần ít nhất 1 dòng Size XL, ToppingMienPhi
    /// (chiApDungKhiCoTopping) cần giỏ có ít nhất 1 dòng topping,
    /// MonMoiTraiNghiem (chiApDungKhiCoMonMoi) cần giỏ có ít nhất 1 dòng sản phẩm khách CHƯA TỪNG đặt
    /// (đối chiếu sanPhamDaTungDat), DatLai (chiApDungKhiDatLai) cần giỏ đến từ nút "Đặt lại"
    /// (laDatLai), DonToiThieu/SoLuongToiThieu cần đạt ngưỡng tương ứng — nếu không đủ điều kiện thì
    /// ẩn khỏi danh sách chọn thay vì hiện rồi báo lỗi/-0đ lúc đặt hàng.
    var vouchersHienThi: [Voucher] { vouchers.filter { voucherDuDieuKien($0) } }

    /// Voucher hiện thẳng ở Giỏ hàng (VoucherNhanhRow): dùng được VÀ có giảm tiền cho giỏ này, giảm nhiều tiền nhất
    /// đứng đầu (chủ quán 24/12/2026), bằng nhau thì theo thứ tự backend (thuTuId). Voucher đang chọn luôn có mặt để bỏ được.
    /// Viết tách từng bước, ghi rõ kiểu: gộp filter/map/sorted một biểu thức làm Swift báo "unable to type-check" (CI đỏ 24/12).
    var vouchersChonNhanh: [Voucher] {
        var viTri: [String: Int] = [:]
        for (i, id) in thuTuIdVoucher.enumerated() where viTri[id] == nil { viTri[id] = i }
        let ds: [Voucher] = vouchersHienThi.filter { (v: Voucher) -> Bool in
            if v.id == selectedVoucher?.id { return true }
            // Chưa tải xong lịch sử món thì chưa biết món nào "mới" — đừng hiện rồi lại biến mất.
            if v.chiApDungKhiCoMonMoi && !daTaiMonTungDat { return false }
            return soTienGiam(v) > 0
        }
        return ds.sorted { (a: Voucher, b: Voucher) -> Bool in
            let tienA: Double = soTienGiam(a)
            let tienB: Double = soTienGiam(b)
            if tienA != tienB { return tienA > tienB }
            let viTriA: Int = viTri[a.id] ?? Int.max
            let viTriB: Int = viTri[b.id] ?? Int.max
            return viTriA < viTriB
        }
    }

    /// Dòng voucher được xét — bỏ món không pha chế. Dòng giỏ cũ thiếu sanPhamId vẫn tính (server chốt).
    var itemsApDungVoucher: [CartItem] {
        items.filter { item in
            guard let sanPhamId = item.sanPhamId?.lowercased() else { return true }
            return !spKhongApDungVoucher.contains(sanPhamId)
        }
    }
    var coMonKhongApDungVoucher: Bool { itemsApDungVoucher.count < items.count }
    var tongTienApDungVoucher: Double { itemsApDungVoucher.reduce(0) { $0 + thanhTien($1) } }

    func voucherDuDieuKien(_ v: Voucher) -> Bool {
        let items = itemsApDungVoucher
        if v.chiApDungKhiCoSizeL {
            return items.contains { isSizeLBienThe($0.tenBienThe) }
        }
        if v.chiApDungKhiCoSizeXL {
            return items.contains { isSizeXLBienThe($0.tenBienThe) }
        }
        if v.chiApDungKhiCoTopping {
            return items.contains { !$0.toppings.isEmpty }
        }
        if v.chiApDungKhiCoMonMoi {
            return items.contains { item in
                guard let sanPhamId = item.sanPhamId else { return false }
                return !sanPhamDaTungDat.contains(sanPhamId)
            }
        }
        if v.chiApDungKhiDatLai {
            return laDatLai
        }
        if let donToiThieu = v.donToiThieu, donToiThieu > 0, tongTienApDungVoucher < donToiThieu {
            return false
        }
        if let soLuongToiThieu = v.soLuongToiThieu, soLuongToiThieu > 0 {
            return items.reduce(0) { $0 + $1.soLuong } >= soLuongToiThieu
        }
        return true
    }

    /// Vì sao voucher CHƯA dùng được + hướng dẫn cách dùng (09/11/2026, chủ quán: voucher mờ khó hiểu — bấm vào phải
    /// giải thích). Cùng thứ tự kiểm tra với voucherDuDieuKien. nil = đã đủ điều kiện.
    func lyDoChuaDuDieuKien(_ v: Voucher) -> String? {
        guard !voucherDuDieuKien(v) else { return nil }
        let items = itemsApDungVoucher
        if v.chiApDungKhiCoSizeL {
            return "Voucher này chỉ dùng khi giỏ có món Size L.\n\nCách dùng: trong Giỏ hàng, bấm vào một món rồi đổi sang Size L."
        }
        if v.chiApDungKhiCoSizeXL {
            return "Voucher này chỉ dùng khi giỏ có món Size XL.\n\nCách dùng: trong Giỏ hàng, bấm vào một món rồi đổi sang Size XL."
        }
        if v.chiApDungKhiCoTopping {
            return "Voucher này chỉ dùng khi có món thêm topping.\n\nCách dùng: trong Giỏ hàng, bấm vào một món rồi chọn thêm topping."
        }
        if v.chiApDungKhiCoMonMoi {
            return "Voucher này dành cho món bạn chưa từng đặt.\n\nCách dùng: thêm vào giỏ một món mới mà bạn chưa đặt lần nào."
        }
        if v.chiApDungKhiDatLai {
            return "Voucher này chỉ dùng cho đơn đặt lại.\n\nCách dùng: vào tab Đơn hàng, bấm \"Đặt lại\" ở một đơn cũ."
        }
        let monKhongTinh = coMonKhongApDungVoucher ? " (không tính nước lon, ăn vặt và món không pha chế)" : ""
        if let donToiThieu = v.donToiThieu, donToiThieu > 0, tongTienApDungVoucher < donToiThieu {
            return "Đơn cần tối thiểu \(formatTien(donToiThieu))\(monKhongTinh).\n\nThêm \(formatTien(donToiThieu - tongTienApDungVoucher)) nữa là dùng được."
        }
        if let soLuongToiThieu = v.soLuongToiThieu, soLuongToiThieu > 0 {
            let co = items.reduce(0) { $0 + $1.soLuong }
            return "Đơn cần tối thiểu \(soLuongToiThieu) ly\(monKhongTinh).\n\nThêm \(max(1, soLuongToiThieu - co)) ly nữa là dùng được."
        }
        return "Voucher này chưa áp dụng được cho giỏ hàng hiện tại."
    }

    /// Số tiền voucher v giảm được cho giỏ hiện tại — chỉ tính trên món pha chế.
    func soTienGiam(_ v: Voucher) -> Double {
        let base = tongTienApDungVoucher
        return min(v.soTienGiamThucTe(tongTienHang: base, cartItems: itemsApDungVoucher), base)
    }

    /// Giảm giá voucher trừ THẲNG vào tiền hàng (trước ship) — không vượt quá tiền món pha chế.
    func voucherGiam() -> Double {
        selectedVoucher.map(soTienGiam) ?? 0
    }

    private func validateSelectedVoucher() {
        guard let selectedVoucher, !voucherDuDieuKien(selectedVoucher) else { return }
        self.selectedVoucher = nil
    }

    /// Tải voucher khả dụng + ví Xu + lịch sử sản phẩm đã đặt — gọi TỪ GioHangView (nơi khách chọn
    /// ưu đãi giờ đây) và CheckoutView (phòng khi khách vào thẳng bằng "Đặt lại" mà chưa ghé Giỏ hàng
    /// lần nào từ lúc mở app). Chỉ tải 1 LẦN/phiên (uuDaiLoaded) — cả 2 màn cùng gọi không tải trùng.
    func loadUuDaiIfNeeded() async {
        guard Prefs.isLoggedIn else { return }
        if vi == nil, let daCo = BoNhoTam.vi { vi = daCo }
        // 09/11/2026 (chủ quán: tab Tài khoản 300 Xu mà Giỏ hàng "Dùng 0 Xu"): ví trước đây chỉ tải 1 lần/phiên — lần đó lỗi
        // (nil → 0 Xu) hoặc số dư đổi sau đó (nạp, đặt đơn, thưởng) thì giỏ giữ số sai tới khi tắt app. Giờ voucher vẫn
        // 1 lần/phiên, còn ví tải lại mỗi lần mở Giỏ hàng/Thanh toán; lỗi thì giữ số cũ.
        guard !uuDaiLoaded else {
            if let moi = await APIClient.shared.getVi() { vi = moi; BoNhoTam.vi = moi }
            return
        }
        uuDaiLoaded = true
        async let viTask: KhachHangVi? = APIClient.shared.getVi()
        // 17/11/2026 (chủ quán: "load khá chậm để hiển thị banner"): hiện ngay danh sách voucher lần trước lưu trên máy,
        // server trả về thì thay (lỗi mạng thì giữ bản cũ).
        if vouchers.isEmpty, let cu = Self.docVoucherChonDaLuu() { apDungVoucherChon(cu) }
        async let voucherTask: VoucherChon? = APIClient.shared.getVoucherChon()
        async let spTask: [String] = APIClient.shared.getSanPhamDaTungDat()
        async let loaiTruTask: [String] = APIClient.shared.getSanPhamKhongApDungVoucher()
        // 09/11/2026: voucher hiện trước, không chờ /vi (API chậm nhất).
        if let moi = await voucherTask { apDungVoucherChon(moi); Self.luuVoucherChon(moi) }
        sanPhamDaTungDat = await spTask
        daTaiMonTungDat = true
        spKhongApDungVoucher = Set(await loaiTruTask.map { $0.lowercased() })
        validateSelectedVoucher()
        if let moi = await viTask { vi = moi; BoNhoTam.vi = moi; KhachHangSession.shared.capNhatHang(moi.hang) }
    }

    /// Tải LẠI riêng danh sách voucher, bỏ qua guard "1 lần/phiên" của loadUuDaiIfNeeded — dùng cho
    /// nút "Thử tải lại" ở VoucherPickerSheet khi lần tải đầu bị rớt mạng giữa chừng (feedback
    /// 2026-09-28: sheet trắng tinh không rõ đang lỗi hay thật sự hết voucher, xem VoucherPickerSheet).
    func reloadVouchers() async {
        guard let moi = await APIClient.shared.getVoucherChon() else { return }
        apDungVoucherChon(moi)
        Self.luuVoucherChon(moi)
    }

    private func apDungVoucherChon(_ kq: VoucherChon) {
        vouchers = kq.khaDung
        voucherChuaDung = kq.chuaDung
        voucherDaDung = kq.daDung ?? []
        thuTuNhomVoucher = kq.thuTuNhom
        thuTuIdVoucher = kq.thuTuId ?? []
        validateSelectedVoucher()
    }

    /// Lưu theo tài khoản (đổi tài khoản không thấy voucher của người trước). Chỉ để hiện nhanh — đặt đơn server vẫn kiểm lại.
    private static func khoaVoucherChon() -> String? { Prefs.khachHangId.map { "voucherChon_\($0)" } }

    static func luuVoucherChon(_ kq: VoucherChon) {
        guard let khoa = khoaVoucherChon(), let data = try? JSONEncoder().encode(kq) else { return }
        UserDefaults.standard.set(data, forKey: khoa)
    }

    static func docVoucherChonDaLuu() -> VoucherChon? {
        guard let khoa = khoaVoucherChon(), let data = UserDefaults.standard.data(forKey: khoa) else { return nil }
        return try? JSONDecoder().decode(VoucherChon.self, from: data)
    }
}
