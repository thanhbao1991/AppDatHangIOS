import SwiftUI

/// Mời bạn (02/12/2026, chủ quán: "thật tiện, thật minh bạch"). Mã mời = SĐT của khách (03/12: bỏ nút "Mời bạn ngay",
/// chỉ người mời nhận quà, không giới hạn số bạn). Danh sách bạn đã mời + trạng thái từng người; SĐT người mời chỉ nhập
/// lúc đăng ký (LoginView), không bổ sung ở đây. Số Xu/điều kiện lấy từ server (cấu hình được), câu chữ NoiDung.
struct MoiBanView: View {
    @State private var data: MoiBanCuaToi?
    @State private var loading = true
    @State private var daChep = false

    private static let linkTaiApp = "https://appdathang.denncoffee.com"

    var body: some View {
        ScrollView {
            VStack(spacing: TK.khoangCach) {
                if let d = data {
                    if !d.bat {
                        Text(NoiDung.text("moiBanTamDung")).font(.system(size: 14)).foregroundColor(Theme.textMuted).tkThe()
                    } else {
                        bannerCard(d)
                    }
                    if let nm = d.nguoiMoiCuaToi { nguoiMoiCuaToiCard(nm, d) }
                    danhSachCard(d)
                    theLeCard(d)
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

    private func bannerCard(_ d: MoiBanCuaToi) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                TKIcon(ten: "gift.fill", mau: .orange, co: 44)
                Text(dien(NoiDung.text("moiBanBanner"), d))
                    .font(.system(size: 17, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(NoiDung.text("moiBanMaCuaBan")).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.textMuted)
                HStack {
                    Text(d.sdtCuaToi).font(.system(size: 24, weight: .heavy, design: .rounded)).monospacedDigit()
                    Spacer()
                    Button {
                        UIPasteboard.general.string = d.sdtCuaToi
                        daChep = true
                        Task { try? await Task.sleep(nanoseconds: 1_500_000_000); daChep = false }
                    } label: {
                        Label(daChep ? chu("Đã chép") : chu("Chép"), systemImage: daChep ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(Theme.primary)
                }
                Text(NoiDung.text("moiBanMaGhiChu")).font(.system(size: 12)).foregroundColor(Theme.textMuted)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg))
        }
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
        let daXong = d.banDaMoi.filter { $0.trangThai == 1 }.count
        let dangCho = d.banDaMoi.count - daXong
        return VStack(alignment: .leading, spacing: 8) {
            TKTieuDe(icon: "person.3.fill", tieuDe: NoiDung.text("moiBanDanhSachTieuDe"))
            if d.banDaMoi.isEmpty {
                Text(NoiDung.text("moiBanDanhSachTrong")).font(.system(size: 13)).foregroundColor(Theme.textMuted).padding(.vertical, 6)
            } else {
                // Tổng phần thưởng: 2 cột số lớn — đã nhận | sẽ nhận.
                HStack(spacing: 10) {
                    tongO(NoiDung.text("moiBanTongDaNhan"), d.tongXuDaNhan, soBan: daXong, mau: .green)
                    tongO(NoiDung.text("moiBanTongSeNhan"), d.tongXuSeNhan ?? 0, soBan: dangCho, mau: .orange)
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
                            Text(NoiDung.text("moiBanNgayMoi").replacingOccurrences(of: "{ngay}", with: Self.ngay(b.ngayTao))).font(.system(size: 12)).foregroundColor(Theme.textFaint)
                            if let g = b.ghiChu, !g.isEmpty {
                                Text(g).font(.system(size: 12)).foregroundColor(Theme.textMuted)
                            }
                        }
                        Spacer(minLength: 8)
                        if b.xu > 0 {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(dien(NoiDung.text("moiBanDaNhan"), d, xu: b.xu)).font(.system(size: 14, weight: .bold))
                                    .foregroundColor(b.trangThai == 1 ? .green : Theme.textMuted)
                                Text(NoiDung.text(b.trangThai == 1 ? "moiBanTongDaNhan" : "moiBanTongSeNhan"))
                                    .font(.system(size: 11)).foregroundColor(Theme.textFaint)
                            }
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .tkThe()
    }

    private func tongO(_ nhan: String, _ xu: Double, soBan: Int, mau: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(nhan).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.textMuted)
            Text("\(SoDuCard.so(xu)) Xu").font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit().foregroundColor(mau)
            Text(NoiDung.text("moiBanTuSoBan").replacingOccurrences(of: "{so}", with: "\(soBan)"))
                .font(.system(size: 12)).foregroundColor(Theme.textFaint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.bg))
    }

    private func theLeCard(_ d: MoiBanCuaToi) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TKTieuDe(icon: "doc.text.fill", mau: .blue, tieuDe: NoiDung.text("moiBanTheLeTieuDe"))
            Text(dien(NoiDung.text("moiBanTheLe"), d)).font(.system(size: 13)).foregroundColor(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            if d.donToiThieu > 0 {
                Text(dien(NoiDung.text("moiBanDonToiThieu"), d)).font(.system(size: 13)).foregroundColor(Theme.textMuted)
            }
        }
        .tkThe()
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
