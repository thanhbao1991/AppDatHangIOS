import SwiftUI

// Lì xì Tết (chủ quán chốt lại 27/12/2026): khách cũ hay mới như nhau — đăng nhập / vào app là hiện màn này (ContentView.kiemTraQua),
// mùng 1 đến hết mùng 10 Tết, mỗi tài khoản 1 lượt/năm. 1 phong bì, mở ra "Voucher Tết" giảm theo bậc giá trị đơn (chủ quán 28/12/2026). Máy chủ quyết hết: có hiện hay
// không (dangTet), có tự mở không (tuMo), voucher nào, chữ gì. Kiểu chọn 1 trong N phong bì ra Xu đã xoá hẳn 27/12/2026.
//
// Giao diện: ảnh phong bì `LiXiBao` + nền `LiXiNen` vẽ bằng Gemini (ô tròn giữa phong bì để trống, chữ "Lộc" do app vẽ);
// phong bì LẬT 3D như lật bài; pháo hoa vàng khi mở.

/// Chữ trên phong bì — máy chủ ráp sẵn ("Voucher", "20.000đ", "Cho đơn từ 50.000đ", "Dùng đến hết 28/02").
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
}

struct LiXiTetResult: Decodable {
    var loiChuc: String? = nil
    var voucher: LiXiTetVoucher? = nil
}

/// coVoucher = app này hiện được lì xì ra voucher (bản ≤ 1.0.25 không gửi → máy chủ ẩn lì xì).
struct NhanLiXiTetRequest: Encodable {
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

// MARK: - Thẻ ở tab Ưu đãi

/// Chưa nhận → banner đỏ nền Tết, phong bì lắc nhẹ gợi chạm; đã nhận → dòng nhỏ (chạm xem lại voucher).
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
                    if info.voucher != nil {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.xuTangChu)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.xuTangNen))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.xuTangVien, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(info.voucher == nil)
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

/// Mặt sau (đã lật): phong bì tối đi, tấm thiệp kem ghi voucher, viền vàng sáng.
private struct MatSauBao: View {
    let voucher: LiXiTetVoucher

    var body: some View {
        Image("LiXiBao").resizable().aspectRatio(tiLeBao, contentMode: .fit)
            .overlay(Color.black.opacity(0.15))
            .overlay(GeometryReader { g in
                let w = g.size.width
                VStack(spacing: w * 0.02) {
                    Text(voucher.nhan).font(.system(size: w * 0.11, weight: .bold))
                    Text(voucher.soTien)
                        .font(.system(size: w * 0.19, weight: .heavy, design: .rounded))
                        .minimumScaleFactor(0.5).lineLimit(1).padding(.horizontal, w * 0.03)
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
                .stroke(MauTet.vang, lineWidth: 3))
    }
}

/// Lật 3D quanh trục dọc như lật bài: qua 90° thì đổi sang mặt sau (Animatable để đổi mặt đúng lúc giữa chừng).
private struct LatBao: View, Animatable {
    var goc: Double
    let voucher: LiXiTetVoucher?
    var animatableData: Double {
        get { goc }
        set { goc = newValue }
    }

    var body: some View {
        ZStack {
            if goc >= 90, let voucher {
                MatSauBao(voucher: voucher)
                    .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
            } else {
                MatTruocBao()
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

// MARK: - Màn mở phong bì

/// Chạm phong bì → nó rung trong lúc chờ server → lật ra voucher + pháo hoa. `xemLai` = đã nhận từ trước: mở ra là thấy voucher.
struct LiXiTetMoView: View {
    var xemLai: LiXiTetVoucher? = nil
    /// Gọi server mở phong bì — nil = lỗi (view tự đóng, màn cha báo lỗi).
    let moBao: @MainActor () async -> LiXiTetResult?
    let onDong: () -> Void

    @State private var daCham = false
    @State private var ketQua: LiXiTetVoucher?
    @State private var daLat = false
    @State private var xong = false
    @State private var phaoHoa: Date?
    @State private var tamPhaoHoa: CGPoint = .zero

    var body: some View {
        GeometryReader { g in
            // Phong bì vừa khung: theo chiều ngang (chừa lề) và theo ~52% chiều cao; máy thấp thì nhường chỗ cho khối chữ bên dưới.
            let rong = min(g.size.width - 56, min(g.size.height * 0.52, g.size.height - 350) * tiLeBao)
            ZStack {
                VStack(spacing: 18) {
                    Spacer(minLength: g.size.height * 0.1)
                    Text(chu(xong ? "Chúc mừng năm mới!" : "Hái lộc đầu năm"))
                        .font(.system(size: 24, weight: .heavy, design: .serif))
                        .foregroundStyle(MauTet.vangNhu)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                    phongBi(rong: rong)
                    VStack(spacing: 4) {
                        if xong, let v = ketQua {
                            Text("\(v.nhan) \(v.soTien)")
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .foregroundStyle(MauTet.vangNhu)
                                .minimumScaleFactor(0.6).lineLimit(1)
                            if let dk = v.dieuKien {
                                // Voucher theo bậc: mỗi bậc 1 dòng.
                                Text(dk).font(.system(size: 17, weight: .bold)).foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                            }
                            if let han = v.hanDung {
                                Text(han).font(.system(size: 15, weight: .semibold)).foregroundColor(.white.opacity(0.9))
                            }
                        }
                    }
                    .frame(height: 132)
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
            // Đóng được khi CHƯA chạm phong bì (đang chờ server thì không cho đóng).
            if !daCham || xong {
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
            guard let xemLai else { return }
            ketQua = xemLai
            daCham = true
            daLat = true
            xong = true
        }
    }

    private func phongBi(rong: CGFloat) -> some View {
        TimelineView(.animation(paused: ketQua != nil)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            // Chưa chạm: lắc nhẹ gợi chạm; đang chờ server: rung mạnh.
            let goc = ketQua != nil ? 0 : daCham ? sin(t * 24) * 5 : sin(t * 2.6) * 2.5
            LatBao(goc: daLat ? 180 : 0, voucher: ketQua)
                .rotationEffect(.degrees(goc), anchor: .bottom)
        }
        .frame(width: rong, height: rong / tiLeBao)
        .shadow(color: daLat ? MauTet.vang.opacity(0.9) : .black.opacity(0.35), radius: daLat ? 16 : 6, y: daLat ? 0 : 3)
        .background(GeometryReader { gg in
            Color.clear.onChange(of: daCham) { _ in
                let f = gg.frame(in: .named("liXi"))
                tamPhaoHoa = CGPoint(x: f.midX, y: f.midY)
            }
        })
        .contentShape(Rectangle())
        .onTapGesture { mo() }
    }

    private func mo() {
        guard !daCham else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        daCham = true
        Task {
            guard let v = await moBao()?.voucher else { onDong(); return }
            ketQua = v
            withAnimation(.spring(response: 0.6, dampingFraction: 0.75)) { daLat = true }
            try? await Task.sleep(nanoseconds: 350_000_000)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            phaoHoa = Date()
            try? await Task.sleep(nanoseconds: 1_100_000_000)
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
