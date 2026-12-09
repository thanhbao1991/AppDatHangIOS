import Foundation

/// Câu chữ giải thích lấy từ backend (GET /dat-hang/noi-dung, NoiDungApp.cs) — sửa chữ ở backend là app đổi theo,
/// KHÔNG phải nộp lại App Store (2026-10-26). Lưu bản mới nhất vào UserDefaults; chưa tải được thì dùng câu mặc
/// định build sẵn bên dưới (giữ khớp NoiDungApp.cs lúc build).
enum NoiDung {
    private static let key = "noiDungApp"

    private static let macDinh: [String: String] = [
        "napXuGhiChu": "Xu dùng để thanh toán đơn đặt trên app (không dùng tại quầy), 1 Xu = 1đ. Xu đã nạp không quy đổi lại thành tiền mặt.",
        "napXuHeroTieuDe": "Nạp Xu, nhận thêm Xu tặng",
        "napXuHeroPhu": "Tặng đến +{xu} Xu",
        "napXuLanDauNhan": "Xu tặng đã x2",
        "moiBanSaoChep": "Sao chép",
        "moiBanDaSaoChep": "Đã chép",
        "napXuNhanTong": "Nhận {xu} Xu",
        "napXuBuocTieuDe": "Cách nạp",
        "napXuBuoc": "Chọn gói|Quét QR chuyển khoản|Xu tự cộng sau vài giây",
        "xoaTaiKhoanMoTa": "Nếu tài khoản còn công nợ, bạn cần thanh toán hết trước khi xoá. Số dư Xu (nếu có) vẫn được quán giữ nguyên, dùng lại được khi bạn đăng ký lại app bằng cùng số điện thoại.\n\nXoá tài khoản sẽ xoá mật khẩu hiện tại và ngày sinh đã khai, thu hồi mọi phiên đăng nhập. Bạn sẽ không còn thấy lại đơn hàng, thẻ tích điểm, lịch sử Xu hay địa chỉ đã lưu trong app, kể cả nếu đăng ký lại sau này. Số điện thoại, tên và lịch sử mua hàng vẫn được quán lưu giữ (kế toán, chăm sóc khách hàng ngoài app) — xem Chính sách bảo mật. Không thể hoàn tác.",
        "hangGhiChu": "Đặt qua app được Xu GẤP ĐÔI đặt tại quầy: mỗi 400.000đ đặt qua app được 20.000 Xu, đặt tại quầy được 10.000 Xu. Xu tự cộng vào ví ngày 1 tháng sau, dùng khi đặt món trên app. Nước lon, ăn vặt và món không pha chế không được tính.\n\nChương trình do Đenn Coffee tổ chức, miễn phí cho khách hàng. Apple không tài trợ và không liên quan đến chương trình này.",
        "theHangQua": "Quà tháng này",
        "theHangNhanSau": "Nhận sau {ngay} ngày",
        "ruongXuTieuDe": "Tổng xu tích luỹ",
        "ruongXuMoSau": "Vào ví sau {ngay} ngày nữa!",
        "theHangApp": "Đặt qua app",
        "theHangQuay": "Đặt tại quầy",
        "theHangGoiYApp": "Nếu đặt qua app: {xu}",
        // Thẻ Ví Xu (09/12/2026): 2 ô Xu tặng | Xu nạp; dòng phụ rỗng = ẩn.
        "viXuTang": "Xu tặng",
        "viXuNap": "Xu nạp",
        "viXuTangPhu": "",
        "viXuNapPhu": "",
        "bxhCamOn": "Cảm ơn bạn",
        "bxhCamOnPhu": "vì đã luôn đồng hành!",
        "hopQuaTaiTro": "Chương trình do Đenn Coffee tổ chức, miễn phí cho khách hàng. Apple không tài trợ và không liên quan đến chương trình này.",
        "chucMungHangTieuDe": "Quà {thang}",
        "chucMungHangPhu": "Cảm ơn bạn đã đồng hành cùng Đenn!",
        "chucMungTopTieuDe": "Top {viTri} shipper\n{thang}",
        "chucMungTopKhachTieuDe": "Top {viTri} khách hàng\n{thang}",
        "chucMungTopKhachPhu": "Cảm ơn bạn đã luôn đặt món qua app Đenn.",
        "chucMungTopPhu": "Cảm ơn bạn đã đồng hành cùng Đenn!",
        "chucMungChuyenDiemTieuDe": "Điểm tích ở quầy\nđã thành Xu",
        "chucMungChuyenDiemPhu": "Đã cộng vào ví.",
        "shipMienPhiGhiChu": "Freeship mọi đơn đến hết 31/12/2026 🎉",
        "muaHoGiam": "Giảm 5% hoặc Voucher, ưu tiên giảm nhiều hơn!",
        "muaHoGiuVoucher": "Giảm 5% nhiều hơn voucher đã chọn — voucher được giữ lại cho lần sau.",
        "tangLuotQuaKhiHoanThanh": "Đến quán lấy món khi đơn đã sẵn sàng.",
        "napLanDauTieuDe": "Lần nạp đầu tiên: nhân đôi Xu tặng",
        "napLanDauMoTa": "",
        "voucherKhongApDung": "Nước lon, ăn vặt và món không pha chế không áp dụng voucher.",
        "napXuBannerPhu": "",
        "goiYVoucherSize":"Nâng {size} miễn phí",
        "goiYVoucherSizeGiam": "Nâng {size} có voucher",
        "goiYVoucherSizePhu": "Bấm để đổi {mon} sang {size}",
        "goiYVoucherTopping": "Topping miễn phí",
        "goiYVoucherToppingPhu": "Thêm 1 topping đến {tien} cho {mon}",
        "xuTangKhongTichXu": "Phần trả bằng Xu tặng không tích Xu",
        "donTinhHangGiaiThich": "Đơn đặt qua app và đơn đặt tại quầy đều được tính vào hạng thành viên; đặt qua app được Xu gấp đôi. Nước lon, ăn vặt và món không pha chế không được tính.",
        "sinhNhatDaNhan": "Bạn đã dùng Voucher Chúc Mừng Sinh Nhật năm nay, nên năm sau mới sửa được ngày sinh.",
        "otpGhiChu": "",
        "otpNhapMa": "Nhập mã OTP đã gửi qua Zalo",
        "qrNhacNoiDung": "Giữ nguyên số tiền và nội dung chuyển khoản.",
        "napXuGiuNoiDung": "Giữ nguyên số tiền và nội dung \"{noiDung}\" để Xu được cộng tự động.",
        "flashSaleTrong": "Chưa có món Flash Sale",
        // Mời bạn (02/12/2026) — giữ khớp NoiDungApp.cs; {xuMoi} {xuBan} {sdt} {toiDa} {donToiThieu} {link} {xu} {ten}
        "moiBanTieuDe": "Mời bạn",
        "moiBanBanner": "{xuMoi} Xu",
        "moiBanBannerPhu": "Cho mỗi người bạn mời thành công!",
        "moiBanMaCuaBan": "Mã mời của bạn",
        "moiBanMaGhiChu": "Bạn bè nhập số này khi đăng ký app.",
        "moiBanNutChiaSe": "Mời bạn ngay",
        "moiBanTinChiaSe": "Mình đang dùng app đặt món Đenn Coffee nè! Tải app tại {link} , lúc đăng ký nhập SĐT người mời {sdt} giúp mình nha 🎁",
        "moiBanTheLeTieuDe": "Hướng dẫn",
        "moiBanTheLe": "1. Nhắc bạn bè nhập SĐT của bạn vào ô người giới thiệu khi đăng ký app.\n2. Sau khi bạn bè hoàn thành đơn đầu tiên, bạn nhận ngay {xuMoi} Xu, bạn bè nhận {xuBan} Xu.\n3. Đenn có quyền từ chối trao thưởng nếu phát hiện gian lận hoặc lạm dụng chương trình.",
        "moiBanDonToiThieu": "Đơn đầu tiên từ {donToiThieu}đ.",
        "moiBanDanhSachTieuDe": "Bạn bè đã mời",
        "moiBanDanhSachTrong": "Chưa có ai. Gửi lời mời cho bạn bè ngay nhé!",
        "moiBanTongXu": "Đã nhận {xu} Xu từ Mời bạn",
        "moiBanChoDonDau": "Chưa hoàn thành đơn đầu tiên",
        "moiBanNgayMoi": "Mời ngày {ngay}",
        "moiBanTheTieuDe": "Mời bạn bè",
        "moiBanTheNhan": "Có quà",
        "moiBanTheTaiKhoan": "",
        "bxhTheTieuDe": "Bảng xếp hạng",
        "bxhTheNhan": "+50.000 Xu",
        "bxhThePhu": "",
        "bxhTheNut": "Xem",
        "moiBanDaXongDonDau": "Đã hoàn thành đơn đầu tiên",
        "moiBanTongDaNhan": "Đã nhận",
        "moiBanTongSeNhan": "Sẽ nhận",
        "moiBanTuSoBan": "từ {so} bạn",
        "moiBanDaNhan": "+{xu} Xu",
        "moiBanNhapTieuDe": "SĐT người giới thiệu (nếu có)",
        "moiBanNhapGoiY": "Nhập số điện thoại người giới thiệu bạn",
        "moiBanNhapNut": "Xác nhận",
        "moiBanNguoiMoiCuaBan": "Người mời bạn: {ten}",
        "moiBanQuaCuaBanCho": "Hoàn tất đơn đầu tiên trên app để cả hai nhận quà: bạn {xuBan} Xu, người mời {xuMoi} Xu",
        "moiBanQuaCuaBanDaNhan": "Bạn đã nhận {xu} Xu, người mời bạn cũng đã nhận quà. Cảm ơn bạn!",
        "moiBanTamDung": "Chương trình Mời bạn đang tạm dừng.",
    ]

    // 04/12/2026: khoá đa luồng — taiLai ghi, text()/chu() đọc từ nhiều nơi (xem AnToan.swift).
    private static let khoDaLuu = BienAnToan<[String: String]>(
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:])
    private static var daLuu: [String: String] {
        get { khoDaLuu.value }
        set { khoDaLuu.value = newValue }
    }

    static func text(_ k: String) -> String {
        if let s = daLuu[k], !s.isEmpty { return s }
        return macDinh[k] ?? ""
    }

    /// TẢI NGẦM (chủ quán 19/11/2026: "không bắt người dùng đợi tải"): chữ luôn đọc ngay từ bản lưu máy; hàm này gửi
    /// phiên bản đang có, server trả rỗng nếu không đổi (vài byte) → giữ nguyên. Gọi lúc mở app + mỗi lần quay lại app,
    /// tối đa 1 lần/30 phút. Lỗi mạng thì giữ bản đã lưu.
    private static var lanTaiCuoi: Date?
    @MainActor
    static func taiLai(batBuoc: Bool = true) async {
        if !batBuoc, let t = lanTaiCuoi, Date().timeIntervalSince(t) < 30 * 60 { return }
        lanTaiCuoi = Date()
        guard let moi = await APIClient.shared.getNoiDung(phienBan: daLuu["_phienBan"]), !moi.isEmpty else { return }
        await MainActor.run {
            daLuu = moi
            UserDefaults.standard.set(moi, forKey: key)
        }
    }

    /// Câu mới backend gửi cho chữ giao diện (khoá "=câu gốc", NoiDungApp.DoiChu) — dùng qua chu("…") bên dưới.
    static func doiChu(_ goc: String) -> String? {
        guard let s = daLuu["=" + goc], !s.isEmpty else { return nil }
        return s
    }

    static var napXuGhiChu: String { text("napXuGhiChu") }
    static var xoaTaiKhoanMoTa: String { text("xoaTaiKhoanMoTa") }
    static var hangGhiChu: String { text("hangGhiChu") }
    static var hopQuaTaiTro: String { text("hopQuaTaiTro") }
}

/// Chữ giao diện backend đổi được: Text(chu("Còn \(n) lượt mở")) — khoá gửi từ server là câu gốc, biến thay bằng %lld (số
/// nguyên) hoặc %@ (còn lại), vd "=Còn %lld lượt mở" → "Bạn còn %lld lượt". Không có câu đổi thì trả đúng câu gốc.
/// (22/11/2026: thay cách cũ object_setClass(Bundle.main) — SwiftUI KHÔNG tra Text("…") qua Bundle.localizedString,
/// thử trên máy thật câu server gửi không hiện. Script bọc: scripts/chu-app-khach/boc_chu_ios.py.)
func chu(_ c: Chu) -> String {
    guard let mau = NoiDung.doiChu(c.khoa) else { return c.goc }
    return Chu.dien(mau, c.giaTri)
}

struct Chu: ExpressibleByStringInterpolation {
    let khoa: String
    let goc: String
    let giaTri: [String]

    init(stringLiteral s: String) { khoa = s; goc = s; giaTri = [] }
    init(stringInterpolation p: Noi) { khoa = p.khoa; goc = p.goc; giaTri = p.giaTri }

    struct Noi: StringInterpolationProtocol {
        var khoa = "", goc = "", giaTri: [String] = []
        init(literalCapacity: Int, interpolationCount: Int) {}
        mutating func appendLiteral(_ s: String) { khoa += s; goc += s }
        mutating func appendInterpolation<T: BinaryInteger>(_ v: T) { them("%lld", String(v)) }
        mutating func appendInterpolation<T>(_ v: T) { them("%@", String(describing: v)) }
        private mutating func them(_ dinhDang: String, _ s: String) { khoa += dinhDang; goc += s; giaTri.append(s) }
    }

    /// Thay lần lượt %@ / %lld trong câu mới bằng giá trị biến (không dùng String(format:) — câu có "%" lẻ không vỡ).
    static func dien(_ mau: String, _ giaTri: [String]) -> String {
        var ra = "", con = Substring(mau), i = 0
        while let r = con.range(of: "%") {
            ra += con[..<r.lowerBound]
            let sau = con[r.upperBound...]
            let the = sau.hasPrefix("@") ? 1 : sau.hasPrefix("lld") ? 3 : 0
            if the > 0 {
                ra += i < giaTri.count ? giaTri[i] : ""
                i += 1
                con = sau.dropFirst(the)
            } else {
                ra += "%"
                con = sau
            }
        }
        return ra + con
    }
}
