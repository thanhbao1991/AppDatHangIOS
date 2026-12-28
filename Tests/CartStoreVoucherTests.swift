import XCTest
@testable import AppDatHangIOS

/// Hàng voucher chạm-là-dùng ở Giỏ hàng (24/12/2026, rà trước bản 1.0.24). Server từ chối voucher thì đơn VẪN TẠO với giá đủ,
/// nên giỏ không được mời voucher khách không còn dùng được: vừa dùng xong, hết giờ/hết ngày, hoặc giỏ đã sửa hết điều kiện.
final class CartStoreVoucherTests: XCTestCase {
    private static let khach = "kh-test-voucher"
    private static let khoaLuuMay = ["cart.items.v1", "cart.laDatLai.v1", "voucherChon_\(khach)"]

    override func setUp() {
        super.setUp()
        URLProtocol.registerClass(MockURLProtocol.self)
        MockURLProtocol.handler = nil
        Self.khoaLuuMay.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        Prefs.saveSession(token: "token-voucher", refreshToken: "refresh-voucher", khachHangId: Self.khach, tenKhachHang: "Khách Test")
    }

    override func tearDown() {
        URLProtocol.unregisterClass(MockURLProtocol.self)
        MockURLProtocol.handler = nil
        Prefs.clear()
        Prefs.khachHangId = nil
        Self.khoaLuuMay.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        super.tearDown()
    }

    // MARK: - Dữ liệu giả

    private func voucher(_ id: String, tien: Double = 0, phanTram: Double? = nil, monMoi: Bool = false, datLai: Bool = false) -> Voucher {
        var v = Voucher(id: id, ma: id, ten: "Voucher \(id)", moTa: nil, soTienGiam: tien)
        if let phanTram {
            v.loaiGiam = "PhanTram"
            v.phanTramGiam = phanTram
        }
        v.chiApDungKhiCoMonMoi = monMoi
        v.chiApDungKhiDatLai = datLai
        return v
    }

    private static func traLoi<T: Encodable>(_ data: T) -> (Int, Data) {
        let than = (try? JSONEncoder().encode(data)).flatMap { String(data: $0, encoding: .utf8) } ?? "null"
        return (200, Data("{\"isSuccess\":true,\"message\":null,\"data\":\(than),\"warnings\":null}".utf8))
    }

    /// Server giả: danh sách voucher đang dùng được + món khách từng đặt (nil = server lỗi).
    private func server(_ khaDung: [Voucher]?, daDat: [String]? = ["mon-cu"]) {
        MockURLProtocol.handler = { req in
            switch req.url?.path {
            case "/api/dat-hang/voucher/chon":
                guard let khaDung else { return (-1, Data()) }
                return Self.traLoi(VoucherChon(thuTuId: khaDung.map(\.id), khaDung: khaDung))
            case "/api/dat-hang/voucher/san-pham-da-dat":
                guard let daDat else { return (500, Data()) }
                return Self.traLoi(daDat)
            case "/api/dat-hang/menu/khong-ap-dung-voucher":
                return Self.traLoi([String]())
            default:
                return (500, Data())
            }
        }
    }

    @MainActor
    private func themMon(_ cart: CartStore, gia: Double = 40_000, sanPhamId: String = "mon-cu") {
        cart.addItem(sanPhamBienTheId: "bt-\(sanPhamId)", tenSanPham: "Món test", tenBienThe: "Size M", giaBan: gia, soLuong: 1,
                     ghiChu: nil, toppings: [], sanPhamId: sanPhamId)
    }

    // MARK: - Thứ tự + số tiền

    /// Voucher % ghi "%" nhưng xếp theo tiền giảm thật; bằng tiền thì theo thứ tự quán đặt (chủ quán 24/12/2026).
    @MainActor
    func test_xepTheoTienGiam_phanTramGiuDauPhanTram() async {
        server([voucher("nam-nghin", tien: 5000), voucher("muoi-phan-tram", phanTram: 10), voucher("muoi-mot-nghin", tien: 11_000),
                voucher("nam-nghin-sau", tien: 5000)])
        let cart = CartStore()
        themMon(cart, gia: 80_000)
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["muoi-mot-nghin", "muoi-phan-tram", "nam-nghin", "nam-nghin-sau"])
        XCTAssertEqual(cart.vouchersChonNhanh[1].nhanGiamGia, "-10%")
    }

    // MARK: - Voucher trừ tiền không trừ hết (chủ quán 28/12/2026)

    @MainActor
    func test_voucherKhongTruHet_hoiKhach_botMonThiHoiLai() {
        var v = voucher("tich-diem", tien: 39_000)
        v.canhBaoDu = VoucherCanhBaoDu(tieuDe: "Voucher dư {tien} sẽ mất", noiDung: "", nutDeDanh: "Để dành", nutVanDung: "Vẫn dùng")
        let cart = CartStore()
        themMon(cart, gia: 25_000, sanPhamId: "mon-a")
        XCTAssertEqual(cart.tienDuVoucher(v), 14_000)
        XCTAssertEqual(cart.tienDuVoucher(voucher("khong-hoi", tien: 39_000)), 0)   // server không gửi câu hỏi = không hỏi

        // Khách bấm "Vẫn dùng" → lúc đặt hàng không hỏi lại cùng số tiền.
        cart.chonVoucher(v)
        XCTAssertNil(cart.voucherCanHoiDu)

        // Đủ tiền lúc chọn thì không hỏi; sau đó bớt món thành dư → hỏi trước khi đặt.
        themMon(cart, gia: 20_000, sanPhamId: "mon-b")
        XCTAssertEqual(cart.tienDuVoucher(v), 0)
        cart.chonVoucher(v)
        if let monB = cart.items.last { cart.removeItem(monB.id) }
        XCTAssertEqual(cart.voucherCanHoiDu?.id, v.id)
    }

    // MARK: - Không mời voucher đã hết

    /// Đặt đơn dùng voucher xong, CHƯA tắt app, đặt tiếp: giỏ phải hỏi lại server chứ không mời lại voucher vừa dùng.
    @MainActor
    func test_datDonXong_moGioLai_khongMoiVoucherVuaDung() async {
        let vuaDung = voucher("vua-dung", phanTram: 20), conLai = voucher("con-lai", tien: 5000)
        server([vuaDung, conLai])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["vua-dung", "con-lai"])
        cart.selectedVoucher = vuaDung

        cart.datDonXong(voucherDaGui: vuaDung.id) // CheckoutView gọi ngay khi server báo đặt đơn thành công
        XCTAssertNil(cart.selectedVoucher)
        themMon(cart)
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["con-lai"], "gỡ ngay, không chờ tải lại mới biến mất")

        server([conLai, voucher("moi-phat", tien: 6000)])
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["moi-phat", "con-lai"], "chưa quá 60 giây vẫn phải hỏi lại server")
    }

    /// Tắt app ngay sau khi đặt rồi mở lại: danh sách lưu trên máy cũng không còn voucher vừa dùng.
    @MainActor
    func test_datDonXong_moLaiApp_banLuuTrenMayKhongConVoucherVuaDung() async {
        let vuaDung = voucher("vua-dung", phanTram: 20)
        server([vuaDung, voucher("con-lai", tien: 5000)])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        cart.datDonXong(voucherDaGui: vuaDung.id)

        server(nil) // mở lại app lúc mất mạng → chỉ có bản lưu trên máy
        let moLai = CartStore()
        themMon(moLai)
        await moLai.loadUuDaiIfNeeded()
        XCTAssertEqual(moLai.vouchersChonNhanh.map(\.id), ["con-lai"])
    }

    /// Voucher đang chọn mà danh sách mới không còn (hết Giờ Vàng, qua ngày lễ, dùng ở máy khác) → tự bỏ, không trừ tiền ảo.
    @MainActor
    func test_voucherDangChonHetHieuLuc_tuBoChon() async {
        let gioVang = voucher("gio-vang", phanTram: 10)
        server([gioVang, voucher("con-lai", tien: 5000)])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        cart.selectedVoucher = gioVang
        XCTAssertEqual(cart.voucherGiam(), 4000)

        server([voucher("con-lai", tien: 5000)])
        await cart.reloadVouchers()

        XCTAssertNil(cart.selectedVoucher)
        XCTAssertEqual(cart.voucherGiam(), 0)
    }

    /// Vẫn còn hiệu lực thì tải lại KHÔNG làm mất lựa chọn của khách.
    @MainActor
    func test_taiLai_giuVoucherDangChonNeuConDung() async {
        let v = voucher("con-dung", tien: 5000)
        server([v])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        cart.selectedVoucher = v
        await cart.reloadVouchers()
        XCTAssertEqual(cart.selectedVoucher?.id, "con-dung")
        XCTAssertEqual(cart.voucherGiam(), 5000)
    }

    /// Lần đầu rớt mạng thì lần mở giỏ sau phải tải lại (trước đây coi như đã tải → cả phiên không có voucher).
    @MainActor
    func test_rotMangLanDau_lanSauTaiLai() async {
        server(nil)
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        XCTAssertTrue(cart.vouchersChonNhanh.isEmpty)

        server([voucher("co-lai", tien: 5000)])
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["co-lai"])
    }

    // MARK: - Voucher có điều kiện

    /// "Đặt lại" chỉ cho giỏ nguyên vẹn từ đơn cũ: sửa giỏ là phải gỡ voucher (trước đây còn trừ tiền tới lúc server từ chối).
    @MainActor
    func test_suaGioSauKhiDatLai_goVoucherDatLai() async {
        let datLai = voucher("dat-lai", tien: 5000, datLai: true)
        server([datLai])
        let cart = CartStore()
        themMon(cart)
        cart.markDatLai()
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["dat-lai"])
        cart.selectedVoucher = datLai

        cart.setQuantity(cart.items[0].id, soLuong: 2)

        XCTAssertNil(cart.selectedVoucher)
        XCTAssertEqual(cart.voucherGiam(), 0)
        XCTAssertTrue(cart.vouchersChonNhanh.isEmpty)
    }

    /// Chưa tải được danh sách món từng đặt thì chưa biết món nào "mới" → không mời voucher Trải Nghiệm Món Mới.
    @MainActor
    func test_chuaTaiDuocMonTungDat_khongMoiVoucherMonMoi() async {
        let monMoi = voucher("mon-moi", tien: 5000, monMoi: true)
        server([monMoi], daDat: nil)
        let cart = CartStore()
        themMon(cart, sanPhamId: "mon-chua-dat")
        await cart.loadUuDaiIfNeeded()
        XCTAssertTrue(cart.vouchersChonNhanh.isEmpty)

        server([monMoi], daDat: ["mon-cu"])
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["mon-moi"])
    }

    // MARK: - Voucher mồi (25/12/2026)

    /// Ít hơn 3 voucher dùng được thì nối voucher giỏ còn thiếu điều kiện cho đủ 3; đủ điều kiện rồi thì chuyển sang dùng được.
    @MainActor
    func test_itVoucher_hienThemVoucherMoi() async {
        var haiLy = voucher("hai-ly", tien: 5000)
        haiLy.soLuongToiThieu = 2
        var sizeL = voucher("size-l", tien: 5000)
        sizeL.chiApDungKhiCoSizeL = true
        var topping = voucher("topping", tien: 5000)
        topping.chiApDungKhiCoTopping = true
        var tramNghin = voucher("tram-nghin", tien: 5000)
        tramNghin.donToiThieu = 100_000
        server([tramNghin, voucher("dat-lai", tien: 5000, datLai: true), haiLy, sizeL, topping, voucher("gio-vang", phanTram: 10)])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["gio-vang"])
        XCTAssertEqual(cart.vouchersMoi.map(\.id), ["hai-ly", "size-l"])

        cart.setQuantity(cart.items[0].id, soLuong: 2)
        XCTAssertEqual(Set(cart.vouchersChonNhanh.map(\.id)), ["gio-vang", "hai-ly"])
        XCTAssertEqual(cart.vouchersMoi.map(\.id), ["tram-nghin"], "giỏ 80k gần đủ 100k nên được mồi")
    }

    /// "Voucher Tết" (chủ quán 28/12/2026): một voucher, đơn càng lớn giảm càng nhiều.
    @MainActor
    func test_voucherTet_giamTheoBacGiaTriDon() async {
        var tet = voucher("tet", tien: 10_000)
        tet.donToiThieu = 25_000
        tet.bacGiam = [VoucherBac(donTu: 25_000, giam: 10_000), VoucherBac(donTu: 50_000, giam: 20_000), VoucherBac(donTu: 75_000, giam: 30_000)]
        XCTAssertEqual([24_999, 25_000, 49_999, 50_000, 74_999, 75_000, 200_000].map { tet.soTienGiamThucTe(tongTienHang: $0) },
                       [0, 10_000, 10_000, 20_000, 20_000, 30_000, 30_000])
        XCTAssertEqual(tet.nhanGiamGia, "-\(formatTien(30_000))")

        server([tet])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        cart.setQuantity(cart.items[0].id, soLuong: 2) // 80k
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["tet"])
        XCTAssertEqual(cart.nhanGiamChoGio(tet), "-\(formatTien(30_000))")
    }

    /// Size L / Size XL chung một chỗ: chỉ mồi một cái, và giỏ đã có voucher Size L dùng được thì không mồi Size XL.
    @MainActor
    func test_voucherMoi_sizeLVaXLChungMotCho() async {
        var sizeL = voucher("size-l", tien: 5000)
        sizeL.chiApDungKhiCoSizeL = true
        var sizeXL = voucher("size-xl", tien: 5000)
        sizeXL.chiApDungKhiCoSizeXL = true
        var topping = voucher("topping", tien: 5000)
        topping.chiApDungKhiCoTopping = true
        var haiLy = voucher("hai-ly", tien: 5000)
        haiLy.soLuongToiThieu = 2
        server([sizeL, sizeXL, topping, haiLy])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        XCTAssertEqual(cart.vouchersMoi.map(\.id), ["size-l", "topping", "hai-ly"])

        cart.updateItem(cart.items[0].id, sanPhamBienTheId: "bt-l", tenBienThe: "Size L", giaBan: 45_000, soLuong: 1, ghiChu: nil, toppings: [])
        XCTAssertEqual(cart.vouchersChonNhanh.map(\.id), ["size-l"])
        XCTAssertEqual(cart.vouchersMoi.map(\.id), ["topping", "hai-ly"])
    }

    /// Đủ 3 voucher dùng được thì không mồi thêm.
    @MainActor
    func test_duVoucher_khongMoi() async {
        var haiLy = voucher("hai-ly", tien: 5000)
        haiLy.soLuongToiThieu = 2
        server([voucher("a", tien: 5000), voucher("b", tien: 5000), voucher("c", tien: 5000), haiLy])
        let cart = CartStore()
        themMon(cart)
        await cart.loadUuDaiIfNeeded()
        XCTAssertTrue(cart.vouchersMoi.isEmpty)
    }

    // MARK: - Giá trong giỏ phải là giá server sẽ tính (24/12/2026)

    private func mon(_ id: String, gia: Double) -> SanPham {
        SanPham(id: id, ten: "Món test", ngungBan: false, nhomSanPhamId: nil, hinhAnh: nil,
                bienThe: [SanPhamBienThe(id: "bt-\(id)", tenBienThe: "Size M", giaBan: gia, macDinh: true)],
                timKiem: nil, storeFoodId: 1, khongLenStore: false, noiBat: false)
    }

    /// "Đặt lại" chép giá của đơn cũ → có thực đơn mới thì về giá hiện tại (cả topping), mà vẫn tính là "Đặt lại".
    @MainActor
    func test_datLaiDonCu_giaVeGiaHienTai_vanLaDatLai() {
        let cart = CartStore()
        cart.addItem(sanPhamBienTheId: "bt-mon-cu", tenSanPham: "Món test", tenBienThe: "Size M", giaBan: 22_000, soLuong: 2,
                     ghiChu: "Ít đá", toppings: [CartTopping(id: "tran-chau", ten: "Trân châu", gia: 5000, soLuong: 1)], sanPhamId: "mon-cu")
        cart.markDatLai()

        cart.capNhatGia(sanPhams: [mon("mon-cu", gia: 25_000)], toppings: [Topping(id: "tran-chau", ten: "Trân châu", gia: 6000, ngungBan: false)], giaRieng: [:])

        XCTAssertEqual(cart.items[0].giaBan, 25_000)
        XCTAssertEqual(cart.items[0].toppings[0].gia, 6000)
        XCTAssertEqual(cart.totalPrice, 62_000)
        XCTAssertEqual(cart.items[0].ghiChu, "Ít đá")
        XCTAssertTrue(cart.laDatLai, "khách không sửa gì nên voucher Đặt lại vẫn phải dùng được")
    }

    /// Khách có giá riêng: server tính giá riêng nên giỏ cũng phải hiện giá riêng.
    @MainActor
    func test_capNhatGia_uuTienGiaRieng() {
        let cart = CartStore()
        themMon(cart, gia: 25_000)
        cart.capNhatGia(sanPhams: [mon("mon-cu", gia: 25_000)], toppings: [], giaRieng: ["bt-mon-cu": 20_000])
        XCTAssertEqual(cart.totalPrice, 20_000)
    }

    /// Chưa tải được thực đơn, hoặc món đã rời thực đơn: giữ nguyên giá đang có, không về 0.
    @MainActor
    func test_capNhatGia_khongCoTrongThucDon_giuNguyen() {
        let cart = CartStore()
        themMon(cart, gia: 25_000)
        cart.capNhatGia(sanPhams: [], toppings: [], giaRieng: [:])
        XCTAssertEqual(cart.totalPrice, 25_000)
        cart.capNhatGia(sanPhams: [mon("mon-khac", gia: 99_000)], toppings: [], giaRieng: [:])
        XCTAssertEqual(cart.totalPrice, 25_000)
    }
}
