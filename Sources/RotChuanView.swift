import AVFoundation
import SwiftUI
import UIKit

// MARK: - Rót Chuẩn (27/12/2026)
//
// Ngăn "Trò chơi" của tab Ưu đãi (thứ tự ngăn: UuDaiVoucherView). Chủ quán duyệt bản thử 27/12/2026 ("ổn, triển khai thật").
//
// Rót vào ẢNH LY THẬT của quán (ly tách nền của Thực đơn, menu-images-cat).
// - Phần đã rót hiện màu của ảnh thật; phần chưa rót là ly trong mờ (chính ảnh đó, xám và mờ, bỏ nắp).
// - Vạch rót nằm đúng mực nước trong ảnh, nên rót chuẩn thì ly giống hệt ảnh.
// - Rót xong mỗi ly: hiện nguyên ảnh thật (lấp đầy, đậy nắp, tên món) rồi mới sang ly kế.
//
// Luật ở máy chủ (Backend RotChuanService, GET/POST /api/dat-hang/tro-choi/rot-chuan):
// - Mỗi ngày MỘT bộ ly chung cho cả quán (chủ quán chọn) — máy chủ rút từ ds.json (scripts/rot-chuan/do_ly.py).
// - Mỗi ngày 3 lượt, lượt tính lúc bấm Chơi; lấy ván cao nhất mỗi ngày; điểm tuần = cộng các ngày.
// - Hết tuần top 3 nhận voucher (mục Voucher). Không đóng gói ảnh vào app: dùng ảnh Thực đơn đã tải sẵn.

fileprivate func rcMau(_ hex: UInt32, _ a: Double = 1) -> Color {
    let r = Double((hex >> 16) & 0xFF) / 255
    let g = Double((hex >> 8) & 0xFF) / 255
    let b = Double(hex & 0xFF) / 255
    return Color(red: r, green: g, blue: b, opacity: a)
}

fileprivate func rcMauHex(_ s: String) -> Color {
    var t = s.trimmingCharacters(in: .whitespaces)
    if t.hasPrefix("#") { t.removeFirst() }
    guard t.count == 6, let v = UInt32(t, radix: 16) else { return rcMau(0x8A5A36) }
    return rcMau(v)
}

fileprivate func rcEase(_ t: Double) -> Double {
    let k = min(1, max(0, t))
    return 1 - pow(1 - k, 3)
}

fileprivate func rcMauDiem(_ d: Int) -> Color {
    if d >= 100 { return rcMau(0xE3A008) }
    if d >= 70 { return rcMau(0x2E9E6B) }
    if d >= 40 { return rcMau(0xE07A1F) }
    return rcMau(0xC62828)
}

// MARK: - Dữ liệu món (JSON)

struct RCLopDto: Codable {
    let ten: String
    let mau: String
    let mauDam: String
    let toc: Double
    /// Hàng điểm ảnh (tính từ trên xuống, trên ảnh cao h) của mặt lớp này trong ảnh. App đổi ra mức rót 0…1.
    let dinh: Double
    let no: Double?
    let goiY: String?
    let len: Double?
    let tat: Double?
}

struct RCLyDto: Codable {
    let ma: String
    let ten: String
    let sanPhamId: String
    /// Ảnh ly tách nền của món trên menu (menu-images-cat/{anhId}.webp) và phiên bản ảnh lúc đo (?v=).
    /// Quán thay ảnh → v đổi → món tự ẩn khỏi trò chơi cho tới khi đo lại (vạch không còn khớp ảnh mới).
    let anhId: String
    let v: String
    /// Chiều cao ảnh (điểm ảnh) lúc đo. cat = hàng cắt bỏ nắp (miệng ly), day = hàng đáy ly.
    let h: Double
    let cat: Double
    let day: Double
    /// Bề rộng thân ly ở đáy (w0) và miệng (w1), tính theo bề rộng ảnh. tamX = tâm ly theo bề rộng ảnh.
    let w0: Double
    let w1: Double
    let tamX: Double
    let da: Double?
    let bac: Int?
    let goiY: String
    let lop: [RCLopDto]
    /// true = tạm ẩn món khỏi trò chơi.
    let an: Bool?
}

/// Giải mã từng phần tử riêng: một ly hỏng không làm hỏng cả bộ.
struct RCMoi<T: Decodable>: Decodable {
    let v: T?
    init(from decoder: Decoder) throws { v = try? T(from: decoder) }
}

struct RCDongBangDto: Decodable, Identifiable {
    let viTri: Int
    let ten: String
    let diem: Int
    let laBan: Bool
    /// Chữ giải máy chủ gửi sẵn, vd "-30%" (nil = không có giải).
    let giaiChu: String?
    /// 01/01/2027: hình tròn cạnh tên, máy chủ chọn (ảnh mình đặt / ảnh người khác đã duyệt / con vật). nil = máy chủ cũ → chữ cái.
    let avatarUrl: String?
    var id: Int { viTri }
}

struct RCGiaiCuaBanDto: Decodable {
    let viTri: Int
    let diem: Int
    let hetHan: String
    let daDung: Bool
    /// Câu máy chủ gửi sẵn, vd "Voucher giảm 30% đã vào mục Voucher".
    let chu: String?
}

/// GET /api/dat-hang/tro-choi/rot-chuan — bộ ly hôm nay, lượt, bảng tuần.
struct RCTrangThaiDto: Decodable {
    let bat: Bool
    let thongBao: String?
    let boLy: [RCLyDto]
    let tocDo: Double
    let vung: Double
    let luotToiDa: Int
    let luotDaChoi: Int
    let diemHomNay: Int?
    let diemTuan: Int
    let hangTuan: Int?
    let khongXepHang: Bool
    let kyLuc: Int
    let soNguoiChoi: Int
    let bang: [RCDongBangDto]
    let giai: [Double]
    let conGiay: Double
    let giaiCuaBan: RCGiaiCuaBanDto?
    let tuanTruoc: [RCDongBangDto]
    /// Chữ do máy chủ ráp sẵn (đổi mức giải/thể lệ không cần ra bản app): chip giải, thể lệ, câu dưới nút Chơi lại.
    let giaiChu: [String]
    let theLe: [String]
    let choiLai: String?
    /// Tên game (ds.json "ten").
    let ten: String?

    enum CodingKeys: String, CodingKey {
        case giaiChu, theLe, choiLai, ten
        case bat, thongBao, boLy, tocDo, vung, luotToiDa, luotDaChoi, diemHomNay, diemTuan, hangTuan, khongXepHang, kyLuc
        case soNguoiChoi, bang, giai, conGiay, giaiCuaBan, tuanTruoc
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        bat = (try? c.decode(Bool.self, forKey: .bat)) ?? false
        thongBao = try? c.decodeIfPresent(String.self, forKey: .thongBao)
        let moi: [RCMoi<RCLyDto>] = (try? c.decode([RCMoi<RCLyDto>].self, forKey: .boLy)) ?? []
        boLy = moi.compactMap { $0.v }
        tocDo = (try? c.decode(Double.self, forKey: .tocDo)) ?? 1
        vung = (try? c.decode(Double.self, forKey: .vung)) ?? 1.2
        luotToiDa = (try? c.decode(Int.self, forKey: .luotToiDa)) ?? 3
        luotDaChoi = (try? c.decode(Int.self, forKey: .luotDaChoi)) ?? 0
        diemHomNay = try? c.decodeIfPresent(Int.self, forKey: .diemHomNay)
        diemTuan = (try? c.decode(Int.self, forKey: .diemTuan)) ?? 0
        hangTuan = try? c.decodeIfPresent(Int.self, forKey: .hangTuan)
        khongXepHang = (try? c.decode(Bool.self, forKey: .khongXepHang)) ?? false
        kyLuc = (try? c.decode(Int.self, forKey: .kyLuc)) ?? 0
        soNguoiChoi = (try? c.decode(Int.self, forKey: .soNguoiChoi)) ?? 0
        bang = (try? c.decode([RCDongBangDto].self, forKey: .bang)) ?? []
        giai = (try? c.decode([Double].self, forKey: .giai)) ?? []
        conGiay = (try? c.decode(Double.self, forKey: .conGiay)) ?? 0
        giaiCuaBan = try? c.decodeIfPresent(RCGiaiCuaBanDto.self, forKey: .giaiCuaBan)
        tuanTruoc = (try? c.decode([RCDongBangDto].self, forKey: .tuanTruoc)) ?? []
        giaiChu = (try? c.decode([String].self, forKey: .giaiChu)) ?? []
        theLe = (try? c.decode([String].self, forKey: .theLe)) ?? []
        choiLai = try? c.decodeIfPresent(String.self, forKey: .choiLai)
        ten = (try? c.decodeIfPresent(String.self, forKey: .ten)).flatMap { $0.isEmpty ? nil : $0 }
    }
}

struct RCBatDauDto: Decodable {
    let luotId: String
    let luotConLai: Int
}

struct RCKetThucReq: Encodable {
    let luotId: String
    let diem: [Int]
}

struct RCKetThucDto: Decodable {
    let tong: Int
    let caoNhatHomNay: Bool
    let kyLucMoi: Bool
    let trangThai: RCTrangThaiDto
}

struct RCLop {
    let ten: String
    let mau: Color
    let mauDam: Color
    let toc: Double
    let vach: Double
    let no: Double
    let goiY: String?
    let len: Double
    let tat: Double
}

struct RCLy {
    let ma: String
    let ten: String
    let sanPhamId: String
    /// Bản nhỏ của Thực đơn (đã nằm sẵn trên đĩa nhờ Thực đơn tải ngầm) và bản đủ nét (tải 1 lần, ~50KB).
    let urlNho: URL
    let urlGoc: URL
    let catF: CGFloat
    let dayF: CGFloat
    let w0: CGFloat
    let w1: CGFloat
    let tamX: CGFloat
    let da: Double
    let bac: Int
    let goiY: String
    let lop: [RCLop]

    /// hinhAnhCat = URL ảnh ly tách nền của món đang có trên thực đơn. nil nếu ảnh đã đổi so với lúc đo, hoặc dữ liệu hỏng.
    init?(_ d: RCLyDto, hinhAnhCat: String) {
        guard d.h > 0, d.day > d.cat, d.cat >= 0, !d.lop.isEmpty, d.lop.count <= 4 else { return nil }
        guard let comp = URLComponents(string: hinhAnhCat) else { return nil }
        let vHienTai = comp.queryItems?.first(where: { $0.name == "v" })?.value ?? ""
        let tenFile = ((comp.path as NSString).lastPathComponent as NSString).deletingPathExtension
        guard vHienTai == d.v, tenFile.lowercased() == d.anhId.lowercased() else { return nil }
        let goc = hinhAnhCat.replacingOccurrences(of: "/menu-images-cat/nho/", with: "/menu-images-cat/")
        guard let uNho = URL(string: hinhAnhCat), let uGoc = URL(string: goc) else { return nil }
        var ds: [RCLop] = []
        var truoc: Double = 0
        for l in d.lop {
            let vach = (d.day - l.dinh) / (d.day - d.cat)
            guard vach > truoc + 0.04, vach < 0.985, l.toc > 0.05, l.toc < 2 else { return nil }
            ds.append(RCLop(ten: l.ten, mau: rcMauHex(l.mau), mauDam: rcMauHex(l.mauDam), toc: l.toc, vach: vach,
                            no: min(0.1, max(0, l.no ?? 0)), goiY: l.goiY,
                            len: min(1, max(0.05, l.len ?? 0.18)), tat: min(1, max(0.05, l.tat ?? 0.11))))
            truoc = vach
        }
        ma = d.ma
        ten = d.ten
        sanPhamId = d.sanPhamId
        urlNho = uNho
        urlGoc = uGoc
        catF = CGFloat(d.cat / d.h)
        dayF = CGFloat(d.day / d.h)
        w0 = CGFloat(d.w0)
        w1 = CGFloat(d.w1)
        tamX = CGFloat(d.tamX)
        da = min(0.9, max(0, d.da ?? 0))
        bac = d.bac ?? 2
        goiY = d.goiY
        lop = ds
    }
}

// MARK: - Kho: trạng thái máy chủ + ảnh của Thực đơn (không đóng gói ảnh trong app)

final class RCKho: ObservableObject {
    static let shared = RCKho()
    private static let goc = "https://api.denncoffee.com"

    @Published private(set) var tt: RCTrangThaiDto?
    /// Bộ ly hôm nay (thứ tự máy chủ, dễ → khó).
    @Published private(set) var cups: [RCLy] = []
    /// Ảnh theo URL: bản đủ nét nếu đã tải, không thì bản nhỏ của Thực đơn.
    @Published private(set) var anh: [String: UIImage] = [:]
    @Published private(set) var dangTai = false
    @Published private(set) var loi: String?
    /// Lúc nhận trạng thái — để đếm ngược tới hết tuần.
    private(set) var taiLuc = Date()

    func anhLy(_ m: RCLy) -> UIImage? { anh[m.urlGoc.absoluteString] ?? anh[m.urlNho.absoluteString] }
    var sanSang: Bool { !cups.isEmpty && cups.allSatisfy { anhLy($0) != nil } }
    var luotConLai: Int {
        guard let t = tt else { return 0 }
        return max(0, t.luotToiDa - t.luotDaChoi)
    }

    @MainActor
    func taiMoi() async {
        if dangTai { return }
        dangTai = true
        defer { dangTai = false }
        await RCKho.guiDiemCho()
        let env = await APIClient.shared.getRotChuan()
        guard env.isSuccess, let t = env.data else {
            if tt == nil { loi = env.message ?? chu("Chưa tải được trò chơi.") }
            return
        }
        loi = nil
        tt = t
        taiLuc = Date()
        cups = await RCKho.dungLy(t.boLy)
        // Ảnh: bản nhỏ của Thực đơn trước (thường đã nằm sẵn trên đĩa) → chơi được ngay; rồi bản đủ nét (~50KB/ly, 1 lần).
        for m in cups where anhLy(m) == nil {
            if let a = await ImageCache.shared.load(m.urlNho, px: 0) { anh[m.urlNho.absoluteString] = a }
        }
        for m in cups where anh[m.urlGoc.absoluteString] == nil {
            if let a = await ImageCache.shared.load(m.urlGoc, px: 0) { anh[m.urlGoc.absoluteString] = a }
        }
    }

    /// Sau mỗi ván: máy chủ trả trạng thái mới (lượt, điểm tuần, bảng) — cùng bộ ly.
    @MainActor
    func capNhat(_ t: RCTrangThaiDto) {
        tt = t
        taiLuc = Date()
    }

    /// Ảnh lấy đúng URL của Thực đơn để dùng lại ảnh đã tải. Ảnh trên menu đổi sau khi máy chủ chốt bộ ly hôm nay (hoặc
    /// Thực đơn chưa tải) thì vẫn chơi đúng bộ chung, ảnh theo số đo.
    private static func dungLy(_ ds: [RCLyDto]) async -> [RCLy] {
        var sp: [SanPham] = await APIClient.shared.getMenuDiskSnapshot()?.sanPhams ?? []
        if sp.isEmpty { sp = await APIClient.shared.getSanPhamList() }
        var anhMenu: [String: String] = [:]
        for s in sp {
            if let c = s.hinhAnhCat { anhMenu[s.id.lowercased()] = c }
        }
        var ra: [RCLy] = []
        for d in ds {
            if let c = anhMenu[d.sanPhamId.lowercased()], let m = RCLy(d, hinhAnhCat: c) {
                ra.append(m)
                continue
            }
            let u = "\(goc)/menu-images-cat/nho/\(d.anhId).webp?v=\(d.v)"
            if let m = RCLy(d, hinhAnhCat: u) { ra.append(m) }
        }
        return ra
    }

    // Điểm chưa gửi được (mất mạng lúc xong ván) — gửi lại lần mở ngăn sau, trong 20 phút như máy chủ cho phép.
    private static let kCho = "rotChuan.choGui"

    static func luuCho(luotId: String, diem: [Int]) {
        let v: [String: Any] = ["luotId": luotId, "diem": diem, "luc": Date().timeIntervalSince1970]
        UserDefaults.standard.set(v, forKey: kCho)
    }

    static func xoaCho() { UserDefaults.standard.removeObject(forKey: kCho) }

    static func laLoiMang(_ msg: String?) -> Bool {
        let m = msg ?? ""
        return m == chu("Không kết nối được server.") || m == chu("Server đang gặp sự cố, vui lòng thử lại sau ít phút.")
    }

    @MainActor
    static func guiDiemCho() async {
        guard let c = UserDefaults.standard.dictionary(forKey: kCho),
              let id = c["luotId"] as? String, let d = c["diem"] as? [Int], let luc = c["luc"] as? Double else { return }
        if Date().timeIntervalSince1970 - luc > 20 * 60 {
            xoaCho()
            return
        }
        let env = await APIClient.shared.ketThucRotChuan(luotId: id, diem: d)
        if env.isSuccess || !laLoiMang(env.message) { xoaCho() }
    }
}

fileprivate func rcHuy(_ viTri: Int) -> String {
    switch viTri {
    case 1: return "🥇"
    case 2: return "🥈"
    case 3: return "🥉"
    default: return "\(viTri)"
    }
}

// MARK: - Hình học: ly trên màn hình

struct RCHinh {
    let cx: CGFloat
    /// Đáy ly (mức 0) trên màn hình; cao = từ đáy tới miệng (mức 1).
    let day: CGFloat
    let cao: CGFloat
    let anhRect: CGRect
    let w0: CGFloat
    let w1: CGFloat

    var miengY: CGFloat { day - cao }
    func yMan(_ f: Double) -> CGFloat { day - CGFloat(f) * cao }
    func rong(_ f: Double) -> CGFloat { w0 + (w1 - w0) * CGFloat(f) }

    static func tinh(_ size: CGSize, ly: RCLy, tiLe: CGFloat, off: Double) -> RCHinh {
        let w = size.width
        let h = size.height
        let mat = h * 0.74
        let cao = min(h * 0.36, w * 0.62)
        let day = mat + h * 0.032
        let cx = w / 2 + CGFloat(off) * w
        let rh = cao / max(0.1, ly.dayF - ly.catF)
        let rw = rh * tiLe
        let rect = CGRect(x: cx - ly.tamX * rw, y: day - ly.dayF * rh, width: rw, height: rh)
        return RCHinh(cx: cx, day: day, cao: cao, anhRect: rect, w0: ly.w0 * rw, w1: ly.w1 * rw)
    }
}

// MARK: - Trò chơi

final class RCGame {
    enum Pha { case vao, cho, rot, no, cham, xem, anh, ra, het }
    struct Doan { var k: Int; var tu: Double; var den: Double }
    struct Hat {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var r: CGFloat
        var song: CGFloat
        var mau: Color
        /// 0 giọt, 1 sao, 2 pháo giấy
        var loai: Int
        var q: CGFloat
    }
    struct Pop { var chu: String; var phu: String; var mau: Color; var t: Double }
    struct Dai { var a: Double; var b: Double; var t: Double; var tot: Bool }
    struct KetQua { let tong: Int }

    static let wb: Double = 0.66
    static let aTot: Double = (RCGame.wb + 1) / 2

    let cups: [RCLy]
    /// Ảnh theo URL (RCKho.anh) — cập nhật giữa ván khi bản đủ nét tải xong.
    var anh: [String: UIImage]
    let tocDo: Double
    let vung: Double
    private let heSo: [Double]

    var i = 0
    var li = 0
    var y: Double = 0
    var doan: [Doan] = [Doan(k: 0, tu: 0, den: 0)]
    var flow: Double = 0
    var giu = false
    var tran = false
    var laySc: [Int] = []
    var diem: [Int] = []
    var pha: Pha = .vao
    var pt: Double = 0
    var time: Double = 0
    var off: Double = 1
    var lac: Double = 0
    var hat: [Hat] = []
    var pop: Pop?
    var dai: Dai?
    var diemHien: Double = 0
    var ketQua: KetQua?
    var tHet: Double = 0
    var size: CGSize = .zero
    private var y0: Double = 0
    private var truoc: Date?
    private var tickT: Double = 0

    private let rungRot = UIImpactFeedbackGenerator(style: .soft)
    private let rungNhe = UIImpactFeedbackGenerator(style: .light)
    private let rungBao = UINotificationFeedbackGenerator()

    /// Gọi khi xong ván với điểm từng ly (100/ly) — RCPhien gửi lên máy chủ.
    var khiXong: (([Int]) -> Void)?

    /// cups = bộ ly chung hôm nay (đúng thứ tự máy chủ). tocDo/vung do máy chủ gửi (ds.json).
    init(cups: [RCLy], anh: [String: UIImage], tocDo: Double, vung: Double) {
        self.anh = anh
        self.cups = cups
        self.tocDo = min(2, max(0.5, tocDo))
        self.vung = min(3, max(0.3, vung))
        heSo = cups.map { _ in Double.random(in: 0.93...1.08) }
        rungRot.prepare()
    }

    var ly: RCLy { cups[i] }
    var lop: RCLop { cups[i].lop[li] }
    func anhLy(_ c: RCLy) -> UIImage? { anh[c.urlGoc.absoluteString] ?? anh[c.urlNho.absoluteString] }

    func hinh() -> RCHinh {
        var tiLe: CGFloat = 0.66
        if let a = anhLy(ly), a.size.height > 0 { tiLe = a.size.width / a.size.height }
        return RCHinh.tinh(size, ly: ly, tiLe: tiLe, off: off)
    }

    // MARK: điều khiển

    func buoc(_ date: Date) {
        guard let t0 = truoc else { truoc = date; return }
        truoc = date
        let dt = min(0.05, date.timeIntervalSince(t0))
        if dt <= 0 { return }
        if pha == .het {
            time += dt
            tHet += dt
            capNhatHat(dt)
            return
        }
        capNhat(dt)
        RCAm.shared.rot(pha == .rot ? flow : 0)
    }

    func nhan() {
        guard pha == .cho else { return }
        giu = true
        pha = .rot
        pt = 0
        tickT = 0
        rungRot.prepare()
    }

    func tha() { giu = false }

    // MARK: vòng lặp

    private func wEff(_ c: RCLy, _ muc: Double) -> Double {
        let w = RCGame.wb + (1 - RCGame.wb) * muc
        return (c.da > 0 && muc < c.da) ? w * 0.62 : w
    }

    private func capNhat(_ dt: Double) {
        time += dt
        pt += dt
        let c = ly
        let l = lop
        switch pha {
        case .vao:
            off = 1 - rcEase(pt / 0.45)
            if pt >= 0.45 { off = 0; pha = .cho; pt = 0 }
        case .cho:
            break
        case .rot:
            if giu { flow = min(1, flow + dt / l.len) } else { flow = max(0, flow - dt / l.tat) }
            let toc = l.toc * tocDo * heSo[i] * RCGame.aTot * flow
            for _ in 0..<4 { y += toc * (dt / 4) / wEff(c, y) }
            if y >= 1 { y = 1; batTran() }
            doan[doan.count - 1].den = y
            if flow > 0.3 {
                tickT += dt
                if tickT >= 0.07 {
                    tickT = 0
                    rungRot.impactOccurred(intensity: CGFloat(0.3 + 0.6 * y))
                }
                if Double.random(in: 0..<1) < 0.6 { giotBan() }
            }
            if !giu && flow <= 0 {
                pha = (l.no > 0 && !tran) ? .no : .cham
                pt = 0
                y0 = y
            }
        case .no:
            y = min(1, y0 + l.no * rcEase(pt / 0.7))
            doan[doan.count - 1].den = y
            if y >= 1 && !tran { batTran() }
            if pt >= 0.7 { pha = .cham; pt = 0 }
        case .cham:
            cham()
        case .xem:
            if pt >= (tran ? 1.3 : 0.95) { tiep() }
        case .anh:
            if pt >= 1.7 { pha = .ra; pt = 0 }
        case .ra:
            off = -rcEase(pt / 0.35)
            if pt >= 0.35 {
                if i >= cups.count - 1 { ketThuc() } else { i += 1; vaoLy() }
            }
        case .het:
            break
        }
        lac *= pow(0.02, dt)
        if pop != nil { pop!.t += dt }
        if dai != nil { dai!.t += dt }
        capNhatHat(dt)
    }

    private func vaoLy() {
        li = 0
        y = 0
        doan = [Doan(k: 0, tu: 0, den: 0)]
        flow = 0
        giu = false
        tran = false
        laySc = []
        off = 1
        pha = .vao
        pt = 0
        pop = nil
        dai = nil
        rungNhe.impactOccurred()
    }

    private func batTran() {
        if tran { return }
        tran = true
        giu = false
        rungBao.notificationOccurred(.error)
        RCAm.shared.phat(.tran)
        if !UIAccessibility.isReduceMotionEnabled { lac = 10 }
        let L = hinh()
        let mau = lop.mau
        for k in 0..<18 {
            let ben: CGFloat = k % 2 == 0 ? -1 : 1
            let p = Hat(x: L.cx + ben * (L.w1 / 2 + 2), y: L.miengY + CGFloat.random(in: -2...6),
                        vx: ben * CGFloat.random(in: 10...50), vy: CGFloat.random(in: -30...40),
                        r: CGFloat.random(in: 2...4.5), song: 1, mau: mau, loai: 0, q: 0)
            hat.append(p)
        }
    }

    private func giotBan() {
        let L = hinh()
        let p = Hat(x: L.cx + CGFloat.random(in: -5...8), y: L.yMan(y),
                    vx: CGFloat.random(in: -40...40), vy: CGFloat.random(in: (-90)...(-40)),
                    r: CGFloat.random(in: 1...2.4), song: 0.5, mau: lop.mau, loai: 0, q: 0)
        hat.append(p)
    }

    private func lamSao(_ x: CGFloat, _ yy: CGFloat) {
        for k in 0..<14 {
            let a = CGFloat.pi * 2 * CGFloat(k) / 14
            let v = CGFloat.random(in: 60...140)
            let mau: Color = k % 2 == 0 ? .white : rcMau(0xFFC94A)
            let p = Hat(x: x, y: yy, vx: cos(a) * v, vy: sin(a) * v - 30,
                        r: CGFloat.random(in: 3...6), song: 1, mau: mau, loai: 1, q: 0)
            hat.append(p)
        }
    }

    private func cham() {
        let c = ly
        let l = lop
        let sai = (y - l.vach) * 100
        let e = abs(sai)
        var sc = 0
        if !tran {
            if e <= vung { sc = 100 } else { sc = Int(max(0, 100 - (e - vung) * 9).rounded()) }
        }
        laySc.append(sc)
        let chuPop: String
        let mau: Color
        if tran {
            chuPop = chu("Tràn ly!")
            mau = rcMau(0xFF8A7A)
        } else if sc == 100 {
            chuPop = chu("Chuẩn!")
            mau = rcMau(0xFFC94A)
            rungBao.notificationOccurred(.success)
            RCAm.shared.phat(.chuan)
            let L = hinh()
            lamSao(L.cx, L.yMan(l.vach))
        } else if sc >= 85 {
            chuPop = chu("Rất sát")
            mau = rcMau(0xB9F0A0)
            rungNhe.impactOccurred()
            RCAm.shared.phat(.tot)
        } else if sc >= 60 {
            chuPop = sai < 0 ? chu("Hơi thiếu") : chu("Hơi quá")
            mau = rcMau(0xFFE08A)
            RCAm.shared.phat(.vua)
        } else {
            chuPop = sai < 0 ? chu("Thiếu nhiều") : chu("Quá vạch")
            mau = rcMau(0xFFB199)
            RCAm.shared.phat(.kem)
        }
        pop = Pop(chu: chuPop, phu: "+\(sc)", mau: mau, t: 0)
        dai = (tran || sc == 100) ? nil : Dai(a: l.vach, b: y, t: 0, tot: sc >= 85)
        pha = .xem
        pt = 0
        let daCo = Double(diem.reduce(0, +))
        diemHien = daCo + Double(laySc.reduce(0, +)) / Double(c.lop.count)
    }

    private func tiep() {
        pop = nil
        dai = nil
        let c = ly
        if !tran && li < c.lop.count - 1 {
            li += 1
            doan.append(Doan(k: li, tu: y, den: y))
            flow = 0
            pha = .cho
            pt = 0
        } else {
            var tb = 0
            if !tran && !laySc.isEmpty {
                tb = Int((Double(laySc.reduce(0, +)) / Double(laySc.count)).rounded())
            }
            diem.append(tb)
            diemHien = Double(diem.reduce(0, +))
            pha = .anh
            pt = 0
            rungNhe.impactOccurred()
        }
    }

    private func ketThuc() {
        pha = .het
        tHet = 0
        let tong = diem.reduce(0, +)
        ketQua = KetQua(tong: tong)
        khiXong?(diem)
        RCAm.shared.phat(.xong)
        if tong >= 80 * cups.count {
            phaoGiay()
            rungBao.notificationOccurred(.success)
        }
    }

    private func phaoGiay() {
        let mau: [Color] = [rcMau(0xFFC94A), rcMau(0xFF9A2E), .white, rcMau(0x7CC9C0), rcMau(0xE65100)]
        let w = max(size.width, 100)
        let h = max(size.height, 100)
        for k in 0..<70 {
            let p = Hat(x: CGFloat.random(in: 0...w), y: CGFloat.random(in: (-h * 0.4)...(-10)),
                        vx: CGFloat.random(in: -30...30), vy: CGFloat.random(in: 60...160),
                        r: CGFloat.random(in: 3...6), song: 1, mau: mau[k % 5], loai: 2, q: CGFloat.random(in: 0...6))
            hat.append(p)
        }
    }

    private func capNhatHat(_ dt: Double) {
        let d = CGFloat(dt)
        let duoi = size.height + 20
        var con: [Hat] = []
        con.reserveCapacity(hat.count)
        for var p in hat {
            let trongLuc: CGFloat = p.loai == 2 ? 30 : 420
            p.vy += trongLuc * d
            p.x += p.vx * d
            p.y += p.vy * d
            let tat: CGFloat = p.loai == 2 ? 0.25 : (p.loai == 1 ? 1.6 : 0.9)
            p.song -= d * tat
            if p.song > 0 && p.y < duoi { con.append(p) }
        }
        hat = con
    }
}

// MARK: - Vẽ

enum RCVe {
    /// Một khúc của chất lỏng trong ly theo mức rót [a, b]. anh = lộ ảnh thật; ngược lại tô màu phẳng của lớp k.
    struct Manh { let a: Double; let b: Double; let anh: Bool; let k: Int; let tren: Bool }

    static func khung(_ ctx: GraphicsContext, size: CGSize, g: RCGame) {
        let w = size.width
        let h = size.height
        guard w > 10, h > 10, !g.cups.isEmpty else { return }
        nen(ctx, w: w, h: h, mat: h * 0.74)
        var c = ctx
        if g.lac > 0.3 {
            let l = CGFloat(g.lac)
            c.translateBy(x: CGFloat.random(in: -l...l), y: CGFloat.random(in: -l...l) * 0.6)
        }
        let ly = g.ly
        let L = g.hinh()
        veLy(c, g: g, ly: ly, L: L)
        if g.pha != .anh && g.pha != .ra && g.pha != .het {
            veDai(c, g: g, L: L)
            for j in 0..<ly.lop.count { veVach(c, g: g, ly: ly, j: j, L: L, w: w) }
        }
        veBinhVaDong(c, g: g, ly: ly, L: L)
        let hatGame: [RCGame.Hat] = g.hat.filter { $0.loai != 2 }
        veHat(c, hatGame, time: g.time)
        if let p = g.pop { vePop(c, p, L: L) }
        if g.pha == .anh || g.pha == .ra { veTen(c, g: g, ly: ly, L: L) }
    }

    static func nen(_ ctx: GraphicsContext, w: CGFloat, h: CGFloat, mat: CGFloat) {
        let tuong = Gradient(stops: [
            .init(color: rcMau(0x7CC9C0), location: 0),
            .init(color: rcMau(0x3F9690), location: 0.55),
            .init(color: rcMau(0x0E585A), location: 1)
        ])
        let tam = CGPoint(x: w * 0.5, y: mat * 0.62)
        ctx.fill(Path(CGRect(x: 0, y: 0, width: w, height: mat)),
                 with: .radialGradient(tuong, center: tam, startRadius: 10, endRadius: hypot(w, mat) * 0.62))
        // kệ sau quầy
        let ky = mat * 0.34
        let toi = rcMau(0x043234, 0.22)
        let ke: [(CGFloat, CGFloat, CGFloat)] = [(0.07, 0.13, 0.10), (0.20, 0.10, 0.08), (0.80, 0.09, 0.12), (0.90, 0.14, 0.09)]
        for k in ke {
            let x = w * k.0
            let hh = mat * k.1
            let ww = w * k.2
            ctx.fill(Path(roundedRect: CGRect(x: x - ww / 2, y: ky - hh, width: ww, height: hh), cornerRadius: 6), with: .color(toi))
            ctx.fill(Path(CGRect(x: x - ww * 0.32, y: ky - hh - mat * 0.018, width: ww * 0.64, height: mat * 0.018)), with: .color(toi))
        }
        ctx.fill(Path(CGRect(x: 0, y: ky, width: w, height: 5)), with: .color(rcMau(0x043234, 0.3)))
        ctx.fill(Path(CGRect(x: 0, y: ky, width: w, height: 1.5)), with: .color(Color.white.opacity(0.12)))
        // quầy gỗ
        let mt = h * 0.055
        let matQuay = Gradient(colors: [rcMau(0xE9BB85), rcMau(0xC98D55)])
        ctx.fill(Path(CGRect(x: 0, y: mat, width: w, height: mt)),
                 with: .linearGradient(matQuay, startPoint: CGPoint(x: 0, y: mat), endPoint: CGPoint(x: 0, y: mat + mt)))
        let thanQuay = Gradient(colors: [rcMau(0x94592F), rcMau(0x5F381C)])
        ctx.fill(Path(CGRect(x: 0, y: mat + mt, width: w, height: h - mat - mt)),
                 with: .linearGradient(thanQuay, startPoint: CGPoint(x: 0, y: mat + mt), endPoint: CGPoint(x: 0, y: h)))
        ctx.fill(Path(CGRect(x: 0, y: mat, width: w, height: 2)), with: .color(rcMau(0xFFF4DC, 0.6)))
        ctx.fill(Path(CGRect(x: 0, y: mat + mt, width: w, height: 3)), with: .color(Color.black.opacity(0.22)))
        var van = Path()
        for k in 1..<6 {
            let yy = mat + mt + (h - mat - mt) * CGFloat(k) / 6
            van.move(to: CGPoint(x: 0, y: yy))
            var x: CGFloat = 0
            while x <= w + 24 {
                let lech: CGFloat = sin(x * 0.02 + CGFloat(k) * 2) * 2.5
                van.addLine(to: CGPoint(x: x, y: yy + lech))
                x += 24
            }
        }
        ctx.stroke(van, with: .color(rcMau(0x281206, 0.16)), lineWidth: 1.2)
    }

    /// Thân ly gần đúng (hình thang bo đáy) — để tô màu phẳng không lem ra ngoài ly.
    static func duongLy(_ L: RCHinh, co: CGFloat = 0.95) -> Path {
        let tT = L.w1 * co / 2
        let tD = L.w0 * co / 2
        let yT = L.miengY
        let yD = L.day
        let r = min(tD * 0.35, 18)
        var p = Path()
        p.move(to: CGPoint(x: L.cx - tT, y: yT))
        p.addLine(to: CGPoint(x: L.cx + tT, y: yT))
        p.addLine(to: CGPoint(x: L.cx + tD, y: yD - r))
        p.addQuadCurve(to: CGPoint(x: L.cx + tD - r, y: yD), control: CGPoint(x: L.cx + tD, y: yD))
        p.addLine(to: CGPoint(x: L.cx - tD + r, y: yD))
        p.addQuadCurve(to: CGPoint(x: L.cx - tD, y: yD - r), control: CGPoint(x: L.cx - tD, y: yD))
        p.closeSubpath()
        return p
    }

    static func chiaManh(_ g: RCGame, ly: RCLy) -> [Manh] {
        var ra: [Manh] = []
        for d in g.doan {
            let a = d.tu
            let b = d.den
            if b - a < 0.0005 { continue }
            let z0: Double = d.k == 0 ? 0 : ly.lop[d.k - 1].vach
            let z1: Double = ly.lop[d.k].vach
            // lớp trước rót thiếu → phần lớp này nằm dưới vùng ảnh của nó: tô màu phẳng
            if a < z0 { ra.append(Manh(a: a, b: min(b, z0), anh: false, k: d.k, tren: false)) }
            let pa = max(a, z0)
            let pb = min(b, z1)
            if pb > pa { ra.append(Manh(a: pa, b: pb, anh: true, k: d.k, tren: false)) }
            // rót quá vạch → phần dư tô màu phẳng
            if b > z1 { ra.append(Manh(a: max(a, z1), b: b, anh: false, k: d.k, tren: false)) }
        }
        var iTren = -1
        var bMax: Double = -1
        for (j, m) in ra.enumerated() where m.b > bMax {
            bMax = m.b
            iTren = j
        }
        if iTren >= 0 {
            let m = ra[iTren]
            ra[iTren] = Manh(a: m.a, b: m.b, anh: m.anh, k: m.k, tren: true)
        }
        return ra
    }

    static func doCaoSong(_ g: RCGame, rx: CGFloat) -> CGFloat {
        let dao: Double = 1 + 0.25 * sin(g.time * 14) * min(1, g.flow)
        return rx * 0.11 * CGFloat(dao)
    }

    static func hinhManh(_ L: RCHinh, _ m: Manh, g: RCGame) -> Path {
        let x0 = L.anhRect.minX - 4
        let x1 = L.anhRect.maxX + 4
        let duoiDay: CGFloat = m.a <= 0.0001 ? 8 : 0.5
        let yA = L.yMan(m.a) + duoiDay
        let yB = L.yMan(m.b)
        var p = Path()
        if m.tren {
            let rx = L.rong(m.b) / 2
            let ry = doCaoSong(g, rx: rx) * 1.33
            p.move(to: CGPoint(x: x0, y: yA))
            p.addLine(to: CGPoint(x: x0, y: yB))
            p.addLine(to: CGPoint(x: L.cx - rx, y: yB))
            p.addCurve(to: CGPoint(x: L.cx + rx, y: yB),
                       control1: CGPoint(x: L.cx - rx, y: yB - ry),
                       control2: CGPoint(x: L.cx + rx, y: yB - ry))
            p.addLine(to: CGPoint(x: x1, y: yB))
            p.addLine(to: CGPoint(x: x1, y: yA))
            p.closeSubpath()
        } else {
            p.addRect(CGRect(x: x0, y: yB, width: x1 - x0, height: max(0, yA - yB)))
        }
        return p
    }

    static func veLy(_ ctx: GraphicsContext, g: RCGame, ly: RCLy, L: RCHinh) {
        var c = ctx
        // nhún nhẹ lúc hiện ảnh thật
        if g.pha == .anh {
            let k = min(1, max(0, (g.pt - 0.55) / 0.5))
            let s = CGFloat(1 + 0.05 * sin(k * Double.pi))
            c.translateBy(x: L.cx, y: L.day)
            c.scaleBy(x: s, y: s)
            c.translateBy(x: -L.cx, y: -L.day)
        }
        // bóng ly trên quầy
        let bong = CGRect(x: L.cx - L.w0 * 0.62, y: L.day - 7, width: L.w0 * 1.24, height: 14)
        c.fill(Path(ellipseIn: bong), with: .color(Color.black.opacity(0.18)))

        let daXong = g.pha == .ra || g.pha == .het || (g.pha == .anh && g.pt >= 0.75)
        guard let a = g.anhLy(ly) else {
            veLyVe(c, g: g, ly: ly, L: L, daXong: daXong)
            return
        }
        let r = c.resolve(Image(uiImage: a))
        if daXong {
            c.draw(r, in: L.anhRect)
            veBong(c, g: g, r: r, L: L)
            return
        }
        let than = Path(CGRect(x: L.anhRect.minX - 4, y: L.miengY,
                               width: L.anhRect.width + 8, height: L.anhRect.maxY - L.miengY + 4))
        // 1. ly trống: chính ảnh thật, xám trong mờ, bỏ nắp
        var m = c
        m.clip(to: than)
        m.opacity = 0.55
        m.addFilter(.grayscale(1))
        m.addFilter(.brightness(0.18))
        m.draw(r, in: L.anhRect)
        // 2. phần đã rót
        let manh = chiaManh(g, ly: ly)
        var duongAnh = Path()
        for x in manh where x.anh { duongAnh.addPath(hinhManh(L, x, g: g)) }
        if !duongAnh.isEmpty {
            var p = c
            p.clip(to: than)
            p.clip(to: duongAnh)
            p.draw(r, in: L.anhRect)
        }
        var f = c
        f.clip(to: duongLy(L))
        for x in manh where !x.anh {
            let l = ly.lop[x.k]
            let tron = Gradient(colors: [l.mau, l.mauDam])
            f.fill(hinhManh(L, x, g: g), with: .linearGradient(tron,
                                                               startPoint: CGPoint(x: L.cx - L.w1 / 2, y: 0),
                                                               endPoint: CGPoint(x: L.cx + L.w1 / 2, y: 0)))
        }
        if g.y > 0.004 { veMat(f, g: g, L: L) }
        // 3. hiện ảnh thật: lấp đầy rồi đậy nắp
        if g.pha == .anh {
            var o = c
            o.clip(to: than)
            o.opacity = rcEase(g.pt / 0.35)
            o.draw(r, in: L.anhRect)
            let k2 = rcEase((g.pt - 0.3) / 0.35)
            if k2 > 0 {
                var n = c
                n.translateBy(x: 0, y: -CGFloat(1 - k2) * 30)
                n.clip(to: Path(CGRect(x: L.anhRect.minX - 4, y: L.anhRect.minY - 4,
                                       width: L.anhRect.width + 8, height: L.miengY - L.anhRect.minY + 5)))
                n.opacity = k2
                n.draw(r, in: L.anhRect)
            }
        }
    }

    /// Không có ảnh (lỗi đóng gói): vẽ ly đơn giản bằng màu phẳng.
    static func veLyVe(_ ctx: GraphicsContext, g: RCGame, ly: RCLy, L: RCHinh, daXong: Bool) {
        let khung = duongLy(L, co: 1)
        ctx.fill(khung, with: .color(Color.white.opacity(0.22)))
        var f = ctx
        f.clip(to: khung)
        if daXong {
            var a: Double = 0
            for l in ly.lop {
                f.fill(hinhManh(L, Manh(a: a, b: l.vach, anh: false, k: 0, tren: false), g: g), with: .color(l.mau))
                a = l.vach
            }
        } else {
            for x in chiaManh(g, ly: ly) {
                f.fill(hinhManh(L, x, g: g), with: .color(ly.lop[x.k].mau))
            }
            if g.y > 0.004 { veMat(f, g: g, L: L) }
        }
        ctx.stroke(khung, with: .color(Color.white.opacity(0.6)), lineWidth: 2)
    }

    static func veMat(_ ctx: GraphicsContext, g: RCGame, L: RCHinh) {
        let ys = L.yMan(g.y)
        let rx = L.rong(g.y) / 2
        let ry = doCaoSong(g, rx: rx)
        let e = Path(ellipseIn: CGRect(x: L.cx - rx, y: ys - ry, width: rx * 2, height: ry * 2))
        ctx.fill(e, with: .color(Color.white.opacity(0.10)))
        ctx.stroke(e, with: .color(Color.white.opacity(0.35)), lineWidth: 1.2)
    }

    /// Vệt sáng lướt qua ly lúc hiện ảnh thật.
    static func veBong(_ ctx: GraphicsContext, g: RCGame, r: GraphicsContext.ResolvedImage, L: RCHinh) {
        guard g.pha == .anh else { return }
        let k = (g.pt - 0.8) / 0.55
        guard k > 0 && k < 1 else { return }
        let rect = L.anhRect
        var s = ctx
        s.clipToLayer { l in
            l.draw(r, in: rect)
        }
        let x = rect.minX - rect.width * 0.5 + rect.width * 2 * CGFloat(k)
        var band = Path()
        band.move(to: CGPoint(x: x, y: rect.minY))
        band.addLine(to: CGPoint(x: x + rect.width * 0.22, y: rect.minY))
        band.addLine(to: CGPoint(x: x - rect.width * 0.18, y: rect.maxY))
        band.addLine(to: CGPoint(x: x - rect.width * 0.40, y: rect.maxY))
        band.closeSubpath()
        s.fill(band, with: .color(Color.white.opacity(0.28)))
    }

    static func veDai(_ ctx: GraphicsContext, g: RCGame, L: RCHinh) {
        guard let d = g.dai, g.pha == .xem else { return }
        let yA = L.yMan(d.a)
        let yB = L.yMan(d.b)
        let k = min(1, d.t * 5)
        let mau: Color = d.tot ? rcMau(0x96F078, 0.34 * k) : rcMau(0xFF463C, 0.34 * k)
        var f = ctx
        f.clip(to: duongLy(L))
        f.fill(Path(CGRect(x: L.anhRect.minX, y: min(yA, yB), width: L.anhRect.width, height: abs(yB - yA))), with: .color(mau))
    }

    static func veVach(_ ctx: GraphicsContext, g: RCGame, ly: RCLy, j: Int, L: RCHinh, w: CGFloat) {
        let l = ly.lop[j]
        let yv = L.yMan(l.vach)
        let nua = L.rong(l.vach) / 2 * 0.94
        let sang = j == g.li
        let xong = j < g.li || (j == g.li && g.pha == .xem)
        var c = ctx
        if xong {
            c.opacity = 0.45
        } else if sang {
            c.opacity = 0.75 + 0.25 * sin(g.time * 6)
        } else {
            c.opacity = 0.5
        }
        var duong = Path()
        duong.move(to: CGPoint(x: L.cx - nua, y: yv))
        duong.addLine(to: CGPoint(x: L.cx + nua, y: yv))
        let net = StrokeStyle(lineWidth: 3, dash: [8, 6])
        c.stroke(duong.offsetBy(dx: 0, dy: 1.5), with: .color(rcMau(0x001E1E, 0.55)), style: net)
        c.stroke(duong, with: .color(.white), style: net)
        guard sang && !xong else { return }
        let nhan = ly.lop.count > 1 ? l.ten : chu("Vạch")
        let txt = c.resolve(Text(nhan).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(rcMau(0x4A2A00)))
        let co = txt.measure(in: CGSize(width: 300, height: 40))
        let pw = co.width + 16
        let ph: CGFloat = 24
        var x = L.cx + L.w1 / 2 + 14
        if x + pw > w - 6 { x = w - 6 - pw }
        var muiTen = Path()
        muiTen.move(to: CGPoint(x: x - 9, y: yv))
        muiTen.addLine(to: CGPoint(x: x, y: yv - 7))
        muiTen.addLine(to: CGPoint(x: x, y: yv + 7))
        muiTen.closeSubpath()
        c.opacity = 1
        c.fill(muiTen, with: .color(rcMau(0xFFC94A)))
        c.fill(Path(roundedRect: CGRect(x: x, y: yv - ph / 2, width: pw, height: ph), cornerRadius: 12), with: .color(rcMau(0xFFC94A)))
        c.draw(txt, at: CGPoint(x: x + 8, y: yv), anchor: .leading)
    }

    static func veBinhVaDong(_ ctx: GraphicsContext, g: RCGame, ly: RCLy, L: RCHinh) {
        var hien: Double = 1
        switch g.pha {
        case .anh: hien = 1 - rcEase(g.pt / 0.3)
        case .ra, .het: hien = 0
        case .vao: hien = rcEase(g.pt / 0.45)
        default: hien = 1
        }
        guard hien > 0.01 else { return }
        let l = ly.lop[g.li]
        let nghieng: Double = g.pha == .rot ? rcEase(min(1, g.flow * 1.4)) : 0
        let s: CGFloat = min(L.w1 * 0.62, 100)
        let px = L.cx + L.w1 * 0.42 + s * 0.25
        let py = L.miengY - s * 1.05
        let a = CGFloat(-0.95 * nghieng)
        var b = ctx
        b.opacity = hien
        var p = b
        p.translateBy(x: px, y: py)
        p.rotate(by: .radians(Double(a)))
        // tay cầm
        var tay = Path()
        tay.move(to: CGPoint(x: s * 0.34, y: -s * 0.28))
        tay.addQuadCurve(to: CGPoint(x: s * 0.36, y: s * 0.26), control: CGPoint(x: s * 0.72, y: -s * 0.12))
        p.stroke(tay, with: .color(rcMau(0x8D99A3)), style: StrokeStyle(lineWidth: s * 0.09, lineCap: .round))
        // thân inox
        var than = Path()
        than.move(to: CGPoint(x: -s * 0.3, y: -s * 0.42))
        than.addLine(to: CGPoint(x: s * 0.3, y: -s * 0.42))
        than.addLine(to: CGPoint(x: s * 0.38, y: s * 0.36))
        than.addQuadCurve(to: CGPoint(x: s * 0.3, y: s * 0.44), control: CGPoint(x: s * 0.38, y: s * 0.44))
        than.addLine(to: CGPoint(x: -s * 0.3, y: s * 0.44))
        than.addQuadCurve(to: CGPoint(x: -s * 0.38, y: s * 0.36), control: CGPoint(x: -s * 0.38, y: s * 0.44))
        than.closeSubpath()
        let inox = Gradient(stops: [
            .init(color: rcMau(0xF4F7F9), location: 0),
            .init(color: rcMau(0xC9D2D9), location: 0.35),
            .init(color: rcMau(0x9AA7B1), location: 0.7),
            .init(color: rcMau(0xDFE6EA), location: 1)
        ])
        let toInox = GraphicsContext.Shading.linearGradient(inox, startPoint: CGPoint(x: -s * 0.4, y: 0), endPoint: CGPoint(x: s * 0.4, y: 0))
        p.fill(than, with: toInox)
        var voi = Path()
        voi.move(to: CGPoint(x: -s * 0.3, y: -s * 0.42))
        voi.addLine(to: CGPoint(x: -s * 0.5, y: -s * 0.5))
        voi.addLine(to: CGPoint(x: -s * 0.29, y: -s * 0.3))
        voi.closeSubpath()
        p.fill(voi, with: toInox)
        var mieng = Path()
        mieng.move(to: CGPoint(x: -s * 0.3, y: -s * 0.42))
        mieng.addLine(to: CGPoint(x: s * 0.3, y: -s * 0.42))
        p.stroke(mieng, with: .color(rcMau(0x3C4650, 0.35)), lineWidth: 1.2)
        p.fill(Path(CGRect(x: -s * 0.22, y: -s * 0.34, width: s * 0.07, height: s * 0.7)), with: .color(Color.white.opacity(0.55)))
        if ly.lop.count > 1 {
            p.fill(Path(roundedRect: CGRect(x: -s * 0.2, y: -s * 0.02, width: s * 0.4, height: s * 0.2), cornerRadius: s * 0.05),
                   with: .color(l.mau))
        }
        // dòng nước từ vòi xuống mặt nước
        guard g.pha == .rot && g.flow > 0.02 else { return }
        let vx = -s * 0.5
        let vy = -s * 0.5
        let voiX = px + vx * cos(a) - vy * sin(a)
        let voiY = py + vx * sin(a) + vy * cos(a)
        let cat: CGFloat = g.giu ? 0 : CGFloat(1 - g.flow)
        let den = CGPoint(x: L.cx + 3, y: L.yMan(g.y) + 2)
        veDong(b, tu: CGPoint(x: voiX, y: voiY), den: den, rong: CGFloat(2.5 + 5 * g.flow), mau: l.mau, cat: cat)
    }

    static func veDong(_ ctx: GraphicsContext, tu: CGPoint, den: CGPoint, rong: CGFloat, mau: Color, cat: CGFloat) {
        let yS = tu.y + (den.y - tu.y) * cat
        let xS = tu.x + (den.x - tu.x) * cat * 0.6
        let giuaY = (yS + den.y) / 2 - 10
        var d = Path()
        d.move(to: CGPoint(x: xS, y: yS))
        d.addQuadCurve(to: den, control: CGPoint(x: den.x + 2, y: giuaY))
        ctx.stroke(d, with: .color(mau), style: StrokeStyle(lineWidth: rong, lineCap: .round))
        var s = Path()
        s.move(to: CGPoint(x: xS - rong * 0.2, y: yS))
        s.addQuadCurve(to: CGPoint(x: den.x - rong * 0.2, y: den.y), control: CGPoint(x: den.x - rong * 0.2, y: giuaY))
        ctx.stroke(s, with: .color(Color.white.opacity(0.35)), style: StrokeStyle(lineWidth: max(1, rong * 0.28), lineCap: .round))
    }

    static func veHat(_ ctx: GraphicsContext, _ ds: [RCGame.Hat], time: Double) {
        for p in ds {
            var c = ctx
            c.opacity = Double(min(1, max(0, p.song)))
            if p.loai == 1 {
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: .radians(Double(p.song * 4)))
                var sao = Path()
                sao.move(to: CGPoint(x: 0, y: -p.r))
                sao.addLine(to: CGPoint(x: p.r * 0.35, y: 0))
                sao.addLine(to: CGPoint(x: 0, y: p.r))
                sao.addLine(to: CGPoint(x: -p.r * 0.35, y: 0))
                sao.closeSubpath()
                c.fill(sao, with: .color(p.mau))
            } else if p.loai == 2 {
                c.translateBy(x: p.x, y: p.y)
                c.rotate(by: .radians(Double(p.q) + time * 3))
                c.fill(Path(CGRect(x: -p.r, y: -p.r * 0.45, width: p.r * 2, height: p.r * 0.9)), with: .color(p.mau))
            } else {
                c.fill(Path(ellipseIn: CGRect(x: p.x - p.r, y: p.y - p.r, width: p.r * 2, height: p.r * 2)), with: .color(p.mau))
            }
        }
    }

    static func vePop(_ ctx: GraphicsContext, _ p: RCGame.Pop, L: RCHinh) {
        let k = min(1, p.t / 0.18)
        let sc = CGFloat(0.6 + 0.4 * rcEase(k))
        let y = L.miengY - 30 - CGFloat(min(10, p.t * 14))
        var c = ctx
        c.translateBy(x: L.cx, y: y)
        c.scaleBy(x: sc, y: sc)
        c.addFilter(.shadow(color: Color.black.opacity(0.6), radius: 2.5, x: 0, y: 1))
        let to = c.resolve(Text(p.chu).font(.system(size: 34, weight: .black, design: .rounded)).foregroundColor(p.mau))
        c.draw(to, at: .zero, anchor: .bottom)
        let nho = c.resolve(Text(p.phu).font(.system(size: 21, weight: .black, design: .rounded)).foregroundColor(.white))
        c.draw(nho, at: CGPoint(x: 0, y: 2), anchor: .top)
    }

    /// Tên món dưới ly lúc hiện ảnh thật.
    static func veTen(_ ctx: GraphicsContext, g: RCGame, ly: RCLy, L: RCHinh) {
        let k: Double = g.pha == .anh ? rcEase((g.pt - 0.5) / 0.35) : 1
        guard k > 0 else { return }
        var c = ctx
        c.opacity = k
        let txt = c.resolve(Text(ly.ten).font(.system(size: 19, weight: .heavy, design: .rounded)).foregroundColor(.white))
        let co = txt.measure(in: CGSize(width: 400, height: 60))
        let y = L.day + 30 + CGFloat(1 - k) * 8
        let rect = CGRect(x: L.cx - co.width / 2 - 16, y: y - co.height / 2 - 7, width: co.width + 32, height: co.height + 14)
        c.fill(Path(roundedRect: rect, cornerRadius: rect.height / 2), with: .color(rcMau(0x2A1508, 0.55)))
        c.draw(txt, at: CGPoint(x: L.cx, y: y), anchor: .center)
    }
}

// MARK: - Âm thanh (tổng hợp bằng code như bản web thử — không đóng gói file âm thanh)

/// Phiên .ambient: theo nút im lặng của máy, không ngắt nhạc khách đang nghe. Tắt/bật lưu ở "rotChuan.tatAm".
final class RCAm {
    static let shared = RCAm()
    enum Tieng: CaseIterable { case chuan, tot, vua, kem, tran, xong }
    private static let kTat = "rotChuan.tatAm"
    private static let sr: Double = 44100

    var tat: Bool {
        get { UserDefaults.standard.bool(forKey: RCAm.kTat) }
        set {
            UserDefaults.standard.set(newValue, forKey: RCAm.kTat)
            if newValue { rotNode?.volume = 0 }
        }
    }

    private var engine: AVAudioEngine?
    private var hieuUng: [AVAudioPlayerNode] = []
    private var luot = 0
    private var rotNode: AVAudioPlayerNode?
    private var buf: [Tieng: AVAudioPCMBuffer] = [:]
    private var bufRot: AVAudioPCMBuffer?

    /// Mở màn chơi: dựng engine + tạo sẵn các tiếng (vài ms).
    func batDau() {
        guard engine == nil else { return }
        let ss = AVAudioSession.sharedInstance()
        try? ss.setCategory(.ambient, options: [.mixWithOthers])
        try? ss.setActive(true)
        guard let f = AVAudioFormat(standardFormatWithSampleRate: RCAm.sr, channels: 1) else { return }
        let e = AVAudioEngine()
        var ds: [AVAudioPlayerNode] = []
        for _ in 0..<3 {
            let n = AVAudioPlayerNode()
            e.attach(n)
            e.connect(n, to: e.mainMixerNode, format: f)
            ds.append(n)
        }
        let r = AVAudioPlayerNode()
        e.attach(r)
        e.connect(r, to: e.mainMixerNode, format: f)
        for t in Tieng.allCases { buf[t] = RCAm.taoBuf(RCAm.ve(t), f) }
        bufRot = RCAm.taoBuf(RCAm.veRot(), f)
        engine = e
        hieuUng = ds
        rotNode = r
        chay()
    }

    func ketThuc() {
        engine?.stop()
        engine = nil
        hieuUng = []
        rotNode = nil
    }

    /// Engine dừng (cuộc gọi, đổi tai nghe…) thì bật lại.
    private func chay() {
        guard let e = engine else { return }
        if !e.isRunning {
            do { try e.start() } catch { return }
        }
        for n in hieuUng where !n.isPlaying { n.play() }
        if let r = rotNode, !r.isPlaying, let b = bufRot {
            r.volume = 0
            r.scheduleBuffer(b, at: nil, options: .loops, completionHandler: nil)
            r.play()
        }
    }

    func phat(_ t: Tieng) {
        guard !tat, engine != nil, let b = buf[t], !hieuUng.isEmpty else { return }
        chay()
        let n = hieuUng[luot % hieuUng.count]
        luot += 1
        n.scheduleBuffer(b, at: nil, options: .interrupts, completionHandler: nil)
    }

    /// Tiếng rót: to theo lưu lượng (0 = im).
    func rot(_ muc: Double) {
        guard let r = rotNode else { return }
        let v: Float = tat ? 0 : Float(min(1, max(0, muc)))
        if v > 0 && !(engine?.isRunning ?? false) { chay() }
        if abs(r.volume - v) > 0.001 { r.volume = v }
    }

    private static func taoBuf(_ a: [Float], _ f: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(a.count)), let ch = b.floatChannelData else { return nil }
        b.frameLength = AVAudioFrameCount(a.count)
        for i in 0..<a.count { ch[0][i] = max(-1, min(1, a[i])) }
        return b
    }

    /// Một nốt: lên trong 12ms rồi tắt dần theo hàm mũ (giống tieng() bản web).
    private static func ton(_ a: inout [Float], f: Double, t0: Double, dur: Double, tamGiac: Bool, vol: Double) {
        let i0 = Int(t0 * sr)
        let n = Int((dur + 0.03) * sr)
        let len = 0.012
        for k in 0..<n {
            let i = i0 + k
            if i >= a.count { break }
            let t = Double(k) / sr
            let g: Double = t < len ? vol * t / len : vol * pow(0.0001 / vol, min(1, (t - len) / (dur - len)))
            let ph = f * t
            let x: Double = tamGiac ? 4 * abs(ph - (ph + 0.5).rounded(.down)) - 1 : sin(2 * Double.pi * ph)
            a[i] += Float(x * g)
        }
    }

    private struct Loc {
        var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0
        var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0

        /// thong = true: lọc dải (bandpass); false: lọc thấp (lowpass).
        init(f: Double, q: Double, thong: Bool) {
            let w = 2 * Double.pi * f / RCAm.sr
            let al = sin(w) / (2 * q)
            let c = cos(w)
            let a0 = 1 + al
            if thong {
                b0 = al / a0
                b1 = 0
                b2 = -al / a0
            } else {
                b0 = (1 - c) / 2 / a0
                b1 = (1 - c) / a0
                b2 = (1 - c) / 2 / a0
            }
            a1 = -2 * c / a0
            a2 = (1 - al) / a0
        }

        mutating func qua(_ x: Double) -> Double {
            let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2 = x1
            x1 = x
            y2 = y1
            y1 = y
            return y
        }
    }

    private static func ve(_ t: Tieng) -> [Float] {
        var dai: Double = 0.32
        if t == .chuan || t == .xong { dai = 0.66 }
        if t == .tran { dai = 0.5 }
        var a = [Float](repeating: 0, count: Int(dai * sr))
        switch t {
        case .chuan:
            ton(&a, f: 1318.5, t0: 0, dur: 0.32, tamGiac: false, vol: 0.16)
            ton(&a, f: 1975.5, t0: 0.08, dur: 0.5, tamGiac: false, vol: 0.16)
        case .tot:
            ton(&a, f: 987.8, t0: 0, dur: 0.25, tamGiac: false, vol: 0.14)
        case .vua:
            ton(&a, f: 659.3, t0: 0, dur: 0.22, tamGiac: true, vol: 0.13)
        case .kem:
            ton(&a, f: 370, t0: 0, dur: 0.25, tamGiac: true, vol: 0.12)
        case .tran:
            var l = Loc(f: 900, q: 0.707, thong: false)
            for i in 0..<a.count {
                let x = l.qua(Double.random(in: -1...1))
                let tt = Double(i) / sr
                a[i] += Float(x * 0.32 * pow(0.001 / 0.32, min(1, tt / 0.45)))
            }
            ton(&a, f: 170, t0: 0, dur: 0.35, tamGiac: false, vol: 0.18)
        case .xong:
            let not: [Double] = [523.3, 659.3, 784, 1046.5]
            for (j, f) in not.enumerated() {
                ton(&a, f: f, t0: Double(j) * 0.09, dur: 0.32, tamGiac: true, vol: 0.12)
            }
        }
        return a
    }

    /// Tiếng nước chảy: nhiễu lọc dải 450Hz, nhịp 9Hz — vòng lặp đúng 1 giây (9 nhịp) nên nối không vấp.
    private static func veRot() -> [Float] {
        let n = Int(sr)
        var a = [Float](repeating: 0, count: n)
        var l = Loc(f: 450, q: 1.6, thong: true)
        for _ in 0..<Int(sr * 0.2) { _ = l.qua(Double.random(in: -1...1)) }
        for i in 0..<n {
            let t = Double(i) / sr
            let g = 0.2 + 0.06 * sin(2 * Double.pi * 9 * t)
            a[i] = Float(l.qua(Double.random(in: -1...1)) * g * 2.2)
        }
        return a
    }
}

// MARK: - Một lượt chơi (lượt đã trừ trên máy chủ lúc bắt đầu)

final class RCPhien: ObservableObject, Identifiable {
    enum Gui {
        case cho
        case dangGui
        case xong(RCKetThucDto)
        case loi(String)
    }

    let id = UUID()
    let cups: [RCLy]
    let tocDo: Double
    let vung: Double
    @Published var gui: Gui = .cho
    @Published private(set) var luotId: String
    /// Lượt còn lại SAU lượt đang chơi.
    @Published private(set) var luotConLai: Int
    @Published private(set) var dangBatDau = false
    @Published var loiBatDau: String?
    private var diem: [Int] = []

    init(cups: [RCLy], tocDo: Double, vung: Double, luotId: String, luotConLai: Int) {
        self.cups = cups
        self.tocDo = tocDo
        self.vung = vung
        self.luotId = luotId
        self.luotConLai = luotConLai
    }

    var ketQua: RCKetThucDto? {
        if case .xong(let d) = gui { return d }
        return nil
    }

    var loi: String? {
        if case .loi(let m) = gui { return m }
        return nil
    }

    var dangGui: Bool {
        switch gui {
        case .cho, .dangGui: return true
        default: return false
        }
    }

    @MainActor
    func guiDiem(_ d: [Int]) async {
        diem = d
        gui = .dangGui
        RCKho.luuCho(luotId: luotId, diem: d)
        let env = await APIClient.shared.ketThucRotChuan(luotId: luotId, diem: d)
        if env.isSuccess, let kq = env.data {
            RCKho.xoaCho()
            RCKho.shared.capNhat(kq.trangThai)
            luotConLai = max(0, kq.trangThai.luotToiDa - kq.trangThai.luotDaChoi)
            gui = .xong(kq)
        } else {
            let m = env.message ?? chu("Chưa lưu được điểm.")
            if !RCKho.laLoiMang(m) { RCKho.xoaCho() }
            gui = .loi(m)
        }
    }

    @MainActor
    func guiLai() async { await guiDiem(diem) }

    /// Bắt đầu lượt mới (trừ lượt trên máy chủ). false = không bắt đầu được (hết lượt, mất mạng…), lý do ở loiBatDau.
    @MainActor
    func choiTiep() async -> Bool {
        if dangBatDau { return false }
        dangBatDau = true
        defer { dangBatDau = false }
        let env = await APIClient.shared.batDauRotChuan()
        guard env.isSuccess, let d = env.data else {
            loiBatDau = env.message ?? chu("Chưa bắt đầu được, bạn thử lại nhé.")
            return false
        }
        luotId = d.luotId
        luotConLai = d.luotConLai
        loiBatDau = nil
        gui = .cho
        return true
    }
}

// MARK: - Màn chơi (toàn màn hình)

struct RCGameView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject var phien: RCPhien
    @State private var game: RCGame
    @State private var hoiThoat = false
    @State private var tatAm = RCAm.shared.tat
    @GestureState private var dangGiu = false

    init(phien: RCPhien) {
        self.phien = phien
        _game = State(initialValue: RCGameView.taoGame(phien))
    }

    static func taoGame(_ p: RCPhien) -> RCGame {
        let g = RCGame(cups: p.cups, anh: RCKho.shared.anh, tocDo: p.tocDo, vung: p.vung)
        g.khiXong = { [weak p] d in
            guard let p = p else { return }
            Task { @MainActor in await p.guiDiem(d) }
        }
        return g
    }

    var body: some View {
        TimelineView(.animation) { tl in
            let _ = game.buoc(tl.date)
            ZStack {
                Canvas { ctx, size in
                    game.size = size
                    RCVe.khung(ctx, size: size, g: game)
                }
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .gesture(giuDeRot)
                hud
                if game.pha == .het, let kq = game.ketQua {
                    ketQuaView(kq)
                }
            }
        }
        .statusBarHidden(true)
        .onAppear { RCAm.shared.batDau() }
        .onDisappear { RCAm.shared.ketThuc() }
        .onChange(of: dangGiu) { v in
            if !v { game.tha() }
        }
        .onChange(of: scenePhase) { p in
            if p != .active {
                game.tha()
                RCAm.shared.rot(0)
            }
        }
        .onReceive(RCKho.shared.$anh) { moi in
            game.anh = moi
        }
        .popupHost { host in
            host.confirmationDialog(chu("Thoát ván này?"), isPresented: $hoiThoat, titleVisibility: .visible) {
                Button(chu("Thoát"), role: .destructive) { dismiss() }
                Button(chu("Chơi tiếp"), role: .cancel) {}
            } message: {
                Text(chu("Lượt này vẫn được tính và không có điểm."))
            }
        }
    }

    private var giuDeRot: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($dangGiu) { _, s, _ in
                if !s {
                    s = true
                    game.nhan()
                }
            }
            .onEnded { _ in game.tha() }
    }

    private var hud: some View {
        let g = game
        return VStack(spacing: 10) {
            HStack(alignment: .center) {
                Button {
                    g.tha()
                    if g.pha == .het { dismiss() } else { hoiThoat = true }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.black.opacity(0.25)))
                }
                .accessibilityLabel(chu("Đóng"))
                Button {
                    tatAm.toggle()
                    RCAm.shared.tat = tatAm
                } label: {
                    Image(systemName: tatAm ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.black.opacity(0.25)))
                }
                .accessibilityLabel(tatAm ? chu("Bật âm thanh") : chu("Tắt âm thanh"))
                Spacer()
                HStack(spacing: 6) {
                    ForEach(0..<g.cups.count, id: \.self) { k in chamDiem(k) }
                }
                .allowsHitTesting(false)
                Spacer()
                Text("\(Int(g.diemHien.rounded()))")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .frame(minWidth: 38, alignment: .trailing)
                    .allowsHitTesting(false)
            }
            Spacer()
            if g.pha == .cho && g.i == 0 && g.li == 0 {
                Text(chu("Giữ để rót"))
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundColor(rcMau(0x4A2A00))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(rcMau(0xFFC94A)))
                    .shadow(color: Color.black.opacity(0.25), radius: 6, y: 3)
                    .opacity(0.8 + 0.2 * sin(g.time * 4))
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 24)
    }

    private func chamDiem(_ k: Int) -> some View {
        let g = game
        let d: Int? = k < g.diem.count ? g.diem[k] : nil
        let dangChoi = k == g.i && g.pha != .het
        let nen: Color = d.map { rcMauDiem($0) } ?? Color.white.opacity(0.18)
        let vien: Double = (dangChoi || d != nil) ? 1 : 0.5
        return ZStack {
            Circle().fill(nen)
            Circle().stroke(Color.white.opacity(vien), lineWidth: dangChoi ? 2.5 : 1.5)
            if let d = d {
                Text("\(d)")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
            }
        }
        .frame(width: 26, height: 26)
        .scaleEffect(dangChoi ? 1.12 : 1)
    }

    private func nhan(_ d: RCKetThucDto?) -> String? {
        guard let d = d else { return nil }
        return d.kyLucMoi ? chu("Kỷ lục mới!") : nil
    }

    private func ketQuaView(_ kq: RCGame.KetQua) -> some View {
        let g = game
        let k = rcEase(g.tHet / 0.9)
        let dem = Int((Double(kq.tong) * k).rounded())
        let toiDa = 100 * g.cups.count
        return ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 12) {
                if let n = nhan(phien.ketQua) {
                    Text(n)
                        .font(.caption.weight(.heavy))
                        .foregroundColor(rcMau(0x4A2A00))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(rcMau(0xFFC94A)))
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(dem)")
                        .font(.system(size: 56, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.black)
                    Text("/ \(toiDa)")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundColor(Theme.textMuted)
                }
                HStack(alignment: .top, spacing: 6) {
                    ForEach(0..<g.cups.count, id: \.self) { j in oLy(j) }
                }
                trangThaiGui
                nutCuoi
            }
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white))
            .padding(.horizontal, 22)
            Canvas { ctx, _ in
                let phao: [RCGame.Hat] = g.hat.filter { $0.loai == 2 }
                RCVe.veHat(ctx, phao, time: g.time)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
        .opacity(min(1, g.tHet / 0.25))
    }

    @ViewBuilder
    private var trangThaiGui: some View {
        if let d = phien.ketQua {
            if !d.trangThai.khongXepHang, let h = d.trangThai.hangTuan {
                Text(chu("Hạng \(h) tuần này"))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(Theme.xuTangChu)
            }
        } else if let m = phien.loi {
            VStack(spacing: 6) {
                Text(m)
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(Theme.danger)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if RCKho.laLoiMang(m) {
                    Button {
                        Task { await phien.guiLai() }
                    } label: {
                        Text(chu("Gửi lại điểm"))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(Theme.primary)
                    }
                }
            }
        } else {
            ProgressView()
        }
    }

    private var nutCuoi: some View {
        let conLuot = phien.luotConLai > 0
        return VStack(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    dismiss()
                } label: {
                    Text(chu("Xong"))
                        .font(.headline)
                        .foregroundColor(conLuot ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(conLuot ? Color(white: 0.92) : Theme.primary))
                }
                if conLuot {
                    Button {
                        Task {
                            if await phien.choiTiep() { game = RCGameView.taoGame(phien) }
                        }
                    } label: {
                        Text(chu("Chơi lại"))
                            .font(.headline)
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.primary))
                    }
                    .disabled(phien.dangGui || phien.dangBatDau)
                    .opacity(phien.dangGui || phien.dangBatDau ? 0.6 : 1)
                }
            }
            if conLuot, let c = phien.ketQua?.trangThai.choiLai ?? RCKho.shared.tt?.choiLai {
                Text(c)
                    .font(.caption)
                    .foregroundColor(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let l = phien.loiBatDau {
                Text(l)
                    .font(.caption)
                    .foregroundColor(Theme.danger)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func oLy(_ j: Int) -> some View {
        let ly = game.cups[j]
        let d = j < game.diem.count ? game.diem[j] : 0
        return VStack(spacing: 3) {
            if let a = game.anhLy(ly) {
                Image(uiImage: a).resizable().scaledToFit().frame(height: 58)
            } else {
                RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.9)).frame(width: 36, height: 58)
            }
            Text("\(d)")
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundColor(rcMauDiem(d))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Sảnh: ngăn "Trò chơi" trong tab Ưu đãi

struct RotChuanView: View {
    @ObservedObject private var kho = RCKho.shared
    @State private var phien: RCPhien?
    @State private var dangBatDau = false
    @State private var loiBatDau: String?
    @State private var xemTheLe = false

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                if let t = kho.tt {
                    if let g = t.giaiCuaBan, !g.daDung { theGiai(g) }
                    bangTuan(t)
                }
            }
            .padding(.bottom, 24)
        }
        .refreshable { await kho.taiMoi() }
        .background(Theme.bg)
        .task { await kho.taiMoi() }
        .fullScreenCover(item: $phien, onDismiss: { Task { await kho.taiMoi() } }) { p in
            RCGameView(phien: p)
        }
        // popupHost: tab bar bọc .tint(.white) nên nút "Đóng" gắn thẳng ra chữ trắng vô hình (ảnh chủ quán 27/12).
        .popupHost { host in
            host.alert(chu("Thể lệ"), isPresented: $xemTheLe) {
                Button(chu("Đóng"), role: .cancel) {}
            } message: {
                Text(kho.tt.map { theLe($0) } ?? "")
            }
        }
    }

    @MainActor
    private func batDau() async {
        guard !dangBatDau, let t = kho.tt, kho.sanSang else { return }
        dangBatDau = true
        defer { dangBatDau = false }
        let env = await APIClient.shared.batDauRotChuan()
        guard env.isSuccess, let d = env.data else {
            loiBatDau = env.message ?? chu("Chưa bắt đầu được, bạn thử lại nhé.")
            await kho.taiMoi()
            return
        }
        loiBatDau = nil
        phien = RCPhien(cups: kho.cups, tocDo: t.tocDo, vung: t.vung, luotId: d.luotId, luotConLai: d.luotConLai)
    }

    private var hero: some View {
        let hienRa: [RCLy] = Array(kho.cups.prefix(5))
        let giua = hienRa.count / 2
        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RadialGradient(colors: [rcMau(0x7CC9C0), rcMau(0x3F9690), rcMau(0x0E585A)],
                                     center: UnitPoint(x: 0.5, y: 0.32), startRadius: 4, endRadius: 330))
            VStack(spacing: 12) {
                if !hienRa.isEmpty {
                    HStack(alignment: .bottom, spacing: -16) {
                        ForEach(0..<hienRa.count, id: \.self) { k in
                            let lech = abs(k - giua)
                            anhLy(hienRa[k])
                                .frame(height: lech == 0 ? 124 : (lech == 1 ? 106 : 90))
                                .zIndex(Double(10 - lech))
                                .shadow(color: Color.black.opacity(0.25), radius: 6, y: 4)
                        }
                    }
                    .padding(.top, 4)
                }
                // Tên do máy chủ gửi (ds.json "ten") — đổi tên không cần ra bản app (chủ quán 27/12: "Barista Đenn").
                Text(kho.tt?.ten ?? chu("Barista Đenn"))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .foregroundColor(.white)
                nutChoi
                if let l = loiBatDau {
                    Text(l)
                        .font(.footnote.weight(.semibold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
        }
        .padding(.horizontal)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private var nutChoi: some View {
        if let t = kho.tt {
            if !t.bat {
                Text(t.thongBao ?? chu("Trò chơi đang tạm nghỉ, bạn quay lại sau nhé."))
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
            } else if !kho.sanSang {
                if kho.dangTai {
                    dangChuanBi
                } else {
                    nutThuLai(chu("Chưa tải được ảnh ly · Thử lại"))
                }
            } else if kho.luotConLai == 0 {
                Text(chu("Mai chơi tiếp"))
                    .font(.system(size: 17, weight: .heavy, design: .rounded))
                    .foregroundColor(Color.white.opacity(0.9))
                    .frame(maxWidth: 220)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.white.opacity(0.18)))
            } else {
                VStack(spacing: 6) {
                    Button {
                        Task { await batDau() }
                    } label: {
                        ZStack {
                            Text(chu("Chơi"))
                                .opacity(dangBatDau ? 0 : 1)
                            if dangBatDau { ProgressView().tint(rcMau(0x4A2A00)) }
                        }
                        .font(.system(size: 19, weight: .heavy, design: .rounded))
                        .foregroundColor(rcMau(0x4A2A00))
                        .frame(maxWidth: 220)
                        .padding(.vertical, 13)
                        .background(Capsule().fill(LinearGradient(colors: [rcMau(0xFFD36B), rcMau(0xFFB02E)],
                                                                  startPoint: .top, endPoint: .bottom)))
                        .shadow(color: Color.black.opacity(0.2), radius: 6, y: 3)
                    }
                    .disabled(dangBatDau)
                    Text(chu("Còn \(kho.luotConLai) lượt"))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(Color.white.opacity(0.85))
                }
            }
        } else if let l = kho.loi {
            VStack(spacing: 8) {
                Text(l)
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                nutThuLai(chu("Thử lại"))
            }
        } else {
            dangChuanBi
        }
    }

    private var dangChuanBi: some View {
        HStack(spacing: 8) {
            ProgressView().tint(.white)
            Text(chu("Đang chuẩn bị ly…"))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
        }
        .padding(.vertical, 13)
    }

    private func nutThuLai(_ chuNut: String) -> some View {
        Button {
            Task { await kho.taiMoi() }
        } label: {
            Text(chuNut)
                .font(.subheadline.weight(.bold))
                .foregroundColor(rcMau(0x4A2A00))
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .background(Capsule().fill(Color.white.opacity(0.9)))
        }
    }

    @ViewBuilder
    private func anhLy(_ ly: RCLy) -> some View {
        if let a = kho.anhLy(ly) {
            Image(uiImage: a).resizable().scaledToFit()
        } else {
            Color.clear.frame(width: 40)
        }
    }

    private func theGiai(_ g: RCGiaiCuaBanDto) -> some View {
        cardBox {
            HStack(spacing: 12) {
                Text(rcHuy(g.viTri))
                    .font(.system(size: 30))
                Text(g.chu ?? "")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }

    private func chuConLai(_ giay: Double) -> String {
        let s = max(0, Int(giay))
        let ngay = s / 86400
        let gio = (s % 86400) / 3600
        let phut = (s % 3600) / 60
        if ngay > 0 { return chu("Còn \(ngay) ngày \(gio) giờ") }
        if gio > 0 { return chu("Còn \(gio) giờ \(phut) phút") }
        return chu("Còn \(phut) phút")
    }

    private func bangTuan(_ t: RCTrangThaiDto) -> some View {
        let taiLuc = kho.taiLuc
        let cuaBanNgoaiTop: Bool = (t.hangTuan ?? 0) > t.bang.count
        return cardBox {
            HStack {
                Text(chu("Bảng tuần"))
                    .font(.headline)
                    .lineLimit(1)
                    .layoutPriority(1)
                Button {
                    xemTheLe = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.textFaint)
                }
                .accessibilityLabel(chu("Thể lệ"))
                Spacer()
                TimelineView(.periodic(from: Date(), by: 30)) { ctx in
                    Text(chuConLai(t.conGiay - ctx.date.timeIntervalSince(taiLuc)))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundColor(Theme.textMuted)
                        .monospacedDigit()
                }
            }
            // 01/01/2027 (chủ quán "khu vực này ko ổn" → chọn kiểu B "bục 3 cột"): bỏ hàng vé riêng — mỗi mức giảm chỉ hiện MỘT lần,
            // dưới chân cột của hạng nhận nó; cột chưa ai giữ vẫn hiện vé + "?" nên tuần mới chưa ai chơi vẫn hiểu. Khớp Android.
            bucGiai(t)
            if t.bang.isEmpty {
                Text(chu("Chưa ai chơi tuần này"))
                    .font(.subheadline)
                    .foregroundColor(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(t.bang.dropFirst(min(t.giaiChu.count, 3)))) { d in dong(d) }
                    if cuaBanNgoaiTop, let h = t.hangTuan {
                        Text("···")
                            .font(.caption)
                            .foregroundColor(Theme.textFaint)
                            .padding(.vertical, 2)
                        dong(RCDongBangKhung(viTri: h, ten: chu("Bạn"), diem: t.diemTuan, laBan: true, giaiChu: nil,
                                             avatarUrl: Prefs.avatarUrl))
                    }
                }
            }
        }
    }

    private func dong(_ d: RCDongBangDto) -> some View {
        dong(RCDongBangKhung(viTri: d.viTri, ten: d.ten, diem: d.diem, laBan: d.laBan, giaiChu: d.giaiChu, avatarUrl: d.avatarUrl))
    }

    /// Màu huy chương hạng 1–3 (nhạt, đậm) — cùng bộ màu bục Bảng xếp hạng tháng.
    private static let huyChuong: [(nhat: Color, dam: Color)] = [
        (Color(red: 1.00, green: 0.86, blue: 0.40), Color(red: 0.90, green: 0.62, blue: 0.10)),
        (Color(red: 0.90, green: 0.92, blue: 0.95), Color(red: 0.62, green: 0.66, blue: 0.73)),
        (Color(red: 0.96, green: 0.72, blue: 0.55), Color(red: 0.76, green: 0.45, blue: 0.27)),
    ]

    /// Làm lại 01/01/2027 (chủ quán: "nhìn hơi chán"): top 3 là thẻ nền vàng/bạc/đồng, số hạng trong huy hiệu tròn, ảnh to có
    /// viền màu huy chương, giải nằm dưới tên; từ hạng 4 là dòng gọn (số xám + ảnh nhỏ). Ảnh đặt trong khung rộng bằng nhau nên
    /// tên mọi dòng thẳng hàng. Dòng của mình: viền màu chủ đạo.
    private func dong(_ d: RCDongBangKhung) -> some View {
        let hc = (1...3).contains(d.viTri) ? Self.huyChuong[d.viTri - 1] : nil
        let hinh = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(spacing: 10) {
            Group {
                if let hc {
                    Text("\(d.viTri)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(LinearGradient(colors: [hc.nhat, hc.dam], startPoint: .top, endPoint: .bottom)))
                        .overlay(Circle().stroke(.white, lineWidth: 1.5))
                        .shadow(color: hc.dam.opacity(0.35), radius: 2, y: 1)
                } else {
                    Text("\(d.viTri)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Theme.textFaint)
                }
            }
            .frame(width: 26)
            avatar(d, duongKinh: hc == nil ? 34 : 42, vien: hc?.dam)
                .frame(width: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(d.ten)
                    .font(.system(size: hc == nil ? 15 : 16, weight: d.laBan ? .heavy : .semibold))
                    .foregroundColor(.black)
                    .lineLimit(1)
                if let g = d.giaiChu, !g.isEmpty {
                    Text(g)
                        .font(.system(size: 12, weight: .heavy))
                        .foregroundColor(Theme.xuTangChu)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(hc == nil ? Theme.xuTangNen : Color.white.opacity(0.85)))
                }
            }
            Spacer(minLength: 8)
            Text("\(d.diem)")
                .font(.system(size: hc == nil ? 16 : 19, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundColor(Theme.primary)
        }
        .padding(.vertical, hc == nil ? 6 : 9)
        .padding(.horizontal, 10)
        .background {
            if let hc {
                hinh.fill(LinearGradient(colors: [hc.nhat.opacity(0.45), hc.nhat.opacity(0.14)],
                                         startPoint: .leading, endPoint: .trailing))
            } else if d.laBan {
                hinh.fill(Theme.xuTangNen.opacity(0.7))
            }
        }
        .overlay {
            if d.laBan { hinh.stroke(Theme.primary.opacity(0.45), lineWidth: 1.5) }
        }
    }

    /// Avatar tròn cạnh tên (01/01/2027, chủ quán "thêm avatar khách vào màn này") — máy chủ chọn ảnh (cùng luật Bảng xếp hạng
    /// tháng); đang tải/không có ảnh thì ô màu pastel + chữ cái (dòng của mình: hình người). vien = màu huy chương top 3.
    private func avatar(_ d: RCDongBangKhung, duongKinh: CGFloat, vien: Color?) -> some View {
        // Ảnh khách tự tải là 3:4 → cạnh dài lớn hơn đường kính, giữ đủ nét sau khi cắt tròn.
        CachedAsyncImage(url: d.avatarUrl.flatMap(URL.init(string:)), kichThuoc: duongKinh * 1.4) {
            $0.resizable().aspectRatio(contentMode: .fill)
                .frame(width: duongKinh, height: duongKinh).clipShape(Circle())
        } placeholder: {
            Circle().fill(BangXepHangView.mauPastel(d.ten))
                .overlay(Group {
                    if d.laBan {
                        Image(systemName: "person.fill").font(.system(size: duongKinh * 0.42, weight: .bold))
                    } else {
                        Text(BangXepHangView.kyTuDaiDien(d.ten)).font(.system(size: duongKinh * 0.42, weight: .heavy, design: .rounded))
                    }
                }.foregroundColor(Theme.primary.opacity(0.85)))
        }
        .id(d.avatarUrl) // bảng xếp lại thì người khác vào chỗ này: bỏ ảnh người cũ ngay, không chờ tải xong ảnh mới
        .frame(width: duongKinh, height: duongKinh)
        .overlay(Circle().stroke(vien ?? .white, lineWidth: vien == nil ? 1.5 : 2.5))
        .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
    }

    /// Thể lệ (nút ⓘ cạnh "Bảng tuần") — máy chủ gửi từng câu (có câu Apple không tài trợ — App Store 5.3.2).
    private func theLe(_ t: RCTrangThaiDto) -> String {
        t.theLe.map { "• " + $0 }.joined(separator: "\n")
    }

    /// Bục 3 cột (2 · 1 · 3), cột giữa cao hơn: ảnh + tên + điểm trên, vé giảm (khung cuống vé như Giỏ hàng, chủ quán 27/12) dưới chân.
    /// Máy chủ gửi ít hơn 3 giải thì chừa chỗ trống cho cột không có giải.
    private func bucGiai(_ t: RCTrangThaiDto) -> some View {
        let ve: [String?] = Self.veTrenBuc(t.bang, giai: t.giaiChu)
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach([1, 0, 2], id: \.self) { (i: Int) in
                if i < t.giaiChu.count {
                    cotBuc(i: i, d: i < t.bang.count ? khung(t.bang[i]) : nil, giai: ve[i])
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
        }
    }

    /// Vé dưới từng cột: cột có người → đúng giải máy chủ tính cho người đó (hai tài khoản chung một máy chỉ một giải, giải dồn cho
    /// người kế → hạng 2 có thể không có vé, hạng 3 nhận vé của hạng 2); cột trống → giải kế tiếp chưa ai giữ. nil = không có vé.
    nonisolated static func veTrenBuc(_ bang: [RCDongBangDto], giai: [String]) -> [String?] {
        let daTrao: Int = bang.filter { !($0.giaiChu ?? "").isEmpty }.count
        return giai.indices.map { (i: Int) -> String? in
            if i < bang.count { return (bang[i].giaiChu ?? "").isEmpty ? nil : bang[i].giaiChu }
            let k: Int = daTrao + i - bang.count
            return k < giai.count ? giai[k] : nil
        }
    }

    private func khung(_ d: RCDongBangDto) -> RCDongBangKhung {
        RCDongBangKhung(viTri: d.viTri, ten: d.ten, diem: d.diem, laBan: d.laBan, giaiChu: d.giaiChu, avatarUrl: d.avatarUrl)
    }

    private func cotBuc(i: Int, d: RCDongBangKhung?, giai: String?) -> some View {
        let hc: (nhat: Color, dam: Color) = Self.huyChuong[i]
        let giua: Bool = i == 0
        // Máy hẹp (iPhone SE 320pt): cột ≈ (bề ngang màn − lề thẻ/khoảng cách 80) / 3 − lề trong 16 → ảnh không to hơn cột, không tràn
        // sang cột bên (frame cố định của ảnh không tự co). 01/01/2027.
        let cot: CGFloat = (UIScreen.main.bounds.width - 80) / 3 - 16
        let co: CGFloat = min(giua ? 60 : 50, max(36, cot))
        let hinh = RoundedRectangle(cornerRadius: 16, style: .continuous)
        let laBan: Bool = d?.laBan ?? false
        return VStack(spacing: 4) {
            ZStack(alignment: .bottom) {
                Group {
                    if let d {
                        avatar(d, duongKinh: co, vien: hc.dam)
                    } else {
                        anhTrong(co, mau: hc.dam)
                    }
                }
                .padding(.bottom, 10)
                huyHieu(i + 1, hc)
            }
            Text(d?.ten ?? "···")
                .font(.system(size: 14, weight: laBan ? .heavy : .semibold))
                .foregroundColor(d == nil ? Theme.textFaint : .black)
                .lineLimit(1)
                .truncationMode(.tail)
            Group {
                if let d { Text("\(d.diem)") } else { Text(" ") }
            }
            .font(.system(size: giua ? 19 : 16, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundColor(Theme.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            if let giai {
                Text(giai)
                    .font(.system(size: giua ? 18 : 16, weight: .heavy))
                    .foregroundColor(VeVoucherMau.chu)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .khungVeVoucher()
            } else {
                Color.clear.frame(height: 40) // giữ chiều cao cột, không hứa giải người này không nhận
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, giua ? 16 : 10)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .background(hinh.fill(LinearGradient(colors: [hc.nhat.opacity(0.55), hc.nhat.opacity(0.12)],
                                             startPoint: .top, endPoint: .bottom)))
        // Cột của "Bạn" không viền khung (chủ quán 01/01/2027 "hạng 1 bỏ khung đi"): chữ "Bạn" đậm là đủ. Khớp Android.
    }

    /// Cột chưa ai giữ: vòng tròn nét đứt màu huy chương + "?".
    private func anhTrong(_ co: CGFloat, mau: Color) -> some View {
        Circle().fill(Color.white.opacity(0.7))
            .overlay(Circle().inset(by: 1).stroke(mau, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
            .overlay(Text("?").font(.system(size: co * 0.4, weight: .heavy, design: .rounded)).foregroundColor(mau))
            .frame(width: co, height: co)
    }

    private func huyHieu(_ so: Int, _ hc: (nhat: Color, dam: Color)) -> some View {
        Text("\(so)")
            .font(.system(size: 13, weight: .heavy, design: .rounded))
            .foregroundColor(.white)
            .frame(width: 24, height: 24)
            .background(Circle().fill(LinearGradient(colors: [hc.nhat, hc.dam], startPoint: .top, endPoint: .bottom)))
            .overlay(Circle().stroke(.white, lineWidth: 1.5))
            .shadow(color: hc.dam.opacity(0.35), radius: 2, y: 1)
    }
}

/// Một dòng bảng (dùng chung cho dòng máy chủ gửi và dòng "Bạn" ngoài top).
struct RCDongBangKhung {
    let viTri: Int
    let ten: String
    let diem: Int
    let laBan: Bool
    let giaiChu: String?
    let avatarUrl: String?
}
