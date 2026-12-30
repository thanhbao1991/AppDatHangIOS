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
        // 24/12/2026: kiểm lại voucher ở đây nữa — sửa giỏ đổi `items` TRƯỚC rồi mới hạ cờ này, lúc items.didSet kiểm thì cờ
        // còn true nên voucher "Đặt lại" kẹt lại, giỏ vẫn trừ tiền mà server từ chối.
        didSet { persist(); validateSelectedVoucher() }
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
    @Published private var sanPhamDaTungDat: [String] = []
    private var daTaiMonTungDat = false
    /// SanPhamId món không pha chế (nước lon, ăn vặt, nhóm Khác...) — voucher bỏ qua hẳn các dòng này,
    /// khớp DatHangService.GetSanPhamKhongApDungVoucherIdsAsync bên Backend (2026-10-20).
    @Published private(set) var spKhongApDungVoucher: Set<String> = []
    /// Lúc tải đủ ưu đãi gần nhất — nil = phải tải lại (chưa tải được, vừa đặt đơn, vừa đổi tài khoản). Xem loadUuDaiIfNeeded.
    private var lucTaiUuDai: Date?
    /// Voucher đổi theo giờ (Giờ Vàng), theo ngày (lễ, đầu tháng) → quá số giây này thì mở Giỏ hàng/Thanh toán là tải lại.
    private static let hanUuDai: TimeInterval = 60
    /// Tăng mỗi khi danh sách đang có hết đúng (đặt đơn xong, đổi tài khoản) → lượt tải còn dở từ trước đó bị bỏ.
    private var luotUuDai = 0
    private var dangTaiUuDai: Task<Void, Never>?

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

    /// Giá trong giỏ là giá LÚC THÊM MÓN ("Đặt lại" thì là giá của đơn cũ), còn server luôn tính giá hiện tại + giá riêng của khách
    /// (DatHangService.DatMonAsync) → tab Giỏ hàng tải xong thực đơn thì chỉnh lại, khách không thấy một giá mà trả một giá.
    /// KHÔNG hạ cờ laDatLai (khách không sửa gì). Món không còn trong thực đơn thì giữ nguyên, server tự báo khi đặt.
    func capNhatGia(sanPhams: [SanPham], toppings: [Topping], giaRieng: [String: Double]) {
        guard !items.isEmpty, !sanPhams.isEmpty else { return }
        var giaMon: [String: Double] = [:]
        for sp in sanPhams {
            for b in sp.bienThe { giaMon[b.id] = giaRieng[b.id] ?? b.giaBan }
        }
        var giaTopping: [String: Double] = [:]
        for t in toppings { giaTopping[t.id] = t.gia }
        let moi: [CartItem] = items.map { d in
            let tops: [CartTopping] = d.toppings.map { CartTopping(id: $0.id, ten: $0.ten, gia: giaTopping[$0.id] ?? $0.gia, soLuong: $0.soLuong) }
            return CartItem(
                id: d.id, sanPhamBienTheId: d.sanPhamBienTheId, tenSanPham: d.tenSanPham, tenBienThe: d.tenBienThe,
                giaBan: giaMon[d.sanPhamBienTheId] ?? d.giaBan, soLuong: d.soLuong, ghiChu: d.ghiChu, toppings: tops,
                hinhAnh: d.hinhAnh, sanPhamId: d.sanPhamId
            )
        }
        if moi != items { items = moi }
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

    /// Đặt đơn thành công (khác clear() của "Đặt lại"): gỡ luôn voucher vừa gửi — cả bản lưu trên máy — để lần mở giỏ tới
    /// không nháy lại voucher đã dùng, rồi bắt tải danh sách mới (voucher dùng được nhiều lần thì server trả về lại).
    func datDonXong(voucherDaGui: String?) {
        clear()
        if let voucherDaGui {
            vouchers.removeAll { $0.id == voucherDaGui }
            if var luu = Self.docVoucherChonDaLuu() {
                luu.khaDung.removeAll { $0.id == voucherDaGui }
                Self.luuVoucherChon(luu)
            }
        }
        boUuDaiCu()
    }

    /// Đặt đơn xong / đổi tài khoản: danh sách voucher đang có không còn đúng → lần mở giỏ tới phải hỏi lại server.
    private func boUuDaiCu() {
        luotUuDai += 1
        lucTaiUuDai = nil
        dangTaiUuDai = nil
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
        thuTuIdVoucher = []
        sanPhamDaTungDat = []
        daTaiMonTungDat = false
        boUuDaiCu()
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
            v.id == selectedVoucher?.id || soTienGiam(v) > 0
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

    /// Ít hơn số này voucher dùng được thì hàng voucher ở Giỏ hàng hiện thêm voucher mồi cho đủ.
    static let soVoucherToiThieuOGio = 3

    /// Voucher MỒI ở Giỏ hàng (chủ quán 25/12/2026: "nếu voucher ít quá hiện thêm voucher mồi đi"): khách có quyền dùng, chỉ
    /// giỏ này còn thiếu điều kiện (Size L, topping, đủ 2 ly...) — chạm hiện cách dùng. Theo thứ tự kéo-thả của quán (thuTuId).
    /// Không mồi thứ làm ngay trong giỏ không được: "Đặt lại"; đơn tối thiểu mà giỏ chưa được nửa; món mới khi chưa tải
    /// được lịch sử món. Size L và Size XL chung MỘT chỗ (chủ quán 25/12/2026): đã có một cái ở hàng này thì thôi cái kia.
    var vouchersMoi: [Voucher] {
        let soThieu: Int = Self.soVoucherToiThieuOGio - vouchersChonNhanh.count
        guard soThieu > 0, !itemsApDungVoucher.isEmpty else { return [] }
        var viTri: [String: Int] = [:]
        for (i, id) in thuTuIdVoucher.enumerated() where viTri[id] == nil { viTri[id] = i }
        let ds: [Voucher] = vouchers.filter { (v: Voucher) -> Bool in
            if voucherDuDieuKien(v) || v.chiApDungKhiDatLai { return false }
            if v.chiApDungKhiCoMonMoi && !daTaiMonTungDat { return false }
            if let toiThieu = v.donToiThieu, toiThieu > tongTienApDungVoucher * 2 { return false }
            return true
        }
        let daXep: [Voucher] = ds.sorted { (a: Voucher, b: Voucher) -> Bool in
            let viTriA: Int = viTri[a.id] ?? Int.max
            let viTriB: Int = viTri[b.id] ?? Int.max
            return viTriA < viTriB
        }
        var daCoSize: Bool = vouchersChonNhanh.contains { $0.chiApDungKhiCoSizeL || $0.chiApDungKhiCoSizeXL }
        var kq: [Voucher] = []
        for v in daXep where kq.count < soThieu {
            if v.chiApDungKhiCoSizeL || v.chiApDungKhiCoSizeXL {
                if daCoSize { continue }
                daCoSize = true
            }
            kq.append(v)
        }
        return kq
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
            // Chưa tải được lịch sử món thì chưa biết món nào "mới" — đừng mời rồi để server từ chối.
            guard daTaiMonTungDat else { return false }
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
            return chu("Voucher này chỉ dùng khi giỏ có món Size L.\n\nCách dùng: trong Giỏ hàng, bấm vào một món rồi đổi sang Size L.")
        }
        if v.chiApDungKhiCoSizeXL {
            return chu("Voucher này chỉ dùng khi giỏ có món Size XL.\n\nCách dùng: trong Giỏ hàng, bấm vào một món rồi đổi sang Size XL.")
        }
        if v.chiApDungKhiCoTopping {
            return chu("Voucher này chỉ dùng khi có món thêm topping.\n\nCách dùng: trong Giỏ hàng, bấm vào một món rồi chọn thêm topping.")
        }
        if v.chiApDungKhiCoMonMoi {
            return chu("Voucher này dành cho món bạn chưa từng đặt.\n\nCách dùng: thêm vào giỏ một món mới mà bạn chưa đặt lần nào.")
        }
        if v.chiApDungKhiDatLai {
            return chu("Voucher này chỉ dùng cho đơn đặt lại.\n\nCách dùng: vào tab Đơn hàng, bấm \"Đặt lại\" ở một đơn cũ.")
        }
        let monKhongTinh = coMonKhongApDungVoucher ? chu(" (không tính nước lon, ăn vặt và món không pha chế)") : ""
        if let donToiThieu = v.donToiThieu, donToiThieu > 0, tongTienApDungVoucher < donToiThieu {
            return chu("Đơn cần tối thiểu \(formatTien(donToiThieu))\(monKhongTinh).\n\nThêm \(formatTien(donToiThieu - tongTienApDungVoucher)) nữa là dùng được.")
        }
        if let soLuongToiThieu = v.soLuongToiThieu, soLuongToiThieu > 0 {
            let co = items.reduce(0) { $0 + $1.soLuong }
            return chu("Đơn cần tối thiểu \(soLuongToiThieu) ly\(monKhongTinh).\n\nThêm \(max(1, soLuongToiThieu - co)) ly nữa là dùng được.")
        }
        return chu("Voucher này chưa áp dụng được cho giỏ hàng hiện tại.")
    }

    /// Số tiền voucher v giảm được cho giỏ hiện tại — chỉ tính trên món pha chế.
    func soTienGiam(_ v: Voucher) -> Double {
        let base = tongTienApDungVoucher
        return min(v.soTienGiamThucTe(tongTienHang: base, cartItems: itemsApDungVoucher), base)
    }

    /// Mức giảm ghi ở ô voucher Giỏ hàng — voucher theo bậc ("Voucher Tết") ghi đúng số giỏ này được giảm, chưa đủ bậc nào thì
    /// ghi bậc đầu.
    func nhanGiamChoGio(_ v: Voucher) -> String {
        guard let bac = v.bacGiam, let bacDau = bac.first else { return v.nhanGiamGia }
        let tien: Double = soTienGiam(v)
        return "-\(formatTien(tien > 0 ? tien : bacDau.giam))"
    }

    /// Giảm giá voucher trừ THẲNG vào tiền hàng (trước ship) — không vượt quá tiền món pha chế.
    func voucherGiam() -> Double {
        selectedVoucher.map(soTienGiam) ?? 0
    }

    /// Phần tiền voucher sẽ MẤT nếu dùng cho giỏ hiện tại (voucher 39k, món 25k → 14k). 0 = trừ hết hoặc server không bảo hỏi.
    func tienDuVoucher(_ v: Voucher) -> Double {
        guard v.canhBaoDu != nil else { return 0 }
        let giam: Double = soTienGiam(v)
        return giam > 0 ? max(0, v.soTienGiam - giam) : 0
    }

    /// Phần dư khách đã đồng ý bỏ lúc chọn voucher — giỏ bớt món làm mất NHIỀU hơn thì lúc đặt hàng hỏi lại.
    private var duDaDongY: Double = 0

    /// Chọn/bỏ voucher từ giao diện — gọi SAU khi đã hỏi khách về phần dư (nếu có).
    func chonVoucher(_ v: Voucher?) {
        selectedVoucher = v
        duDaDongY = v.map(tienDuVoucher) ?? 0
    }

    /// Voucher đang chọn cần hỏi lại trước khi đặt hàng — nil = không cần.
    var voucherCanHoiDu: Voucher? {
        guard let v = selectedVoucher, tienDuVoucher(v) > duDaDongY else { return nil }
        return v
    }

    private func validateSelectedVoucher() {
        guard let selectedVoucher, !voucherDuDieuKien(selectedVoucher) else { return }
        self.selectedVoucher = nil
    }

    /// Tải voucher khả dụng + ví Xu + lịch sử sản phẩm đã đặt — gọi mỗi lần mở Giỏ hàng (GioHangView) / Thanh toán
    /// (CheckoutView) và mỗi lần khách quay lại app ở 2 màn đó. Ví tải lại mỗi lần (09/11/2026, chủ quán: tab Tài khoản 300 Xu
    /// mà Giỏ hàng "Dùng 0 Xu"); lỗi thì giữ số cũ.
    /// Voucher: tới 24/12/2026 chỉ tải 1 LẦN/phiên → đặt đơn xong chưa tắt app thì giỏ mời lại đúng voucher vừa dùng, để qua
    /// giờ/qua ngày thì mời voucher đã hết (17–24/12: 10/121 đơn app đặt lúc danh sách đã cũ, lâu nhất 48 giờ) — mà server từ
    /// chối voucher thì đơn VẪN TẠO với giá đủ. Giờ tải lại khi quá `hanUuDai` giây hoặc vừa đặt đơn.
    func loadUuDaiIfNeeded() async {
        guard Prefs.isLoggedIn else { return }
        if vi == nil, let daCo = BoNhoTam.vi { vi = daCo }
        async let viTask: KhachHangVi? = APIClient.shared.getVi()
        // 09/11/2026: voucher hiện trước, không chờ /vi (API chậm nhất).
        await taiUuDaiNeuCu()
        if let moi = await viTask { vi = moi; BoNhoTam.vi = moi; KhachHangSession.shared.capNhatHang(moi.hang) }
    }

    /// Giỏ hàng và Thanh toán gọi sát nhau thì chờ chung 1 lượt tải.
    private func taiUuDaiNeuCu() async {
        if let luc = lucTaiUuDai, abs(Date().timeIntervalSince(luc)) < Self.hanUuDai { return }
        if let dangTaiUuDai {
            await dangTaiUuDai.value
            return
        }
        let luot = luotUuDai
        let viec = Task {
            await self.taiUuDai(luot: luot)
            if luot == self.luotUuDai { self.dangTaiUuDai = nil }
        }
        dangTaiUuDai = viec
        await viec.value
    }

    private func taiUuDai(luot: Int) async {
        // 17/11/2026 (chủ quán: "load khá chậm để hiển thị banner"): hiện ngay danh sách voucher lần trước lưu trên máy,
        // server trả về thì thay (lỗi mạng thì giữ bản cũ, lần mở giỏ sau tải lại).
        if vouchers.isEmpty, let cu = Self.docVoucherChonDaLuu() { apDungVoucherChon(cu) }
        async let voucherTask: VoucherChon? = APIClient.shared.getVoucherChon()
        async let spTask: [String]? = APIClient.shared.getSanPhamDaTungDat()
        async let loaiTruTask: [String]? = APIClient.shared.getSanPhamKhongApDungVoucher()
        let voucherMoi: VoucherChon? = await voucherTask
        if let voucherMoi, luot == luotUuDai { apDungVoucherChon(voucherMoi); Self.luuVoucherChon(voucherMoi) }
        let spMoi: [String]? = await spTask
        let loaiTruMoi: [String]? = await loaiTruTask
        guard luot == luotUuDai else { return }
        if let spMoi { daTaiMonTungDat = true; sanPhamDaTungDat = spMoi }
        if let loaiTruMoi { spKhongApDungVoucher = Set(loaiTruMoi.map { $0.lowercased() }) }
        validateSelectedVoucher()
        if voucherMoi != nil, spMoi != nil, loaiTruMoi != nil { lucTaiUuDai = Date() }
    }

    /// Tải LẠI ngay, bỏ qua hạn 60 giây — dùng cho nút "Thử tải lại" ở VoucherPickerSheet khi lần tải đầu bị rớt mạng giữa
    /// chừng (feedback 2026-09-28: sheet trắng tinh không rõ đang lỗi hay thật sự hết voucher, xem VoucherPickerSheet).
    func reloadVouchers() async {
        lucTaiUuDai = nil
        await taiUuDaiNeuCu()
    }

    private func apDungVoucherChon(_ kq: VoucherChon) {
        vouchers = kq.khaDung
        voucherChuaDung = kq.chuaDung
        voucherDaDung = kq.daDung ?? []
        thuTuNhomVoucher = kq.thuTuNhom
        thuTuIdVoucher = kq.thuTuId ?? []
        // Voucher đang chọn mà danh sách mới không còn (đã dùng, hết giờ, hết hạn) → bỏ chọn; còn thì lấy bản mới.
        if let dangChon = selectedVoucher { selectedVoucher = kq.khaDung.first { $0.id == dangChon.id } }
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
