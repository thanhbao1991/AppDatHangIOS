import SwiftUI
import UIKit

/// Mời bạn (02/12/2026, chủ quán: "thật tiện, thật minh bạch"). Mã mời = SĐT của khách (03/12: bỏ nút "Mời bạn ngay",
/// chỉ người mời nhận quà, không giới hạn số bạn). Danh sách bạn đã mời + trạng thái từng người; SĐT người mời chỉ nhập
/// lúc đăng ký (LoginView), không bổ sung ở đây. Số Xu/điều kiện lấy từ server (cấu hình được), câu chữ NoiDung.
struct MoiBanView: View {
    @State private var data: MoiBanCuaToi?
    @State private var loading = true
    @State private var daChep = false

    // Cùng bộ màu màn Nạp Xu / Bảng xếp hạng (03/12/2026, chủ quán "làm lại cho đồng bộ").
    private static let xanh1 = Color(red: 0.16, green: 0.27, blue: 0.52)
    private static let xanh2 = Color(red: 0.08, green: 0.13, blue: 0.28)
    private static let vang1 = Color(red: 1.0, green: 0.90, blue: 0.55)
    private static let vang2 = Color(red: 0.96, green: 0.68, blue: 0.16)
    private static let nau = Color(red: 0.45, green: 0.27, blue: 0.02)
    private static var vang: LinearGradient { LinearGradient(colors: [vang1, vang2], startPoint: .top, endPoint: .bottom) }

    private static let linkTaiApp = "https://appdathang.denncoffee.com"

    var body: some View {
        ScrollView {
            VStack(spacing: TK.khoangCach) {
                if let d = data {
                    if !d.bat {
                        Text(NoiDung.text("moiBanTamDung")).font(.system(size: 14)).foregroundColor(Theme.textMuted).tkThe()
                    } else {
                        bannerCard(d)
                        maMoiCard(d)
                        huongDan(d)
                    }
                    if let nm = d.nguoiMoiCuaToi { nguoiMoiCuaToiCard(nm, d) }
                    danhSachCard(d)
                } else if loading {
                    ProgressView().padding(.top, 60)
                } else {
                    Text(chu("Không tải được dữ liệu. Kéo xuống để thử lại.")).foregroundColor(Theme.textMuted).padding(.top, 60)
                }
            }
            .tkManHinh()
        }
        .background(Theme.bg)
        .navigationTitle(NoiDung.text("moiBanTieuDe"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await Task { await load() }.value }
    }

    // MARK: - Thẻ

    /// Thẻ đầu màn kiểu Nạp Xu: nền xanh đậm, hộp quà trong đồng vàng, số Xu vàng lớn (nhấp nháy nhẹ) + câu phụ trắng.
    private func bannerCard(_ d: MoiBanCuaToi) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(Self.vang).frame(width: 56, height: 56)
                    .shadow(color: Self.vang2.opacity(0.5), radius: 8, y: 3)
                Image(systemName: "person.2.fill").font(.system(size: 22, weight: .bold)).foregroundColor(Self.nau)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(dien(NoiDung.text("moiBanBanner"), d))
                    .font(.system(size: 30, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Self.vang)
                    .lineLimit(1).minimumScaleFactor(0.7) // 03/12 chủ quán: không nhấp nháy nữa
                Text(NoiDung.text("moiBanBannerPhu"))
                    .font(.system(size: 14, weight: .semibold)).foregroundColor(.white.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LinearGradient(colors: [Self.xanh1, Self.xanh2], startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "circle.circle.fill").font(.system(size: 90))
                    .foregroundColor(.white.opacity(0.06)).offset(x: 20, y: -20)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Self.xanh2.opacity(0.25), radius: 10, y: 5)
        )
    }

    /// Mã mời: thẻ trắng viền vàng mảnh (như ô gói nạp), số lớn + nút Sao chép.
    private func maMoiCard(_ d: MoiBanCuaToi) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(NoiDung.text("moiBanMaCuaBan")).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.textMuted)
                Text(d.sdtCuaToi).font(.system(size: 26, weight: .heavy, design: .rounded)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            Button {
                UIPasteboard.general.string = d.sdtCuaToi
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                daChep = true
                Task { try? await Task.sleep(nanoseconds: 1_500_000_000); daChep = false }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: daChep ? "checkmark" : "doc.on.doc.fill").font(.system(size: 12, weight: .bold))
                    Text(NoiDung.text(daChep ? "moiBanDaSaoChep" : "moiBanSaoChep")).font(.system(size: 13, weight: .heavy))
                }
                .foregroundColor(Self.nau)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Capsule().fill(Self.vang))
                .shadow(color: Self.vang2.opacity(0.4), radius: 4, y: 2)
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: TK.bo, style: .continuous)
                .fill(Color(.systemBackground))
                .overlay(RoundedRectangle(cornerRadius: TK.bo, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [Self.vang1.opacity(0.9), Self.vang2.opacity(0.25)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2))
                .shadow(color: Self.vang2.opacity(0.12), radius: 10, y: 4)
        )
    }

    /// Hướng dẫn: các bước đánh số tròn xanh đậm như "Cách nạp". Câu server dạng "1. …\n2. …" — bỏ số đầu dòng.
    private func huongDan(_ d: MoiBanCuaToi) -> some View {
        var buoc = dien(NoiDung.text("moiBanTheLe"), d).split(separator: "\n").map {
            String($0).replacingOccurrences(of: #"^\s*\d+[.)]\s*"#, with: "", options: .regularExpression)
        }.filter { !$0.isEmpty }
        if d.donToiThieu > 0 { buoc.append(dien(NoiDung.text("moiBanDonToiThieu"), d)) }
        return VStack(alignment: .leading, spacing: 12) {
            Text(NoiDung.text("moiBanTheLeTieuDe")).font(.system(size: 15, weight: .heavy))
            ForEach(Array(buoc.enumerated()), id: \.offset) { i, b in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundColor(.white)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(LinearGradient(colors: [Self.xanh1, Self.xanh2], startPoint: .top, endPoint: .bottom)))
                    Text(b).font(.system(size: 14, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 3)
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tkThe()
    }

    private func nguoiMoiCuaToiCard(_ nm: MoiBanDong, _ d: MoiBanCuaToi) -> some View {
        HStack(spacing: 12) {
            TKIcon(ten: nm.trangThai == 1 ? "checkmark.circle.fill" : "hourglass", mau: nm.trangThai == 1 ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(dien(NoiDung.text("moiBanNguoiMoiCuaBan"), d, ten: nm.ten)).font(.system(size: 15, weight: .semibold))
                Text(nm.trangThai == 1
                     ? dien(NoiDung.text("moiBanQuaCuaBanDaNhan"), d, xu: nm.xu)
                     : dien(NoiDung.text("moiBanQuaCuaBanCho"), d))
                    .font(.system(size: 12)).foregroundColor(Theme.textMuted)
            }
            Spacer(minLength: 0)
        }
        .tkThe(dem: 14)
    }

    private func danhSachCard(_ d: MoiBanCuaToi) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TKTieuDe(icon: "person.3.fill", tieuDe: NoiDung.text("moiBanDanhSachTieuDe"))
            if d.banDaMoi.isEmpty {
                Text(NoiDung.text("moiBanDanhSachTrong")).font(.system(size: 13)).foregroundColor(Theme.textMuted).padding(.vertical, 6)
            } else {
                // Tổng phần thưởng: 2 cột số lớn — đã nhận | sẽ nhận.
                HStack(spacing: 10) {
                    tongO(NoiDung.text("moiBanTongDaNhan"), d.tongXuDaNhan, mau: .green)
                    tongO(NoiDung.text("moiBanTongSeNhan"), d.tongXuSeNhan ?? 0, mau: .orange)
                }
                .padding(.bottom, 4)
                ForEach(Array(d.banDaMoi.enumerated()), id: \.offset) { i, b in
                    if i > 0 { TKKe() }
                    HStack(spacing: 12) {
                        TKIcon(ten: b.trangThai == 1 ? "checkmark.circle.fill" : "hourglass", mau: b.trangThai == 1 ? .green : .orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.ten).font(.system(size: 15, weight: .semibold))
                            Text(NoiDung.text(b.trangThai == 1 ? "moiBanDaXongDonDau" : "moiBanChoDonDau"))
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(b.trangThai == 1 ? .green : .orange)
                            if let g = b.ghiChu, !g.isEmpty {
                                Text(g).font(.system(size: 12)).foregroundColor(Theme.textMuted)
                            }
                        }
                        Spacer(minLength: 8)
                        // Ngày mời trên, số Xu dưới (03/12, chủ quán).
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(Self.ngay(b.ngayTao)).font(.system(size: 12)).foregroundColor(Theme.textFaint)
                            // 07/12/2026: dòng đang chờ KHÔNG hiện "+N Xu" — khách tưởng đã cộng mà ví không thấy;
                            // số sắp nhận đã có ở ô "Sẽ nhận", bước đơn của bạn nằm ở ghiChu (backend).
                            if b.xu > 0 && b.trangThai == 1 {
                                Text(dien(NoiDung.text("moiBanDaNhan"), d, xu: b.xu)).font(.system(size: 14, weight: .bold))
                                    .foregroundColor(b.trangThai == 1 ? .green : Theme.textMuted)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .tkThe()
    }

    private func tongO(_ nhan: String, _ xu: Double, mau: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(nhan).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.textMuted)
            Text("\(SoDuCard.so(xu)) Xu").font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(mau)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg))
    }

    // MARK: - Dữ liệu

    private func load() async {
        loading = true
        if let d = await APIClient.shared.getMoiBan() { data = d }
        loading = false
    }

    /// Thay biến trong câu chữ server: {xuMoi} {xuBan} {sdt} {toiDa} {donToiThieu} {link} {xu} {ten}.
    private func dien(_ mau: String, _ d: MoiBanCuaToi, xu: Double? = nil, ten: String? = nil) -> String {
        var s = mau
        let thay: [String: String] = [
            "{xuMoi}": SoDuCard.so(d.xuNguoiMoi), "{xuBan}": SoDuCard.so(d.xuNguoiDuocMoi), "{sdt}": d.sdtCuaToi,
            "{toiDa}": "\(d.toiDaMoiThang)", "{donToiThieu}": SoDuCard.so(d.donToiThieu), "{link}": Self.linkTaiApp,
            "{xu}": SoDuCard.so(xu ?? 0), "{ten}": ten ?? "",
        ]
        for (k, v) in thay { s = s.replacingOccurrences(of: k, with: v) }
        return s
    }

    /// "2026-12-02T18:30:00" (giờ VN) → "02/12/2026".
    private static func ngay(_ s: String) -> String {
        let p = s.prefix(10).split(separator: "-")
        return p.count == 3 ? "\(p[2])/\(p[1])/\(p[0])" : s
    }
}
