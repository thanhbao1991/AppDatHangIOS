import SwiftUI

// 27/12/2026 (chủ quán): lì xì ra VOUCHER, 1 phong bì, vào app là tự mở màn này (ContentView.kiemTraQua). Máy chủ gửi
// `voucher` + `soBao` = 1. Kiểu chọn 1 trong N phong bì ra Xu GIỮ NGUYÊN bên dưới, chỉ đang ẩn: máy chủ không gửi `voucher`
// (tắt voucher LIXITET) là hiện lại, không cần nộp store.
//
// Lì xì Tết (chủ quán 19/12/2026): mỗi tài khoản 1 lượt trong dịp Tết (ngày voucher TETAL ở backend). Khách TỰ CHỌN
// 1 trong N phong bì (mặc định 4: 5k/10k/15k/20k — giá trị + tỉ lệ cài ở app quản lý). Mở xong, các phong bì còn lại
// tự lật để khách thấy trong đó có gì (minh bạch). Backend quyết định có hiện hay không (dangTet) và giá trị.
//
// Giao diện v2 (chủ quán "giao diện cần cải tiến — tuỳ bạn", 19/12): ảnh phong bì `LiXiBao` + nền `LiXiNen` vẽ bằng
// Gemini (ô tròn giữa phong bì để trống, chữ "Lộc" do app vẽ); phong bì LẬT 3D như lật bài; pháo hoa vàng khi trúng.

/// Chữ trên phong bì khi lì xì ra voucher — máy chủ ráp sẵn ("Voucher", "20.000đ", "Cho đơn từ 50.000đ", "Dùng đến hết 28/02").
struct LiXiTetVoucher: Decodable, Equatable {
    let nhan: String
    let soTien: String
    var dieuKien: String? = nil
    var hanDung: String? = nil
}

struct LiXiTetInfo: Decodable {
    let dangTet: Bool
    let daNhan: Bool
    var voucher: LiXiTetVoucher? = nil
    /// Máy chủ bảo vào app là mở luôn màn nhận lì xì (chưa nhận).
    var tuMo: Bool? = nil
    var soXu: Double? = nil
    var soBao: Int? = nil
    var viTri: Int? = nil
    var cacBao: [Double]? = nil
}

struct LiXiTetResult: Decodable {
    let soXu: Double
    let loiChuc: String
    var viTri: Int? = nil
    var cacBao: [Double]? = nil
    var voucher: LiXiTetVoucher? = nil
}

/// coVoucher = app này hiện được lì xì ra voucher (bản ≤ 1.0.25 không gửi → máy chủ không trả voucher).
struct NhanLiXiTetRequest: Encodable {
    let viTri: Int
    var coVoucher = true
}

/// Màn lì xì tự mở khi vào app: mỗi ngày hỏi lại 1 lần cho tới khi khách mở phong bì (đóng dấu X thì hôm sau / mở lại app mới
/// hỏi tiếp, không bật lại liên tục mỗi lần quay lại từ nền). Chỉ nhớ trong RAM, riêng từng tài khoản.
@MainActor
enum LiXiTetTuMo {
    private static var daHoi: String?
    private static var khoa: String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
        let c = cal.dateComponents([.year, .month, .day], from: Date())
        return "\(Prefs.khachHangId ?? "anon")-\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    static func danhDauDaHoi() { daHoi = khoa }

    /// Lì xì cần tự mở bây giờ, nil = không (ngoài Tết, đã nhận, đã hỏi hôm nay, lỗi mạng).
    static func kiemTra() async -> LiXiTetInfo? {
        guard daHoi != khoa, let info = await APIClient.shared.getLiXiTet(), Self.canMo(info) else { return nil }
        return info
    }

    nonisolated static func canMo(_ info: LiXiTetInfo) -> Bool { info.dangTet && !info.daNhan && info.tuMo == true }
}

private enum MauTet {
    static let do1 = Color(red: 0.86, green: 0.12, blue: 0.12)
    static let do2 = Color(red: 0.55, green: 0.04, blue: 0.06)
    static let vang = Color(red: 1.0, green: 0.82, blue: 0.36)
    static let vangDam = Color(red: 0.85, green: 0.60, blue: 0.10)
    static let kem = Color(red: 1, green: 0.97, blue: 0.86)
    static var vangNhu: LinearGradient {
        LinearGradient(colors: [Color(red: 1, green: 0.93, blue: 0.62), vang, vangDam], startPoint: .top, endPoint: .bottom)
    }
}

/// Tỉ lệ ảnh LiXiBao (467×833).
private let tiLeBao: CGFloat = 467.0 / 833.0

private func soGon(_ v: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.groupingSeparator = "."
    f.maximumFractionDigits = 0
    return f.string(from: NSNumber(value: v)) ?? "\(Int(v))"
}

// MARK: - Thẻ ở tab Ưu đãi

/// Chưa nhận → banner đỏ nền Tết, phong bì lắc nhẹ gợi chạm; đã nhận → dòng nhỏ ghi số Xu (chạm xem lại các phong bì).
struct LiXiTetCard: View {
    let info: LiXiTetInfo
    let onMo: () -> Void

    var body: some View {
        if info.daNhan {
            Button(action: onMo) {
                HStack(spacing: 10) {
                    Image("LiXiBao").resizable().aspectRatio(tiLeBao, contentMode: .fit).frame(height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 2, style: .continuous))
                    Text(chu("Chúc mừng năm mới!"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.xuTangChu)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if info.cacBao != nil {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.xuTangChu)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.xuTangNen))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.xuTangVien, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(info.cacBao == nil)
            .padding(.horizontal, 16).padding(.top, 10)
        } else {
            Button(action: onMo) {
                HStack(spacing: 14) {
                    TimelineView(.animation) { tl in
                        let t = tl.date.timeIntervalSinceReferenceDate
                        // Lắc 0,6 s rồi nghỉ 1,4 s — đủ gợi chạm mà không rối mắt.
                        let pha = t.truncatingRemainder(dividingBy: 2.0)
                        let goc = pha < 0.6 ? sin(pha / 0.6 * .pi * 4) * 7 : 0
                        MatTruocBao()
                            .frame(height: 76)
                            .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                            .rotationEffect(.degrees(goc), anchor: .bottom)
                    }
                    .frame(width: 48, height: 80)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(chu("Lì xì năm mới"))
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundStyle(MauTet.vangNhu)
                        Text(chu("Cung chúc tân xuân"))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white.opacity(0.92))
                    }
                    Spacer(minLength: 0)
                    Text(chu("Mở"))
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(MauTet.do2)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Capsule().fill(MauTet.vangNhu))
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(
                    Image("LiXiNen").resizable().scaledToFill()
                        .overlay(LinearGradient(colors: [.black.opacity(0.15), .clear], startPoint: .leading, endPoint: .trailing))
                )
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(MauTet.vang.opacity(0.7), lineWidth: 1))
                .shadow(color: MauTet.do2.opacity(0.35), radius: 10, y: 5)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.top, 10)
        }
    }
}

// MARK: - Phong bì

/// Mặt trước: ảnh phong bì + chữ "Lộc" nhũ vàng trong ô tròn giữa (ô tròn tâm ≈ 50% cao, đường kính ≈ 45% rộng).
struct MatTruocBao: View {
    var body: some View {
        Image("LiXiBao").resizable().aspectRatio(tiLeBao, contentMode: .fit)
            .overlay(GeometryReader { g in
                Text("Lộc")
                    .font(.system(size: g.size.width * 0.2, weight: .heavy, design: .serif))
                    .foregroundStyle(MauTet.vangNhu)
                    .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                    .position(x: g.size.width * 0.5, y: g.size.height * 0.502)
            })
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
    }
}

/// Mặt sau (đã lật): phong bì tối đi, tấm thiệp kem ghi số Xu. noiBat = phong bì khách chọn (viền vàng sáng).
private struct MatSauBao: View {
    let giaTri: Double
    let noiBat: Bool
    var voucher: LiXiTetVoucher? = nil

    var body: some View {
        Image("LiXiBao").resizable().aspectRatio(tiLeBao, contentMode: .fit)
            .overlay(Color.black.opacity(noiBat ? 0.15 : 0.4))
            .overlay(GeometryReader { g in
                let w = g.size.width
                VStack(spacing: w * 0.02) {
                    if let voucher {
                        Text(voucher.nhan).font(.system(size: w * 0.11, weight: .bold))
                        Text(voucher.soTien)
                            .font(.system(size: w * 0.19, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, w * 0.03)
                    } else {
                        Text(soGon(giaTri))
                            .font(.system(size: w * 0.22, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.5).lineLimit(1)
                        Text("Xu").font(.system(size: w * 0.12, weight: .bold))
                    }
                }
                .foregroundColor(MauTet.do2)
                .frame(width: w * 0.8, height: g.size.height * 0.34)
                .background(RoundedRectangle(cornerRadius: w * 0.07, style: .continuous)
                    .fill(LinearGradient(colors: [MauTet.kem, MauTet.vang], startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: w * 0.07, style: .continuous).stroke(MauTet.vangDam, lineWidth: 1))
                .position(x: w / 2, y: g.size.height * 0.52)
            })
            .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous)
                .stroke(noiBat ? MauTet.vang : .clear, lineWidth: 3))
    }
}

/// Lật 3D quanh trục dọc như lật bài: qua 90° thì đổi sang mặt sau (Animatable để đổi mặt đúng lúc giữa chừng).
private struct LatBao: View, Animatable {
    var goc: Double
    let giaTri: Double?
    let noiBat: Bool
    var voucher: LiXiTetVoucher? = nil
    var animatableData: Double {
        get { goc }
        set { goc = newValue }
    }

    var body: some View {
        ZStack {
            if goc < 90 || giaTri == nil {
                MatTruocBao()
            } else {
                MatSauBao(giaTri: giaTri ?? 0, noiBat: noiBat, voucher: voucher)
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            }
        }
        .rotation3DEffect(.degrees(goc), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
    }
}

// MARK: - Pháo hoa

/// Hạt vàng/đỏ/trắng bung từ 1 điểm rồi rơi + mờ dần (~1,8 s). `goc` = thời điểm bắn.
private struct PhaoHoa: View {
    let tam: CGPoint
    let batDau: Date
    // @State: sinh hạt 1 lần — màn cha vẽ lại (lật phong bì) không làm hạt đổi chỗ.
    @State private var hat: [(goc: Double, toc: Double, mau: Color, co: Double)] = (0..<70).map { _ in
        (Double.random(in: 0..<(2 * .pi)), Double.random(in: 120...340),
         [MauTet.vang, Color(red: 1, green: 0.93, blue: 0.62), .white, Color(red: 1, green: 0.35, blue: 0.3)].randomElement()!,
         Double.random(in: 3...6.5))
    }

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, _ in
                let t = tl.date.timeIntervalSince(batDau)
                guard t >= 0, t < 1.8 else { return }
                let mo = max(0, 1 - t / 1.8)
                for h in hat {
                    let x = tam.x + cos(h.goc) * h.toc * t
                    let y = tam.y + sin(h.goc) * h.toc * t + 260 * t * t
                    let r = h.co * (0.6 + 0.4 * mo)
                    ctx.opacity = mo
                    ctx.fill(Path(ellipseIn: CGRect(x: x - r / 2, y: y - r / 2, width: r, height: r)), with: .color(h.mau))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Màn chọn phong bì

/// Chạm 1 phong bì → nó rung trong lúc chờ server → lật ra số Xu + pháo hoa; sau đó các phong bì còn lại lần lượt
/// tự lật (minh bạch). `xemLai` = đã nhận từ trước: mở ra là thấy hết như lúc mở.
struct LiXiTetMoView: View {
    let soBao: Int
    var xemLai: LiXiTetResult? = nil
    /// Gọi server cho phong bì vị trí i — nil = lỗi (view tự đóng, màn cha báo lỗi).
    let moBao: @MainActor (Int) async -> LiXiTetResult?
    let onDong: () -> Void

    @State private var chon: Int?
    @State private var ketQua: LiXiTetResult?
    /// Các phong bì đã lật (gồm phong bì khách chọn).
    @State private var daLat: Set<Int> = []
    @State private var xong = false
    @State private var phaoHoa: Date?
    @State private var tamPhaoHoa: CGPoint = .zero

    private var soCot: Int { soBao == 1 ? 1 : soBao <= 4 ? 2 : (soBao <= 6 ? 3 : 4) }
    private var soHang: Int { (soBao + soCot - 1) / soCot }

    var body: some View {
        GeometryReader { g in
            let khe: CGFloat = 16
            // Phong bì vừa khung: theo chiều ngang (chừa lề) và theo ~52% chiều cao cho lưới.
            let rong = min((g.size.width - 56 - CGFloat(soCot - 1) * khe) / CGFloat(soCot),
                           (g.size.height * 0.52 - CGFloat(soHang - 1) * khe) / CGFloat(soHang) * tiLeBao)
            ZStack {
                VStack(spacing: 18) {
                    Spacer(minLength: g.size.height * 0.1)
                    Text(chu(xong ? "Chúc mừng năm mới!" : "Hái lộc đầu năm"))
                        .font(.system(size: 24, weight: .heavy, design: .serif))
                        .foregroundStyle(MauTet.vangNhu)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(rong), spacing: khe), count: soCot), spacing: khe) {
                        ForEach(0..<soBao, id: \.self) { i in baoO(i, rong: rong) }
                    }
                    VStack(spacing: 4) {
                        if xong, let kq = ketQua, let v = kq.voucher {
                            Text("\(v.nhan) \(v.soTien)")
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .foregroundStyle(MauTet.vangNhu)
                                .minimumScaleFactor(0.6).lineLimit(1)
                            if let dk = v.dieuKien {
                                Text(dk).font(.system(size: 18, weight: .bold)).foregroundColor(.white)
                            }
                            if let han = v.hanDung {
                                Text(han).font(.system(size: 15, weight: .semibold)).foregroundColor(.white.opacity(0.9))
                            }
                        } else if xong, let kq = ketQua {
                            Text("+\(formatXu(kq.soXu))")
                                .font(.system(size: 32, weight: .heavy, design: .rounded))
                                .foregroundStyle(MauTet.vangNhu)
                            Text(kq.loiChuc)
                                .font(.system(size: 18, weight: .bold, design: .serif))
                                .foregroundColor(.white)
                        }
                    }
                    .frame(height: 96)
                    .transition(.opacity)
                    Button(action: onDong) {
                        Text(chu(xemLai != nil ? "Đóng" : "Nhận lì xì"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(MauTet.do2)
                            .padding(.horizontal, 44).padding(.vertical, 13)
                            .background(Capsule().fill(MauTet.vangNhu))
                            .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
                    }
                    .opacity(xong ? 1 : 0)
                    .disabled(!xong)
                    Spacer(minLength: g.size.height * 0.12)
                }
                .frame(maxWidth: .infinity)
                if let phaoHoa { PhaoHoa(tam: tamPhaoHoa, batDau: phaoHoa) }
            }
            .coordinateSpace(name: "liXi")
        }
        .background(
            Image("LiXiNen").resizable().scaledToFill().ignoresSafeArea()
                .overlay(Color.black.opacity(0.12).ignoresSafeArea())
        )
        .overlay(alignment: .topTrailing) {
            // Lỡ chạm nhầm thẻ: đóng được khi CHƯA chọn phong bì (đang chờ server thì không cho đóng).
            if chon == nil || xong {
                Button(action: onDong) {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(.black.opacity(0.3)))
                }
                .padding(.trailing, 16).padding(.top, 8)
            }
        }
        .onAppear {
            guard let xemLai, let ds = xemLai.cacBao else { return }
            ketQua = xemLai
            chon = xemLai.viTri
            daLat = Set(0..<ds.count)
            xong = true
        }
    }

    private func giaTri(_ i: Int) -> Double? {
        guard let ds = ketQua?.cacBao, i < ds.count else { return nil }
        return ds[i]
    }

    @ViewBuilder private func baoO(_ i: Int, rong: CGFloat) -> some View {
        let laChon = chon == i
        let dangCho = laChon && ketQua == nil
        TimelineView(.animation(paused: !(chon == nil || dangCho))) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            // Chưa chọn: lắc nhẹ lệch pha từng phong bì; đang chờ server: phong bì được chọn rung mạnh.
            let goc = dangCho ? sin(t * 24) * 5 : (chon == nil ? sin(t * 2.6 + Double(i) * 1.3) * 2.5 : 0)
            LatBao(goc: daLat.contains(i) ? 180 : 0, giaTri: giaTri(i), noiBat: laChon, voucher: ketQua?.voucher)
                .rotationEffect(.degrees(goc), anchor: .bottom)
        }
        .frame(width: rong, height: rong / tiLeBao)
        .scaleEffect(laChon && ketQua != nil ? (soBao == 1 ? 1 : 1.07) : (chon != nil && !laChon ? 0.95 : 1))
        .shadow(color: laChon && daLat.contains(i) ? MauTet.vang.opacity(0.9) : .black.opacity(0.35),
                radius: laChon && daLat.contains(i) ? 16 : 6, y: laChon && daLat.contains(i) ? 0 : 3)
        .zIndex(laChon ? 1 : 0)
        .background(GeometryReader { gg in
            Color.clear.onChange(of: chon) { c in
                if c == i { let f = gg.frame(in: .named("liXi")); tamPhaoHoa = CGPoint(x: f.midX, y: f.midY) }
            }
        })
        .contentShape(Rectangle())
        .onTapGesture { chonBao(i) }
    }

    private func chonBao(_ i: Int) {
        guard chon == nil else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.easeOut(duration: 0.25)) { chon = i }
        Task {
            guard let kq = await moBao(i) else { onDong(); return }
            let viTri = kq.viTri ?? i
            // Backend cũ không trả cacBao → chỉ lật phong bì đã chọn.
            ketQua = LiXiTetResult(soXu: kq.soXu, loiChuc: kq.loiChuc, viTri: viTri,
                                   cacBao: kq.cacBao ?? (0..<soBao).map { $0 == viTri ? kq.soXu : 0 },
                                   voucher: kq.voucher)
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75)) { _ = daLat.insert(viTri) }
            try? await Task.sleep(nanoseconds: 350_000_000)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            phaoHoa = Date()
            try? await Task.sleep(nanoseconds: 1_100_000_000)
            if kq.cacBao != nil, soBao > 1 {
                for j in 0..<soBao where j != viTri {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) { _ = daLat.insert(j) }
                    try? await Task.sleep(nanoseconds: 380_000_000)
                }
            }
            withAnimation(.easeOut(duration: 0.35)) { xong = true }
        }
    }
}

/// Nền trong suốt cho fullScreenCover (iOS 16.0 chưa có presentationBackground) — giữ để dùng chung nếu cần.
struct XoaNenFullScreen: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        DispatchQueue.main.async { v.superview?.superview?.backgroundColor = .clear }
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
