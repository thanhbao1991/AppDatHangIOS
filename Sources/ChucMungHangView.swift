import SwiftUI

/// Màn chúc mừng đầu tháng (2026-10-26): từ ngày 1 khách có quà CHỜ NHẬN theo hạng tháng trước (Bạc 10k /
/// Vàng 30k / Kim Cương 60k) và — chỉ shipper — quà Top 3 tháng trước (30k/20k/10k). Xu không hết hạn.
/// Từ 12/2026 (chủ quán 08/11/2026) hệ thống TỰ cộng lúc 0h30 ngày 1 (TuDong) → màn hiện 1 lần, nút "Tuyệt vời".
/// Quà daNhan=false (trước 0h30 / backend cũ) vẫn bấm "Nhận ngay" như cũ. Mỗi quà 1 màn riêng.
struct QuaChucMung: Identifiable, Equatable {
    enum Loai { case hang, top, topKhach }
    let loai: Loai
    let icon: String
    /// Ảnh minh hoạ vẽ riêng (Assets) thay emoji — nil thì dùng `icon`.
    var anh: String? = nil
    let tieuDe: String
    let mauHang: String
    let soXu: Double
    let ghiChu: String?
    /// Xu đã được hệ thống tự cộng (08/11/2026) — nút chỉ để đóng màn, nhớ trên máy là đã xem theo `khoaDaXem`.
    var daCong = false
    var khoaDaXem: String? = nil
    /// Quà tháng là VOUCHER (từ 01/01/2027) — số hiện "…đ" thay "+… Xu".
    var laVoucher = false
    var id: String {
        if laVoucher { return khoaDaXem ?? "voucher" }
        switch loai {
        case .hang: return "hang"
        case .top: return "top"
        case .topKhach: return "topKhach"
        }
    }
    var nutBam: String { daCong ? chu("Tuyệt vời") : chu("Nhận ngay") }
}

enum ChucMungHang {
    /// Câu chữ màn chúc mừng lấy từ backend (NoiDung) — {hang} {viTri} {thang} thay bằng giá trị thật.
    static func dien(_ mau: String, _ giaTri: [String: String]) -> String {
        giaTri.reduce(mau) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }

    /// Quà hệ thống tự cộng đã xem (lưu trên máy) — mỗi quà chỉ hiện màn chúc mừng 1 lần.
    private static let khoaDaXemTuDong = "chucMung.tuDong.daXem"
    private static func daXemTuDong(_ khoa: String) -> Bool {
        (UserDefaults.standard.stringArray(forKey: khoaDaXemTuDong) ?? []).contains(khoa)
    }
    /// Chờ bấm "Nhận ngay" (daCong=false) hoặc đã tự cộng mà chưa xem (daCong=true). Nil = không hiện.
    private static func trangThai(daNhan: Bool?, tuDong: Bool?, khoa: String) -> Bool? {
        if daNhan == false { return false }
        if tuDong == true, !daXemTuDong(khoa) { return true }
        return nil
    }

    /// Các quà đang chờ nhận: hạng → Top.
    static func quaCho(_ vi: KhachHangVi?) -> [QuaChucMung] {
        var ds: [QuaChucMung] = []
        if let t = vi?.thuongHangThang, t.soXu > 0,
           let daCong = trangThai(daNhan: t.daNhan, tuDong: t.tuDong, khoa: "hang-\(t.id)") {
            ds.append(QuaChucMung(
                loai: .hang,
                icon: ["Kim Cương": "💎", "Vàng": "🌟", "Bạc": "⭐"][t.hang] ?? "🎉", anh: "RuongXu",   // 11/11/2026: rương (cùng ảnh thẻ Tổng xu tích luỹ) thay hộp quà
                tieuDe: dien(NoiDung.text("chucMungHangTieuDe"), ["hang": t.hangDayDu ?? t.hang, "thang": tenThang(t.thangDat)]),
                mauHang: t.hang, soXu: t.soXu, ghiChu: NoiDung.text("chucMungHangPhu"), daCong: daCong, khoaDaXem: "hang-\(t.id)"))
        }
        if let t = vi?.thuongTopShipper, t.soXu > 0,
           let daCong = trangThai(daNhan: t.daNhan, tuDong: t.tuDong, khoa: "top-\(t.id ?? "")") {
            ds.append(QuaChucMung(
                loai: .top, icon: "🏆", anh: "ChucMungTopShipper",
                tieuDe: dien(NoiDung.text("chucMungTopTieuDe"), ["viTri": "\(t.viTri)", "thang": tenThang(t.thangDat)]),
                mauHang: "Kim Cương", soXu: t.soXu, ghiChu: NoiDung.text("chucMungTopPhu"), daCong: daCong, khoaDaXem: "top-\(t.id ?? "")"))
        }
        // Top khách đặt 100% qua app (08/11/2026).
        if let t = vi?.thuongTopKhach, t.soXu > 0,
           let daCong = trangThai(daNhan: t.daNhan, tuDong: t.tuDong, khoa: "topKhach-\(t.id ?? "")") {
            ds.append(QuaChucMung(
                loai: .topKhach, icon: "👑", anh: "ChucMungTopKhach",
                tieuDe: dien(NoiDung.text("chucMungTopKhachTieuDe"), ["viTri": "\(t.viTri)", "thang": tenThang(t.thangDat)]),
                mauHang: "Vàng", soXu: t.soXu, ghiChu: NoiDung.text("chucMungTopKhachPhu"), daCong: daCong, khoaDaXem: "topKhach-\(t.id ?? "")"))
        }
        // Từ 01/01/2027: quà tháng là voucher (chủ quán 22/12/2026) — chỉ báo, không cần bấm nhận.
        for q in vi?.quaVoucherThang ?? [] where q.soTien > 0 && !daXemTuDong("voucher-\(q.id)") {
            ds.append(QuaChucMung(
                loai: q.loai == "top" ? .topKhach : .hang, icon: q.loai == "top" ? "👑" : "🎁",
                anh: q.loai == "top" ? "ChucMungTopKhach" : "VeVoucherVang",   // vé voucher vàng thay rương (chủ quán 22/12/2026)
                tieuDe: q.ten, mauHang: q.loai == "top" ? "Vàng" : (vi?.hangThangTruoc ?? "Thành Viên"),
                soXu: q.soTien,
                ghiChu: q.hanChu.map { dien(NoiDung.text("chucMungVoucherHan"), ["han": $0]) }
                    ?? dien(NoiDung.text("chucMungVoucherPhu"), ["han": ngayHetHan(q.hetHan)]),
                daCong: true, khoaDaXem: "voucher-\(q.id)", laVoucher: true))
        }
        let boQua = boQuaPhienNay.value
        return ds.filter { !boQua.contains(khoaPhien($0)) }
    }

    /// Quà bấm nút mà API nhận lỗi (lỗi mạng, hoặc phiên dev "xem thử" bị backend chặn ghi — 20/11/2026: màn hiện lại
    /// liên tục mỗi lần tải ví) → không hiện lại tới lần mở app sau. Chỉ nhớ trong RAM nên quà thật không bị mất.
    // 04/12/2026: khoá đa luồng — nhan() chạy ngoài luồng giao diện (xem AnToan.swift).
    private static let boQuaPhienNay = BienAnToan<Set<String>>([])
    private static func khoaPhien(_ q: QuaChucMung) -> String { "\(Prefs.khachHangId ?? "")|\(q.id)|\(q.tieuDe)" }

    /// Gọi API nhận quà. Lỗi thì màn sẽ hiện lại ở lần mở app sau (không hiện lại ngay trong phiên này).
    static func nhan(_ qua: QuaChucMung) async -> Bool {
        let ok = await nhanAPI(qua)
        if !ok {
            let k = khoaPhien(qua)
            boQuaPhienNay.sua { (s: inout Set<String>) -> Void in _ = s.insert(k) }
        }
        return ok
    }

    private static func nhanAPI(_ qua: QuaChucMung) async -> Bool {
        if qua.daCong {
            if let k = qua.khoaDaXem {
                var ds = UserDefaults.standard.stringArray(forKey: khoaDaXemTuDong) ?? []
                ds.append(k)
                UserDefaults.standard.set(Array(ds.suffix(50)), forKey: khoaDaXemTuDong)
            }
            return true
        }
        switch qua.loai {
        case .hang: return await APIClient.shared.nhanThuongHang().success
        case .top: return await APIClient.shared.nhanThuongTop().success
        case .topKhach: return await APIClient.shared.nhanThuongTopKhach().success
        }
    }

    /// "2026-11-30T00:00:00" → "30/11"
    static func ngayHetHan(_ iso: String) -> String {
        let p = iso.prefix(10).split(separator: "-")
        return p.count == 3 ? "\(p[2])/\(p[1])" : ""
    }

    /// "10/2026" → "tháng 10"
    static func tenThang(_ thangDat: String) -> String {
        guard let m = thangDat.split(separator: "/").first, let so = Int(m) else { return chu("tháng trước") }
        return chu("tháng \(so)")
    }
}

struct ChucMungHangView: View {
    let qua: QuaChucMung
    let nhan: () async -> Void

    @State private var hien = false
    @State private var soDem: Double = 0
    @State private var dangNhan = false

    private var mau: (primary: Color, dark: Color) {
        Theme.hangColors[qua.mauHang] ?? Theme.hangColors["Thành Viên"]!
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: [mau.primary, mau.dark], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            // Quầng sáng sau huy hiệu
            RadialGradient(colors: [.white.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 260)
                .offset(y: -140)
                .ignoresSafeArea()
            PhaoGiayView().ignoresSafeArea().allowsHitTesting(false)

            VStack(spacing: 0) {
                Spacer()

                Group {
                    if qua.laVoucher {
                        // 22/12/2026 chủ quán: số tiền nằm TRONG vé voucher (khung trắng trống trông như lỗi).
                        SoTrenAnhVang(anh: "VeVoucherVang", tiLe: 720.0 / 383.0, chu: "\(SoDuCard.so(soDem))đ",
                                      tamY: 0.48, rong: 0.38, cao: 0.34)
                            .frame(width: 300)
                    } else if let anh = qua.anh, UIImage(named: anh) != nil {
                        Image(anh).resizable().scaledToFit().frame(width: anh == "VeVoucherVang" ? 300 : 220, height: 220)
                    } else {
                        Text(qua.icon).font(.system(size: 110))
                    }
                }
                    .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
                    .scaleEffect(hien ? 1 : 0.2)
                    .rotationEffect(.degrees(hien ? 0 : -30))
                    .animation(.spring(response: 0.6, dampingFraction: 0.55), value: hien)

                Text(chu("CHÚC MỪNG!"))
                    .font(.system(size: 15, weight: .heavy)).tracking(3)
                    .foregroundColor(.white.opacity(0.85))
                    .padding(.top, 24)

                Text(qua.tieuDe)
                    .font(.system(size: 30, weight: .heavy))
                    .multilineTextAlignment(.center)
                    .foregroundColor(.white)
                    .lineLimit(2).minimumScaleFactor(0.7)   // "Voucher Tích Điểm Tháng 12" tràn mép màn
                    .padding(.horizontal, 24)
                    .padding(.top, 6)

                VStack(spacing: 6) {
                    if !qua.laVoucher {   // voucher: số tiền đã nằm trong vé phía trên
                        Text("+\(formatXu(soDem))")
                            .font(.system(size: 40, weight: .heavy)).monospacedDigit()
                            .foregroundColor(.white)
                    }
                    if let ghiChu = qua.ghiChu {
                        Text(ghiChu)
                            .font(.system(size: 13, weight: .medium)).foregroundColor(.white.opacity(0.85))
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 18)
                    }
                }
                .padding(.vertical, 22)
                .frame(maxWidth: .infinity)
                .background(.white.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white.opacity(0.3), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(.horizontal, 28)
                .padding(.top, 28)
                .opacity(hien ? 1 : 0)
                .offset(y: hien ? 0 : 30)
                .animation(.easeOut(duration: 0.5).delay(0.25), value: hien)

                Spacer()

                Button {
                    dangNhan = true
                    Task { await nhan() }
                } label: {
                    Group {
                        if dangNhan { ProgressView().tint(mau.dark) } else { Text(qua.nutBam) }
                    }
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(mau.dark)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(.white)
                    .clipShape(Capsule())
                }
                .disabled(dangNhan)
                .padding(.horizontal, 28)
                .padding(.bottom, 24)
            }
        }
        .onAppear {
            dangNhan = false
            hien = true
            demSo()
        }
    }

    /// Số Xu chạy từ 0 lên đủ trong ~1 giây.
    private func demSo() {
        let buoc = 30
        for i in 1...buoc {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(i) * 0.03) {
                soDem = (qua.soXu * Double(i) / Double(buoc) / 1000).rounded() * 1000
                if i == buoc { soDem = qua.soXu }
            }
        }
    }
}

/// Pháo giấy rơi — vẽ bằng Canvas + TimelineView, không cần thư viện ngoài.
struct PhaoGiayView: View {
    private struct Manh {
        let x: Double, tre: Double, tocDo: Double, co: Double, mau: Color, lac: Double
    }

    private let manh: [Manh] = (0..<70).map { _ in
        Manh(x: .random(in: 0...1), tre: .random(in: 0...2.5), tocDo: .random(in: 0.12...0.25),
             co: .random(in: 6...11),
             mau: [.yellow, .white, .pink, .orange, .mint, .cyan].randomElement()!,
             lac: .random(in: 0...(2 * .pi)))
    }
    @State private var batDau = Date()

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSince(batDau)
                for m in manh {
                    let tt = t - m.tre
                    guard tt > 0 else { continue }
                    let y = (tt * m.tocDo).truncatingRemainder(dividingBy: 1.3) - 0.1
                    let x = m.x + sin(tt * 2 + m.lac) * 0.03
                    var c = ctx
                    c.translateBy(x: x * size.width, y: y * size.height)
                    c.rotate(by: .radians(tt * 3 + m.lac))
                    c.fill(Path(CGRect(x: -m.co / 2, y: -m.co / 4, width: m.co, height: m.co / 2)), with: .color(m.mau.opacity(0.9)))
                }
            }
        }
    }
}
