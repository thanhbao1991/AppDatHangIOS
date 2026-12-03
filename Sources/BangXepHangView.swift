import SwiftUI

/// Bảng xếp hạng công khai tháng này (08/11/2026) — mở khi chạm nhãn "Top N"/"Top ?" trên thẻ hạng. Shipper xem bảng
/// shipper, khách xem bảng khách (xếp theo Xu sẽ nhận ngày 1 tháng sau). Tên người khác đã che ở backend.
struct BangXepHang: Decodable {
    let tieuDe: String
    let moTa: String
    let dong: [BangXepHangDong]
    let viTriCuaBan: Int?
    let soDonCuaBan: Int
    let xuCuaBan: Double?
    let conLaiDeVuot: Double
    let lyDo: String?
    /// 03/12/2026: "Chốt sổ 23:59 ngày 31/12 · còn 28 ngày" — backend dựng sẵn; nil/rỗng = ẩn (backend cũ không có).
    let chotSo: String?
    /// Đồng hồ đếm ngược (03/12/2026): giây còn tới lúc chốt (tính lúc server trả), tiêu đề, nhãn 4 ô — đều từ backend.
    let chotSoConGiay: Double?
    let chotSoTieuDe: String?
    let chotSoDonVi: [String]?
}

struct BangXepHangDong: Decodable, Identifiable {
    let viTri: Int
    let ten: String
    let soDon: Int
    let xu: Double?
    let thuongXu: Double
    let laBan: Bool
    var id: String { "\(viTri)-\(ten)" }
}

/// Thiết kế lại 09/11/2026 theo mẫu chủ quán gửi: nền kem ấm, bục 3D vàng/bạc/đồng, mỗi người top 3 có vương miện
/// riêng, tên trên nhãn trắng + Xu trên nhãn xanh đậm; hạng 4–10 trong thẻ trắng, avatar màu pastel, người có quà
/// (hạng 4) tô vàng; cuối màn là lời cảm ơn (câu chữ từ backend).
struct BangXepHangView: View {
    @Environment(\.dismiss) private var dismiss
    // 09/11/2026: hiện ngay bảng lần trước (BoNhoTam), tải lại rồi thay vào.
    @State private var bang: BangXepHang? = BoNhoTam.bangXepHang
    @State private var loi = false
    /// Mốc chốt sổ theo đồng hồ máy = lúc nhận response + chotSoConGiay. Chỉ có sau lần tải mới (bảng nhớ tạm không đủ
    /// biết đã trôi bao lâu) — bảng tải lại ngay khi mở nên đồng hồ hiện gần như tức thì.
    @State private var chotLuc: Date?

    private static let kem = Color(red: 1.0, green: 0.976, blue: 0.937)
    private static let kemDam = Color(red: 0.984, green: 0.937, blue: 0.851)
    private static let xanhDam = Color(red: 0.11, green: 0.16, blue: 0.29)
    private static let nau = Color(red: 0.55, green: 0.38, blue: 0.14)

    var body: some View {
        NavigationStack {
            Group {
                if let bang {
                    ScrollView {
                        VStack(spacing: 18) {
                            if let chotLuc { DemNguocChotSo(den: chotLuc, tieuDe: bang.chotSoTieuDe ?? "",
                                                            donVi: bang.chotSoDonVi ?? [], phu: bang.chotSo ?? "") }
                            if bang.dong.isEmpty {
                                Text(chu("Chưa có ai trong bảng tháng này."))
                                    .foregroundColor(.secondary).padding(.vertical, 60)
                            } else {
                                // 03/12/2026: bục = 3 dòng ĐẦU theo thứ tự (không theo số hạng) — đồng Xu thì đồng
                                // hạng (vd 1, 2, 2, 4) nên trước đây người đồng hạng thứ 2 bị mất khỏi bục lẫn danh sách.
                                buc(Array(bang.dong.prefix(3)))
                                let conLai = Array(bang.dong.dropFirst(3))
                                if !conLai.isEmpty {
                                    VStack(spacing: 8) {
                                        ForEach(conLai) { d in dongView(d) }
                                    }
                                    .padding(8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                                            .fill(Color.white.opacity(0.85))
                                            .shadow(color: Self.nau.opacity(0.10), radius: 12, y: 4)
                                    )
                                }
                                camOn
                            }
                        }
                        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 28)
                    }
                    .background(
                        LinearGradient(colors: [Self.kem, Self.kemDam], startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea()
                    )
                } else if loi {
                    VStack(spacing: 12) {
                        Text(chu("Chưa tải được bảng xếp hạng.")).foregroundColor(.secondary)
                        Button(chu("Thử lại")) { Task { await tai() } }
                    }
                } else {
                    ProgressView()
                }
            }
            .navigationTitle(bang?.tieuDe ?? "Bảng xếp hạng")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(chu("Xong")) { dismiss() } } }
        }
        .task { await tai() }
    }

    private func tai() async {
        loi = false
        if let b = await APIClient.shared.getBangXepHang() {
            bang = b
            chotLuc = b.chotSoConGiay.map { Date().addingTimeInterval($0) }
            BoNhoTam.bangXepHang = b
        } else if bang == nil { loi = true } // đang hiện bảng cũ thì giữ, không báo lỗi
    }

    // MARK: - Màu huy chương (sáng → đậm cho khối 3D)

    static func mauHuyChuong(_ viTri: Int) -> (sang: Color, dam: Color) {
        switch viTri {
        case 1: return (Color(red: 1.0, green: 0.86, blue: 0.40), Color(red: 0.90, green: 0.62, blue: 0.10))
        case 2: return (Color(red: 0.90, green: 0.92, blue: 0.95), Color(red: 0.62, green: 0.66, blue: 0.73))
        default: return (Color(red: 0.96, green: 0.72, blue: 0.55), Color(red: 0.76, green: 0.45, blue: 0.27))
        }
    }

    /// Màu pastel cố định theo chữ cái — mỗi người một màu, không đổi giữa các lần mở.
    static func mauPastel(_ ten: String) -> Color {
        let bang: [Color] = [
            Color(red: 0.80, green: 0.88, blue: 1.00), Color(red: 0.88, green: 0.84, blue: 0.98),
            Color(red: 0.80, green: 0.94, blue: 0.86), Color(red: 1.00, green: 0.84, blue: 0.84),
            Color(red: 0.80, green: 0.94, blue: 0.94), Color(red: 1.00, green: 0.90, blue: 0.78),
        ]
        let so = ten.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return bang[so % bang.count]
    }

    /// Chữ cái đầu cho ô tròn; tên chỉ còn SĐT che ("•••• 6947") thì dùng 2 số cuối.
    static func kyTuDaiDien(_ ten: String) -> String {
        let t = ten.trimmingCharacters(in: .whitespaces)
        if t.hasPrefix("•") { return String(t.filter(\.isNumber).suffix(2)) }
        return t.first.map { String($0).uppercased() } ?? "?"
    }

    /// Dòng của chính mình backend trả tên "Bạn" → hiện hình người thay vì chữ "B".
    @ViewBuilder
    private func daiDien(_ d: BangXepHangDong, co: CGFloat, mau: Color) -> some View {
        if d.laBan {
            Image(systemName: "person.fill").font(.system(size: co * 0.95, weight: .bold)).foregroundColor(mau)
        } else {
            Text(Self.kyTuDaiDien(d.ten))
                .font(.system(size: co, weight: .heavy, design: .rounded)).foregroundColor(mau)
        }
    }

    // MARK: - Bục top 3 (2 · 1 · 3)

    private func buc(_ top: [BangXepHangDong]) -> some View {
        // Ô giữa = người đứng đầu, trái = thứ 2, phải = thứ 3 (theo thứ tự dòng, mỗi người giữ số hạng thật).
        return VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach([1, 0, 2], id: \.self) { i in
                    if i < top.count { cotBuc(top[i]) } else { Color.clear.frame(maxWidth: .infinity) }
                }
            }
            // Bệ trắng dưới chân bục
            Capsule()
                .fill(LinearGradient(colors: [.white, Self.kemDam], startPoint: .top, endPoint: .bottom))
                .frame(height: 16)
                .shadow(color: Self.nau.opacity(0.15), radius: 6, y: 3)
                .padding(.horizontal, -6)
        }
        .padding(.top, 8)
    }

    private func cotBuc(_ d: BangXepHangDong) -> some View {
        let (sang, dam) = Self.mauHuyChuong(d.viTri)
        let laMot = d.viTri == 1
        let co: CGFloat = laMot ? 86 : 66
        return VStack(spacing: 0) {
            // Vương miện + vòng huy chương (+ cành nguyệt quế cho hạng 1 trên iOS 17)
            ZStack {
                if laMot { nguyetQue(mau: dam, co: co) }
                VStack(spacing: -8) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: laMot ? 28 : 20))
                        .foregroundStyle(LinearGradient(colors: [sang, dam], startPoint: .top, endPoint: .bottom))
                        .shadow(color: dam.opacity(0.4), radius: 2, y: 1)
                        .zIndex(1)
                    Circle()
                        .fill(LinearGradient(colors: [.white, sang.opacity(0.5)], startPoint: .top, endPoint: .bottom))
                        .overlay(daiDien(d, co: co * 0.36, mau: dam))
                        .padding(5)
                        .background(Circle().fill(LinearGradient(colors: [sang, dam], startPoint: .topLeading, endPoint: .bottomTrailing)))
                        .frame(width: co, height: co)
                        .shadow(color: dam.opacity(0.35), radius: 6, y: 3)
                }
            }
            // Nhãn tên (trắng) + điểm Xu hiện tại (chữ nhỏ, nhạt). Chủ quán 10/11/2026: điểm đang nổi hơn giải
            // thưởng → giải thưởng mới là nhãn xanh đậm nổi bật (trên khối bục), điểm lùi xuống thành chữ phụ.
            VStack(spacing: 3) {
                Text(d.ten)
                    .font(.system(size: 13, weight: .bold)).foregroundColor(Self.xanhDam)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(Capsule().fill(.white).shadow(color: Self.nau.opacity(0.12), radius: 3, y: 1))
                Text(giaTri(d.xu, soDon: d.soDon))
                    .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundColor(Self.xanhDam.opacity(0.55))
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            .padding(.top, 6).padding(.horizontal, 4).padding(.bottom, 16)
            // Khối bục 3D: mặt trên sáng, thân chuyển đậm, số lớn trắng; giải thưởng là nhãn xanh đậm vắt qua mép trên
            VStack(spacing: 2) {
                if d.thuongXu > 0 {
                    nhanQua(d.thuongXu, viTri: d.viTri, laMot: laMot)
                        .padding(.top, -14)
                } else {
                    Color.clear.frame(height: 4)
                }
                Text("\(d.viTri)")
                    .font(.system(size: laMot ? 44 : 34, weight: .black, design: .rounded))
                    .foregroundColor(.white)
                    .shadow(color: dam.opacity(0.8), radius: 1, y: 2)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .top)
            .frame(height: laMot ? 124 : (d.viTri == 2 ? 96 : 80), alignment: .top)
            .background(
                ZStack(alignment: .top) {
                    LinearGradient(colors: [sang, dam], startPoint: .top, endPoint: .bottom)
                    // mặt trên của khối
                    LinearGradient(colors: [.white.opacity(0.7), sang.opacity(0.2)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 10)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous)) // chỉ cắt nền — nhãn quà được tràn mép trên
            )
        }
        .frame(maxWidth: .infinity)
    }

    /// Nhãn giải thưởng (03/12/2026, chủ quán: "chưa sang trọng") — kiểu đen-vàng: nền xanh đen sâu, chữ + hộp quà dát
    /// vàng kim, viền kim loại theo hạng (1 vàng, 2 bạc, 3 đồng, còn lại vàng), ánh sáng mép trên + vệt sáng lướt qua.
    /// 03/12 (chủ quán): chỉ Top 1–3 dùng nhãn bóng đen-vàng; hạng 4 trở đi giữ nhãn xanh đậm phẳng như cũ.
    @ViewBuilder
    private func nhanQua(_ xu: Double, viTri: Int, laMot: Bool) -> some View {
        if viTri <= 3 {
            NhanQuaSangTrong(chu: "+\(formatXu(xu))", vien: Self.vienKimLoai(viTri), laMot: laMot)
        } else {
            HStack(spacing: 4) {
                Image(systemName: "gift.fill").font(.system(size: 11, weight: .bold))
                Text("+\(formatXu(xu))")
                    .font(.system(size: 13, weight: .heavy, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
            .foregroundColor(.white)
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(Capsule().fill(Self.xanhDam))
            .overlay(Capsule().stroke(Color(red: 1.0, green: 0.80, blue: 0.35), lineWidth: 1.5))
            .shadow(color: Self.xanhDam.opacity(0.3), radius: 4, y: 2)
        }
    }

    static func vienKimLoai(_ viTri: Int) -> [Color] {
        switch viTri {
        case 2: return [Color(red: 0.97, green: 0.98, blue: 1.0), Color(red: 0.62, green: 0.66, blue: 0.74), Color(red: 0.90, green: 0.92, blue: 0.96)]
        case 3: return [Color(red: 1.0, green: 0.85, blue: 0.70), Color(red: 0.70, green: 0.42, blue: 0.22), Color(red: 0.95, green: 0.70, blue: 0.50)]
        default: return [Color(red: 1.0, green: 0.93, blue: 0.62), Color(red: 0.80, green: 0.56, blue: 0.12), Color(red: 1.0, green: 0.84, blue: 0.40)]
        }
    }

    @ViewBuilder
    private func nguyetQue(mau: Color, co: CGFloat) -> some View {
        if #available(iOS 17.0, *) {
            HStack(spacing: co * 0.55) {
                Image(systemName: "laurel.leading")
                Image(systemName: "laurel.trailing")
            }
            .font(.system(size: co * 0.62, weight: .regular))
            .foregroundStyle(mau.opacity(0.8))
            .offset(y: 10)
        }
    }

    // MARK: - Hạng 4–10

    private func dongView(_ d: BangXepHangDong) -> some View {
        let coQua = d.thuongXu > 0
        return HStack(spacing: 12) {
            VStack(spacing: 0) {
                if coQua {
                    Image(systemName: "crown.fill").font(.system(size: 10)).foregroundColor(Color(red: 0.95, green: 0.70, blue: 0.15))
                }
                Text("\(d.viTri)")
                    .font(.system(size: 16, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundColor(Self.xanhDam)
            }
            .frame(width: 26)
            Circle()
                .fill(Self.mauPastel(d.ten))
                .overlay(Circle().stroke(.white, lineWidth: 2.5))
                .overlay(daiDien(d, co: 16, mau: Self.xanhDam.opacity(0.85)))
                .frame(width: 42, height: 42)
                .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(d.ten)
                    .font(.system(size: 15, weight: d.laBan ? .heavy : .semibold)).foregroundColor(Self.xanhDam)
                    .lineLimit(1)
                // Mọi dòng: điểm là chữ phụ dưới tên (giống bục top 3); cột phải chỉ dành cho quà.
                Text(giaTri(d.xu, soDon: d.soDon))
                    .font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundColor(Self.xanhDam.opacity(0.55))
            }
            Spacer()
            if coQua {
                nhanQua(d.thuongXu, viTri: d.viTri, laMot: false)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(coQua
                      ? AnyShapeStyle(LinearGradient(colors: [Color(red: 1.0, green: 0.95, blue: 0.82), Color(red: 1.0, green: 0.98, blue: 0.92)],
                                                     startPoint: .leading, endPoint: .trailing))
                      : AnyShapeStyle(Color.white))
        )
        // Chủ quán 09/11/2026: hạng có quà (top 4) không cần khung viền — chỉ tô nền vàng nhạt.
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(d.laBan && !coQua ? Theme.primary : Color.black.opacity(coQua ? 0 : 0.04),
                        lineWidth: d.laBan && !coQua ? 1.5 : 1)
        )
    }

    // MARK: - Lời cảm ơn cuối màn

    private var camOn: some View {
        VStack(spacing: 2) {
            HStack(spacing: 8) {
                Image(systemName: "heart.fill").font(.system(size: 10))
                Text(NoiDung.text("bxhCamOn"))
                    .font(.system(size: 22, weight: .semibold, design: .serif)).italic()
                Image(systemName: "heart.fill").font(.system(size: 10))
            }
            .foregroundColor(Self.nau)
            Text(NoiDung.text("bxhCamOnPhu"))
                .font(.system(size: 13)).foregroundColor(Self.nau.opacity(0.8))
        }
        .padding(.top, 6)
    }

    /// Điểm xếp hạng — dòng phụ. Chủ quán 10/11/2026: "vừa xu điểm vừa xu thưởng lộn xộn" → chỉ giải thưởng mang
    /// chữ "Xu"; điểm ghi "Tích luỹ 20.050" (không đơn vị) để không lẫn với quà.
    private func giaTri(_ xu: Double?, soDon: Int) -> String {
        if let xu, xu > 0 {
            // 21/11/2026: bỏ chữ "Tích luỹ", chỉ còn số.
            return formatXu(xu).replacingOccurrences(of: " Xu", with: "")
        }
        return "\(soDon) đơn"
    }
}

/// Đồng hồ đếm ngược chốt sổ (03/12/2026, chủ quán: nhãn chữ "quá xấu, không hấp dẫn"): thẻ xanh đậm viền vàng,
/// 4 ô số vàng lớn Ngày : Giờ : Phút : Giây nhảy từng giây, dòng phụ ngày chốt/nhận quà. Câu chữ từ backend.
struct DemNguocChotSo: View {
    let den: Date
    let tieuDe: String
    let donVi: [String]
    let phu: String

    private static let xanh1 = Color(red: 0.16, green: 0.24, blue: 0.45)
    private static let xanh2 = Color(red: 0.09, green: 0.13, blue: 0.26)
    private static let vang1 = Color(red: 1.0, green: 0.90, blue: 0.55)
    private static let vang2 = Color(red: 0.96, green: 0.68, blue: 0.16)

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let con = max(0, Int(den.timeIntervalSince(tl.date).rounded(.down)))
            VStack(spacing: 10) {
                if !tieuDe.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "hourglass").font(.system(size: 12, weight: .heavy))
                        Text(tieuDe.uppercased()).font(.system(size: 12, weight: .heavy)).tracking(1.5)
                    }
                    .foregroundColor(Self.vang1)
                }
                HStack(alignment: .top, spacing: 4) {
                    // 03/12: đồng hồ cát đứng trước ô Ngày (bỏ dòng tiêu đề)
                    Image(systemName: "hourglass").font(.system(size: 22, weight: .heavy))
                        .foregroundStyle(LinearGradient(colors: [Self.vang1, Self.vang2], startPoint: .top, endPoint: .bottom))
                        .frame(height: 52).padding(.trailing, 2)
                    o(con / 86_400, 0)
                    haiCham
                    o(con % 86_400 / 3_600, 1)
                    haiCham
                    o(con % 3_600 / 60, 2)
                    haiCham
                    o(con % 60, 3)
                }
                if !phu.isEmpty {
                    Text(phu).font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.7))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .padding(.vertical, 14).padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Self.xanh1, Self.xanh2], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [Self.vang1.opacity(0.9), Self.vang2.opacity(0.35)],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
                    .shadow(color: Self.xanh2.opacity(0.30), radius: 12, y: 6)
            )
        }
    }

    private func o(_ so: Int, _ i: Int) -> some View {
        VStack(spacing: 3) {
            Text(String(format: "%02d", so))
                .font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundStyle(LinearGradient(colors: [Self.vang1, Self.vang2], startPoint: .top, endPoint: .bottom))
                .frame(width: 62, height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.09))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
                )
            Text(i < donVi.count ? donVi[i] : "").font(.system(size: 11, weight: .bold)).foregroundColor(.white.opacity(0.65))
        }
    }

    private var haiCham: some View {
        Text(":").font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundColor(Self.vang2)
            .frame(height: 52)
    }
}

/// Nhãn "+50.000 Xu" kiểu đen-vàng sang trọng (03/12/2026) — dùng cho bục top 3 và hàng 4–10.
struct NhanQuaSangTrong: View {
    let chu: String
    let vien: [Color]
    let laMot: Bool

    private static let nen1 = Color(red: 0.16, green: 0.19, blue: 0.32)
    private static let nen2 = Color(red: 0.05, green: 0.07, blue: 0.14)
    private static let vang = LinearGradient(colors: [Color(red: 1.0, green: 0.95, blue: 0.70), Color(red: 0.98, green: 0.80, blue: 0.33),
                                                      Color(red: 0.85, green: 0.60, blue: 0.15)], startPoint: .top, endPoint: .bottom)

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "gift.fill").font(.system(size: laMot ? 13 : 11, weight: .bold))
                .foregroundStyle(Self.vang)
            Text(chu)
                .font(.system(size: laMot ? 16 : 13, weight: .black, design: .rounded)).monospacedDigit()
                .foregroundStyle(Self.vang)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, laMot ? 13 : 10).padding(.vertical, laMot ? 7 : 6)
        .background(
            ZStack {
                Capsule().fill(LinearGradient(colors: [Self.nen1, Self.nen2], startPoint: .top, endPoint: .bottom))
                // ánh sáng mép trên như mặt men bóng
                Capsule().inset(by: 2)
                    .stroke(LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .center), lineWidth: 1)
                VetSang().clipShape(Capsule())
            }
        )
        .overlay(Capsule().strokeBorder(LinearGradient(colors: vien, startPoint: .topLeading, endPoint: .bottomTrailing),
                                        lineWidth: laMot ? 2 : 1.5))
        .shadow(color: vien[1].opacity(0.45), radius: 6, y: 3)
    }
}

/// Vệt sáng chéo lướt qua nhãn mỗi 3 giây.
private struct VetSang: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3.0)
            let p = min(t / 0.9, 1) // lướt trong 0,9s đầu chu kỳ
            GeometryReader { g in
                LinearGradient(colors: [.clear, .white.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: g.size.width * 0.35)
                    .rotationEffect(.degrees(20))
                    .offset(x: -g.size.width * 0.5 + p * g.size.width * 1.6)
                    .opacity(p < 1 ? 1 : 0)
            }
        }
        .allowsHitTesting(false)
    }
}
