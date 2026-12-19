import SwiftUI

// Lì xì Tết (chủ quán 19/12/2026): mỗi tài khoản 1 bao trong dịp Tết (ngày voucher TETAL ở backend), Xu TẶNG
// ngẫu nhiên. Backend quyết định có hiện hay không (GET /dat-hang/li-xi-tet → dangTet) — app không tự tính ngày.

struct LiXiTetInfo: Decodable {
    let dangTet: Bool
    let daNhan: Bool
    var soXu: Double? = nil
}

struct LiXiTetResult: Decodable {
    let soXu: Double
    let loiChuc: String
}

private enum MauTet {
    static let do1 = Color(red: 0.86, green: 0.12, blue: 0.12)
    static let do2 = Color(red: 0.62, green: 0.04, blue: 0.06)
    static let vang = Color(red: 1.0, green: 0.80, blue: 0.30)
    static let vangDam = Color(red: 0.85, green: 0.60, blue: 0.10)
}

/// Thẻ trong tab Ưu đãi. Chưa nhận → bao đỏ lắc nhẹ gợi chạm; đã nhận → dòng nhỏ ghi số Xu đã nhận.
struct LiXiTetCard: View {
    let info: LiXiTetInfo
    let onMo: () -> Void

    var body: some View {
        if info.daNhan {
            HStack(spacing: 10) {
                Text("🧧").font(.system(size: 22))
                Text(chu("Bạn đã nhận lì xì Tết \(formatXu(info.soXu ?? 0)). Chúc mừng năm mới!"))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.xuTangChu)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.xuTangNen))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.xuTangVien, lineWidth: 1))
            .padding(.horizontal, 16).padding(.top, 10)
        } else {
            Button(action: onMo) {
                HStack(spacing: 14) {
                    TimelineView(.animation) { tl in
                        let t = tl.date.timeIntervalSinceReferenceDate
                        // Lắc 0,6 s rồi nghỉ 1,4 s — đủ gợi chạm mà không rối mắt.
                        let pha = t.truncatingRemainder(dividingBy: 2.0)
                        let goc = pha < 0.6 ? sin(pha / 0.6 * .pi * 4) * 7 : 0
                        BaoLiXi(mo: false)
                            .frame(width: 54, height: 72)
                            .rotationEffect(.degrees(goc), anchor: .bottom)
                    }
                    .frame(width: 60, height: 78)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(chu("Lì xì Tết từ Đenn"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.white)
                        Text(chu("Chạm để mở bao lì xì của bạn"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(MauTet.vang)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(MauTet.vang)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: [MauTet.do1, MauTet.do2], startPoint: .topLeading, endPoint: .bottomTrailing))
                )
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(MauTet.vang.opacity(0.6), lineWidth: 1))
                .shadow(color: MauTet.do2.opacity(0.3), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16).padding(.top, 10)
        }
    }
}

/// Bao lì xì vẽ bằng hình (không cần ảnh): thân đỏ, nắp tam giác viền vàng, đồng tiền vàng chữ "Lộc".
struct BaoLiXi: View {
    var mo: Bool

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                    .fill(LinearGradient(colors: [MauTet.do1, MauTet.do2], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: w * 0.1, style: .continuous).stroke(MauTet.vang, lineWidth: max(1, w * 0.025)))
                NapBao()
                    .fill(LinearGradient(colors: [MauTet.do1.opacity(0.95), MauTet.do2], startPoint: .top, endPoint: .bottom))
                    .overlay(NapBao().stroke(MauTet.vang, lineWidth: max(1, w * 0.025)))
                    .frame(width: w, height: h * 0.42)
                    .rotation3DEffect(.degrees(mo ? 180 : 0), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.5)
                    .opacity(mo ? 0 : 1)
                ZStack {
                    Circle().fill(LinearGradient(colors: [MauTet.vang, MauTet.vangDam], startPoint: .top, endPoint: .bottom))
                    Circle().stroke(Color.white.opacity(0.6), lineWidth: max(1, w * 0.015)).padding(w * 0.03)
                    Text("Lộc")
                        .font(.system(size: w * 0.2, weight: .heavy, design: .serif))
                        .foregroundColor(MauTet.do2)
                }
                .frame(width: w * 0.42, height: w * 0.42)
                .offset(y: h * 0.42 - w * 0.21)
                .opacity(mo ? 0 : 1)
            }
        }
    }
}

private struct NapBao: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX * 0.8, y: r.maxY * 0.75))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.maxX * 0.2, y: r.maxY * 0.75))
        p.closeSubpath()
        return p
    }
}

/// Màn mở bao: bao lắc trong lúc chờ server → nắp bật, thiệp vàng trồi lên ghi số Xu + lời chúc.
struct LiXiTetMoView: View {
    /// nil = đang chờ server.
    let ketQua: LiXiTetResult?
    let onDong: () -> Void
    @State private var hienThiep = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
                .onTapGesture { if ketQua != nil { onDong() } }
            VStack(spacing: 28) {
                ZStack {
                    // Thiệp nằm sau bao, trồi lên khi mở.
                    VStack(spacing: 8) {
                        Text(chu("Lì xì Tết"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(MauTet.do2.opacity(0.8))
                        Text("+\(formatXu(ketQua?.soXu ?? 0))")
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .foregroundColor(MauTet.do2)
                            .minimumScaleFactor(0.6).lineLimit(1)
                        Text(ketQua?.loiChuc ?? "")
                            .font(.system(size: 16, weight: .bold, design: .serif))
                            .foregroundColor(MauTet.do1)
                            .multilineTextAlignment(.center)
                    }
                    .padding(18)
                    .frame(width: 200, height: 170)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 1, green: 0.97, blue: 0.86), MauTet.vang], startPoint: .top, endPoint: .bottom)))
                    .offset(y: hienThiep ? -215 : 0)
                    .scaleEffect(hienThiep ? 1.08 : 0.9)

                    TimelineView(.animation(paused: ketQua != nil)) { tl in
                        let t = tl.date.timeIntervalSinceReferenceDate
                        BaoLiXi(mo: hienThiep)
                            .frame(width: 220, height: 300)
                            .rotationEffect(.degrees(ketQua == nil ? sin(t * 18) * 4 : 0), anchor: .bottom)
                    }
                    .frame(width: 220, height: 300)
                }
                .frame(height: 300)
                .padding(.top, 200)

                Button(action: onDong) {
                    Text(chu("Nhận lì xì"))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(MauTet.do2)
                        .padding(.horizontal, 40).padding(.vertical, 13)
                        .background(Capsule().fill(LinearGradient(colors: [MauTet.vang, MauTet.vangDam], startPoint: .top, endPoint: .bottom)))
                }
                .opacity(hienThiep ? 1 : 0)
                .disabled(!hienThiep)
            }
        }
        .onChange(of: ketQua != nil) { co in
            guard co else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.interpolatingSpring(stiffness: 120, damping: 12).delay(0.1)) { hienThiep = true }
        }
    }
}

/// Nền trong suốt cho fullScreenCover (iOS 16.0 chưa có presentationBackground) — thấy tab Ưu đãi mờ phía sau.
struct XoaNenFullScreen: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        DispatchQueue.main.async { v.superview?.superview?.backgroundColor = .clear }
        return v
    }
    func updateUIView(_ uiView: UIView, context: Context) {}
}
