import SwiftUI

// Lì xì Tết (chủ quán 19/12/2026): mỗi tài khoản 1 lượt trong dịp Tết (ngày voucher TETAL ở backend). Khách TỰ CHỌN
// 1 trong N phong bì (mặc định 4: 5k/10k/15k/20k — giá trị + tỉ lệ cài ở app quản lý). Mở xong, các phong bì còn lại
// tự lật để khách thấy trong đó có gì (minh bạch). Backend quyết định có hiện hay không (dangTet) và giá trị.

struct LiXiTetInfo: Decodable {
    let dangTet: Bool
    let daNhan: Bool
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
}

struct NhanLiXiTetRequest: Encodable { let viTri: Int }

private enum MauTet {
    static let do1 = Color(red: 0.86, green: 0.12, blue: 0.12)
    static let do2 = Color(red: 0.62, green: 0.04, blue: 0.06)
    static let vang = Color(red: 1.0, green: 0.80, blue: 0.30)
    static let vangDam = Color(red: 0.85, green: 0.60, blue: 0.10)
    static let kem = Color(red: 1, green: 0.97, blue: 0.86)
}

/// Thẻ trong tab Ưu đãi. Chưa nhận → bao đỏ lắc nhẹ gợi chạm; đã nhận → dòng nhỏ ghi số Xu (chạm xem lại các phong bì).
struct LiXiTetCard: View {
    let info: LiXiTetInfo
    let onMo: () -> Void

    var body: some View {
        if info.daNhan {
            Button(action: onMo) {
                HStack(spacing: 10) {
                    Text("🧧").font(.system(size: 22))
                    Text(chu("Bạn đã nhận lì xì Tết \(formatXu(info.soXu ?? 0)). Chúc mừng năm mới!"))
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
                        BaoLiXi(giaTri: nil)
                            .frame(width: 54, height: 72)
                            .rotationEffect(.degrees(goc), anchor: .bottom)
                    }
                    .frame(width: 60, height: 78)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(chu("Lì xì Tết từ Đenn"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.white)
                        Text(chu("Chọn 1 trong \(info.soBao ?? 4) phong bì may mắn"))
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

/// Phong bì vẽ bằng hình (không cần ảnh). giaTri nil = đang đóng (nắp + đồng "Lộc"); có = đã mở, hiện số Xu.
struct BaoLiXi: View {
    var giaTri: Double?
    var noiBat = false

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let mo = giaTri != nil
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                    .fill(LinearGradient(colors: [MauTet.do1, MauTet.do2], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: w * 0.1, style: .continuous)
                        .stroke(noiBat ? MauTet.vang : MauTet.vang.opacity(0.8), lineWidth: max(1, w * (noiBat ? 0.05 : 0.025))))
                NapBao()
                    .fill(LinearGradient(colors: [MauTet.do1.opacity(0.95), MauTet.do2], startPoint: .top, endPoint: .bottom))
                    .overlay(NapBao().stroke(MauTet.vang, lineWidth: max(1, w * 0.025)))
                    .frame(width: w, height: h * 0.42)
                    .rotation3DEffect(.degrees(mo ? 180 : 0), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.5)
                    .opacity(mo ? 0 : 1)
                if let giaTri {
                    VStack(spacing: h * 0.01) {
                        Text(soGon(giaTri))
                            .font(.system(size: w * 0.24, weight: .heavy, design: .rounded))
                            .minimumScaleFactor(0.5).lineLimit(1)
                        Text("Xu").font(.system(size: w * 0.12, weight: .bold))
                    }
                    .foregroundColor(MauTet.do2)
                    .frame(width: w * 0.78, height: h * 0.42)
                    .background(RoundedRectangle(cornerRadius: w * 0.08, style: .continuous)
                        .fill(LinearGradient(colors: [MauTet.kem, MauTet.vang], startPoint: .top, endPoint: .bottom)))
                    .offset(y: h * 0.29)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                } else {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [MauTet.vang, MauTet.vangDam], startPoint: .top, endPoint: .bottom))
                        Circle().stroke(Color.white.opacity(0.6), lineWidth: max(1, w * 0.015)).padding(w * 0.03)
                        Text("Lộc")
                            .font(.system(size: w * 0.2, weight: .heavy, design: .serif))
                            .foregroundColor(MauTet.do2)
                    }
                    .frame(width: w * 0.42, height: w * 0.42)
                    .offset(y: h * 0.42 - w * 0.21)
                }
            }
        }
    }

    /// 15000 → "15.000".
    private func soGon(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: v)) ?? "\(Int(v))"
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

/// Màn chọn phong bì. Chạm 1 phong bì → nó lắc trong lúc chờ server → bung ra số Xu; sau đó các phong bì còn lại
/// lần lượt tự lật (minh bạch). `xemLai` = đã nhận từ trước: mở ra là thấy hết như lúc mở.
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

    private var cot: [GridItem] { Array(repeating: GridItem(.flexible(), spacing: 18), count: soBao <= 4 ? 2 : 3) }

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 22) {
                Text(chu(xong ? "Chúc mừng năm mới!" : "Chọn 1 phong bì lì xì"))
                    .font(.system(size: 22, weight: .heavy))
                    .foregroundColor(MauTet.vang)
                LazyVGrid(columns: cot, spacing: 18) {
                    ForEach(0..<soBao, id: \.self) { i in baoO(i) }
                }
                .padding(.horizontal, 30)

                VStack(spacing: 6) {
                    if xong, let kq = ketQua {
                        Text("+\(formatXu(kq.soXu))")
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .foregroundColor(.white)
                        Text(kq.loiChuc)
                            .font(.system(size: 17, weight: .bold, design: .serif))
                            .foregroundColor(MauTet.vang)
                        Text(chu("Xu đã vào ví — các phong bì khác được mở để bạn xem."))
                            .font(.system(size: 12))
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
                .frame(height: 90)

                Button(action: onDong) {
                    Text(chu(xemLai != nil ? "Đóng" : "Nhận lì xì"))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(MauTet.do2)
                        .padding(.horizontal, 40).padding(.vertical, 13)
                        .background(Capsule().fill(LinearGradient(colors: [MauTet.vang, MauTet.vangDam], startPoint: .top, endPoint: .bottom)))
                }
                .opacity(xong ? 1 : 0)
                .disabled(!xong)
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
        guard daLat.contains(i), let ds = ketQua?.cacBao, i < ds.count else { return nil }
        return ds[i]
    }

    @ViewBuilder private func baoO(_ i: Int) -> some View {
        let laChon = chon == i
        let dangCho = laChon && ketQua == nil
        TimelineView(.animation(paused: !(chon == nil || dangCho))) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            // Chưa chọn: lắc nhẹ lệch pha từng phong bì; đang chờ server: phong bì được chọn rung mạnh.
            let goc = dangCho ? sin(t * 22) * 5 : (chon == nil ? sin(t * 3 + Double(i)) * 2.5 : 0)
            BaoLiXi(giaTri: giaTri(i), noiBat: laChon && xong)
                .aspectRatio(0.74, contentMode: .fit)
                .rotationEffect(.degrees(goc), anchor: .bottom)
        }
        .aspectRatio(0.74, contentMode: .fit)
        .scaleEffect(laChon && ketQua != nil ? 1.06 : 1)
        .opacity(chon != nil && !laChon && daLat.contains(i) ? 0.7 : 1)
        .shadow(color: laChon && xong ? MauTet.vang.opacity(0.8) : .clear, radius: 14)
        .contentShape(Rectangle())
        .onTapGesture { chonBao(i) }
    }

    private func chonBao(_ i: Int) {
        guard chon == nil else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        chon = i
        Task {
            guard let kq = await moBao(i) else { onDong(); return }
            let viTri = kq.viTri ?? i
            // Backend cũ không trả cacBao → chỉ lật phong bì đã chọn.
            ketQua = LiXiTetResult(soXu: kq.soXu, loiChuc: kq.loiChuc, viTri: viTri,
                                   cacBao: kq.cacBao ?? (0..<soBao).map { $0 == viTri ? kq.soXu : 0 })
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            withAnimation(.interpolatingSpring(stiffness: 140, damping: 12)) { _ = daLat.insert(viTri) }
            try? await Task.sleep(nanoseconds: 900_000_000)
            if kq.cacBao != nil {
                for j in 0..<soBao where j != viTri {
                    withAnimation(.easeOut(duration: 0.35)) { _ = daLat.insert(j) }
                    try? await Task.sleep(nanoseconds: 350_000_000)
                }
            }
            withAnimation(.easeOut(duration: 0.3)) { xong = true }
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
