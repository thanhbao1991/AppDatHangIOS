import SwiftUI
import UIKit

// MARK: - Rót Chuẩn (trò chơi bản thử, 27/12/2026)
//
// Ngăn thứ 3 "Trò chơi" của tab Ưu đãi. Hiện CHỈ có ở bản dev (DEV_LOGIN, TestFlight 9.9.0) để chủ quán chơi thử.
// Bản store không thấy: xem UuDaiVoucherView.
//
// Rót vào ẢNH LY THẬT của quán (ly tách nền lấy từ menu-images-cat).
// - Phần đã rót hiện màu của ảnh thật; phần chưa rót là ly trong mờ (chính ảnh đó, xám và mờ, bỏ nắp).
// - Vạch rót nằm đúng mực nước trong ảnh, nên rót chuẩn thì ly giống hệt ảnh.
// - Rót xong mỗi ly: hiện nguyên ảnh thật (lấp đầy, đậy nắp, tên món) rồi mới sang ly kế.
//
// Danh sách món là DỮ LIỆU, không viết cứng trong code: https://api.denncoffee.com/tro-choi/rot-chuan/ds.json kèm
// ảnh cùng thư mục. Nguồn gốc ở repo chính, scripts/rot-chuan/ds.json; công cụ đo ly là scripts/rot-chuan/do_ly.py.
// - Thêm món: đo ảnh → thêm vào ds.json → đẩy lên máy chủ. App tự tải, KHÔNG cần ra bản mới.
// - App đóng gói sẵn 5 món (Resources/RotChuan) để mất mạng vẫn chơi được.
// - Mỗi ván rút ngẫu nhiên `soLy` món, xếp dễ → khó theo `bac`.
//
// Điểm chỉ lưu trên máy (UserDefaults). Chưa có backend, chưa có giải thật.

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

struct RCDsDto: Codable {
    let phienBan: Int?
    let soLy: Int?
    let ly: [RCLyDto]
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

// MARK: - Kho món: cấu hình từ máy chủ + ảnh của Thực đơn (không đóng gói ảnh trong app)

final class RCKho: ObservableObject {
    static let shared = RCKho()
    private static let urlCauHinh = "https://api.denncoffee.com/tro-choi/rot-chuan/ds.json"

    /// Món chơi được (còn bán trên app, ảnh chưa đổi, đã có ảnh trong máy).
    @Published private(set) var ds: [RCLy] = []
    @Published private(set) var soLy: Int = 5
    /// Ảnh theo URL: bản đủ nét nếu đã tải, không thì bản nhỏ của Thực đơn.
    @Published private(set) var anh: [String: UIImage] = [:]
    @Published private(set) var daTaiXong = false
    private var cauHinh: RCDsDto?
    private var dangTai = false

    private static var tepCache: URL? {
        guard let goc = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        return goc.appendingPathComponent("rot-chuan-ds.json")
    }

    init() {
        let goi = Bundle.main.url(forResource: "rot-chuan", withExtension: "json")
            ?? Bundle.main.url(forResource: "rot-chuan", withExtension: "json", subdirectory: "RotChuan")
        cauHinh = RCKho.docTep(RCKho.tepCache) ?? RCKho.docTep(goi)
    }

    private static func docTep(_ u: URL?) -> RCDsDto? {
        guard let u = u, let data = try? Data(contentsOf: u) else { return nil }
        return try? JSONDecoder().decode(RCDsDto.self, from: data)
    }

    func anhLy(_ m: RCLy) -> UIImage? { anh[m.urlGoc.absoluteString] ?? anh[m.urlNho.absoluteString] }

    @MainActor
    func taiMoi() async {
        if dangTai { return }
        dangTai = true
        defer { dangTai = false; daTaiXong = true }
        // 1. cấu hình mới nhất (vài KB); lỗi mạng thì dùng bản đã lưu / bản đi kèm app
        if let url = URL(string: RCKho.urlCauHinh + "?t=\(Int(Date().timeIntervalSince1970))") {
            let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
            if let kq = try? await URLSession.shared.data(for: req),
               (kq.1 as? HTTPURLResponse)?.statusCode == 200,
               let moi = try? JSONDecoder().decode(RCDsDto.self, from: kq.0) {
                cauHinh = moi
                if let tep = RCKho.tepCache { try? kq.0.write(to: tep, options: .atomic) }
            }
        }
        guard let ch = cauHinh else { return }
        // 2. thực đơn: món còn bán + ảnh hiện tại (bản lưu đĩa của tab Thực đơn; chưa có thì tải)
        var sp: [SanPham] = await APIClient.shared.getMenuDiskSnapshot()?.sanPhams ?? []
        if sp.isEmpty { sp = await APIClient.shared.getSanPhamList() }
        var theoId: [String: SanPham] = [:]
        for s in sp where !s.ngungBan && s.storeFoodId != nil && !s.khongLenStore {
            theoId[s.id.lowercased()] = s
        }
        var hop: [RCLy] = []
        for x in ch.ly where x.an != true {
            guard let s = theoId[x.sanPhamId.lowercased()], let cat = s.hinhAnhCat else { continue }
            if let m = RCLy(x, hinhAnhCat: cat) { hop.append(m) }
        }
        soLy = max(1, min(ch.soLy ?? 5, hop.count))
        // 3. ảnh: bản nhỏ của Thực đơn trước (thường đã có sẵn trên đĩa) → chơi được ngay
        for m in hop where anhLy(m) == nil {
            if let a = await ImageCache.shared.load(m.urlNho, px: 0) { anh[m.urlNho.absoluteString] = a }
        }
        ds = hop.filter { anhLy($0) != nil }
        // 4. rồi bản đủ nét (mỗi ly ~50KB, tải 1 lần rồi nằm trong bộ nhớ đệm ảnh của app)
        for m in hop where anh[m.urlGoc.absoluteString] == nil {
            if let a = await ImageCache.shared.load(m.urlGoc, px: 0) { anh[m.urlGoc.absoluteString] = a }
        }
        ds = hop.filter { anhLy($0) != nil }
    }
}

// MARK: - Lưu điểm trên máy (bản thử)

enum RCLuu {
    private static let d = UserDefaults.standard
    private static let kBest = "rotChuan.best"
    private static let kNgay = "rotChuan.ngay"
    private static let kLuot = "rotChuan.luot"
    private static let vn = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current

    private static let dinhDang: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = vn
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func khoa(_ date: Date = Date()) -> String { dinhDang.string(from: date) }
    static var best: Int { d.integer(forKey: kBest) }
    private static var ngay: [String: Int] { (d.dictionary(forKey: kNgay) as? [String: Int]) ?? [:] }
    private static var luot: [String: Int] { (d.dictionary(forKey: kLuot) as? [String: Int]) ?? [:] }

    static func cacNgayTuan() -> [String] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = vn
        cal.firstWeekday = 2
        guard let tuan = cal.dateInterval(of: .weekOfYear, for: Date()) else { return [khoa()] }
        var ra: [String] = []
        for k in 0..<7 {
            if let n = cal.date(byAdding: .day, value: k, to: tuan.start) { ra.append(khoa(n)) }
        }
        return ra
    }

    static func diemTuan() -> Int {
        let n = ngay
        var tong = 0
        for k in cacNgayTuan() { tong += n[k] ?? 0 }
        return tong
    }

    static func homNay() -> Int { ngay[khoa()] ?? 0 }
    static func luotHomNay() -> Int { luot[khoa()] ?? 0 }

    static func ghi(_ tong: Int) {
        let k = khoa()
        let giu = Set(cacNgayTuan())
        var n = ngay.filter { giu.contains($0.key) }
        var l = luot.filter { giu.contains($0.key) }
        n[k] = max(n[k] ?? 0, tong)
        l[k] = (l[k] ?? 0) + 1
        d.set(n, forKey: kNgay)
        d.set(l, forKey: kLuot)
        if tong > best { d.set(tong, forKey: kBest) }
    }

    static func xoa() {
        d.removeObject(forKey: kBest)
        d.removeObject(forKey: kNgay)
        d.removeObject(forKey: kLuot)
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
    struct KetQua { let tong: Int; let kyLucMoi: Bool; let best: Int; let tuan: Int }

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

    init(ds: [RCLy], soLy: Int, anh: [String: UIImage]) {
        self.anh = anh
        let n = max(1, min(soLy, ds.count))
        let lay = Array(ds.shuffled().prefix(n))
        cups = lay.sorted { $0.bac < $1.bac }
        let d = UserDefaults.standard
        tocDo = (d.object(forKey: "rotChuan.tocDo") as? Double) ?? 1
        vung = (d.object(forKey: "rotChuan.vung") as? Double) ?? 1.2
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
            let L = hinh()
            lamSao(L.cx, L.yMan(l.vach))
        } else if sc >= 85 {
            chuPop = chu("Rất sát")
            mau = rcMau(0xB9F0A0)
            rungNhe.impactOccurred()
        } else if sc >= 60 {
            chuPop = sai < 0 ? chu("Hơi thiếu") : chu("Hơi quá")
            mau = rcMau(0xFFE08A)
        } else {
            chuPop = sai < 0 ? chu("Thiếu nhiều") : chu("Quá vạch")
            mau = rcMau(0xFFB199)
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
        let cu = RCLuu.best
        RCLuu.ghi(tong)
        let moi = tong > cu && cu > 0
        ketQua = KetQua(tong: tong, kyLucMoi: moi, best: RCLuu.best, tuan: RCLuu.diemTuan())
        if tong >= 80 * cups.count || moi {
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

// MARK: - Màn chơi (toàn màn hình)

struct RCGameView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var game: RCGame
    @GestureState private var dangGiu = false
    private let ds: [RCLy]
    private let soLy: Int

    init(ds: [RCLy], soLy: Int, anh: [String: UIImage]) {
        self.ds = ds
        self.soLy = soLy
        _game = State(initialValue: RCGame(ds: ds, soLy: soLy, anh: anh))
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
        .onChange(of: dangGiu) { v in
            if !v { game.tha() }
        }
        .onChange(of: scenePhase) { p in
            if p != .active { game.tha() }
        }
        .onReceive(RCKho.shared.$anh) { moi in
            game.anh = moi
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

    private func goiY(_ g: RCGame) -> String {
        if g.pha == .anh || g.pha == .ra { return chu("Ly thật của quán") }
        if g.li > 0, let s = g.lop.goiY { return s }
        return g.ly.goiY
    }

    private func chuGiu(_ g: RCGame) -> String {
        if g.i == 0 && g.li == 0 { return chu("Giữ để rót · thả tay để dừng") }
        return chu("Giữ để rót \(g.lop.ten.lowercased())")
    }

    private var hud: some View {
        let g = game
        return VStack(spacing: 10) {
            HStack(alignment: .center) {
                Button {
                    g.tha()
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(Color.black.opacity(0.25)))
                }
                .accessibilityLabel(chu("Đóng"))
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
            if g.pha != .het {
                VStack(spacing: 4) {
                    Text(chu("Ly \(g.i + 1)/\(g.cups.count) · \(g.ly.ten)"))
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                    Text(goiY(g))
                        .font(.system(size: 14, weight: .semibold))
                }
                .multilineTextAlignment(.center)
                .foregroundColor(.white)
                .shadow(color: Color.black.opacity(0.3), radius: 3, y: 1)
                .allowsHitTesting(false)
            }
            Spacer()
            if g.pha == .cho {
                Text(chuGiu(g))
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

    private func danhHieu(_ tong: Int, _ soLy: Int) -> String {
        let tb = Double(tong) / Double(max(1, soLy))
        if tb >= 94 { return chu("Barista Đenn chính hiệu") }
        if tb >= 80 { return chu("Barista lành nghề") }
        if tb >= 60 { return chu("Barista khá tay") }
        return chu("Barista tập sự")
    }

    private func ketQuaView(_ kq: RCGame.KetQua) -> some View {
        let g = game
        let k = rcEase(g.tHet / 0.9)
        let dem = Int((Double(kq.tong) * k).rounded())
        let toiDa = 100 * g.cups.count
        return ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
            VStack(spacing: 12) {
                Text(chu("Kết quả"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Theme.textMuted)
                if kq.kyLucMoi {
                    Text(chu("Kỷ lục mới!"))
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
                Text(danhHieu(kq.tong, g.cups.count))
                    .font(.headline)
                    .foregroundColor(Theme.primary)
                HStack(alignment: .top, spacing: 6) {
                    ForEach(0..<g.cups.count, id: \.self) { j in oLy(j) }
                }
                Text(chu("Kỷ lục: \(kq.best) · Điểm tuần: \(kq.tuan)"))
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.black)
                Text(chu("Bản thử: chơi không giới hạn. Bản thật: 3 lượt mỗi ngày, top 3 tuần nhận voucher."))
                    .font(.caption)
                    .foregroundColor(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        Text(chu("Thoát"))
                            .font(.headline)
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.92)))
                    }
                    Button {
                        game = RCGame(ds: ds, soLy: soLy, anh: RCKho.shared.anh)
                    } label: {
                        Text(chu("Chơi lại"))
                            .font(.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.primary))
                    }
                }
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
            Text(ly.ten)
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(Theme.textMuted)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Sảnh: ngăn "Trò chơi" trong tab Ưu đãi

struct RotChuanView: View {
    @ObservedObject private var kho = RCKho.shared
    @State private var dangChoi = false
    @State private var lamMoi = 0
    @AppStorage("rotChuan.tocDo") private var tocDo: Double = 1
    @AppStorage("rotChuan.vung") private var vung: Double = 1.2

    var body: some View {
        let _ = lamMoi
        ScrollView {
            VStack(spacing: 0) {
                hero
                thongKe
                giaiTuan
                caiDat
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .task { await kho.taiMoi() }
        .fullScreenCover(isPresented: $dangChoi, onDismiss: { lamMoi += 1 }) {
            RCGameView(ds: kho.ds, soLy: kho.soLy, anh: kho.anh)
        }
    }

    private var hero: some View {
        let ds = kho.ds
        let hienRa: [RCLy] = Array(ds.prefix(5))
        let giua = hienRa.count / 2
        return ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(RadialGradient(colors: [rcMau(0x7CC9C0), rcMau(0x3F9690), rcMau(0x0E585A)],
                                     center: UnitPoint(x: 0.5, y: 0.32), startRadius: 4, endRadius: 330))
            VStack(spacing: 12) {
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
                Text(chu("Rót Chuẩn"))
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundColor(.white)
                Text(chu("Giữ để rót, thả tay đúng vạch. Rót chuẩn thì ly giống hệt ly thật của quán."))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if ds.count >= 3 {
                    Button {
                        dangChoi = true
                    } label: {
                        Text(chu("Chơi"))
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .foregroundColor(rcMau(0x4A2A00))
                            .frame(maxWidth: 220)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(LinearGradient(colors: [rcMau(0xFFD36B), rcMau(0xFFB02E)],
                                                                      startPoint: .top, endPoint: .bottom)))
                            .shadow(color: Color.black.opacity(0.2), radius: 6, y: 3)
                    }
                } else if !kho.daTaiXong {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text(chu("Đang chuẩn bị ly…"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.vertical, 13)
                } else {
                    Button {
                        Task { await kho.taiMoi() }
                    } label: {
                        Text(chu("Chưa tải được ảnh ly · Thử lại"))
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(rcMau(0x4A2A00))
                            .padding(.horizontal, 18)
                            .padding(.vertical, 11)
                            .background(Capsule().fill(Color.white.opacity(0.9)))
                    }
                }
                Text(chu("Bản thử: chơi không giới hạn lượt"))
                    .font(.caption)
                    .foregroundColor(Color.white.opacity(0.75))
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
        }
        .padding(.horizontal)
        .padding(.top, 6)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    private func anhLy(_ ly: RCLy) -> some View {
        if let a = kho.anhLy(ly) {
            Image(uiImage: a).resizable().scaledToFit()
        } else {
            Color.clear.frame(width: 40)
        }
    }

    private var thongKe: some View {
        cardBox {
            HStack(spacing: 0) {
                oSo(chu("Kỷ lục"), RCLuu.best)
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                oSo(chu("Hôm nay"), RCLuu.homNay())
                Rectangle().fill(Theme.divider).frame(width: 1, height: 34)
                oSo(chu("Tuần này"), RCLuu.diemTuan())
            }
        }
    }

    private func oSo(_ ten: String, _ so: Int) -> some View {
        VStack(spacing: 2) {
            Text("\(so)")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundColor(Theme.primary)
            Text(ten)
                .font(.caption)
                .foregroundColor(Theme.textMuted)
        }
        .frame(maxWidth: .infinity)
    }

    private var giaiTuan: some View {
        cardBox {
            Text(chu("Giải tuần"))
                .font(.headline)
            HStack(spacing: 8) {
                chipGiai("🥇", "15k")
                chipGiai("🥈", "10k")
                chipGiai("🥉", "5k")
            }
            Text(chu("Mỗi ngày 3 lượt, tính lượt cao nhất. Điểm tuần là tổng điểm các ngày. Top 3 tuần nhận voucher, hạn 7 ngày."))
                .font(.subheadline)
                .foregroundColor(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            Text(chu("Bản thử: điểm chỉ lưu trên máy này, chưa có bảng xếp hạng thật."))
                .font(.caption)
                .foregroundColor(Theme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chipGiai(_ huy: String, _ giaTri: String) -> some View {
        HStack(spacing: 4) {
            Text(huy)
            Text(giaTri)
                .font(.subheadline.weight(.bold))
                .foregroundColor(Theme.xuTangChu)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(Theme.xuTangNen))
        .overlay(Capsule().stroke(Theme.xuTangVien, lineWidth: 1))
    }

    private var caiDat: some View {
        cardBox {
            Text(chu("Chỉnh độ khó (chỉ bản thử)"))
                .font(.headline)
            Text(chu("Tốc độ rót"))
                .font(.subheadline)
                .foregroundColor(Theme.textMuted)
            Picker("", selection: $tocDo) {
                Text(chu("Chậm")).tag(0.8)
                Text(chu("Vừa")).tag(1.0)
                Text(chu("Nhanh")).tag(1.25)
            }
            .pickerStyle(.segmented)
            Text(chu("Vùng tính Chuẩn"))
                .font(.subheadline)
                .foregroundColor(Theme.textMuted)
            Picker("", selection: $vung) {
                Text(chu("Rộng")).tag(2.0)
                Text(chu("Vừa")).tag(1.2)
                Text(chu("Hẹp")).tag(0.7)
            }
            .pickerStyle(.segmented)
            Text(chu("Đang có \(kho.ds.count) món · mỗi ván \(kho.soLy) ly"))
                .font(.caption)
                .foregroundColor(Theme.textFaint)
            Button {
                RCLuu.xoa()
                lamMoi += 1
            } label: {
                Text(chu("Xoá điểm chơi thử"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Theme.danger)
            }
            .padding(.top, 4)
        }
    }
}
