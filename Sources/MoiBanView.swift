import SwiftUI

/// Mời bạn (02/12/2026, chủ quán: "thật tiện, thật minh bạch"). Mã mời = SĐT của khách; bấm "Mời bạn ngay" là mở
/// bảng chia sẻ (Zalo/Messenger…) với tin soạn sẵn. Danh sách bạn đã mời + trạng thái từng người; tài khoản vừa đăng
/// ký (≤24h) còn nhập được SĐT người mời ngay tại đây. Số Xu/điều kiện lấy từ server (cấu hình được), câu chữ NoiDung.
struct MoiBanView: View {
    @State private var data: MoiBanCuaToi?
    @State private var loading = true
    @State private var sdtNhap = ""
    @State private var tenXemTruoc: String?
    @State private var loiNhap: String?
    @State private var dangNhap = false
    @State private var thongBao: String?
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
                    if d.duocNhapNguoiMoi { nhapNguoiMoiCard(d) }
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
        .alert(thongBao ?? "", isPresented: Binding(get: { thongBao != nil }, set: { if !$0 { thongBao = nil } })) {
            Button(chu("OK")) {}
        }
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

            ShareLink(item: dien(NoiDung.text("moiBanTinChiaSe"), d)) {
                Label(NoiDung.text("moiBanNutChiaSe"), systemImage: "paperplane.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.primaryGradient))
            }
        }
        .tkThe()
    }

    private func nhapNguoiMoiCard(_ d: MoiBanCuaToi) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TKTieuDe(icon: "person.2.fill", tieuDe: NoiDung.text("moiBanNhapTieuDe"))
            TextField(NoiDung.text("moiBanNhapGoiY"), text: $sdtNhap)
                .keyboardType(.phonePad)
                .tkONhap()
                .onChange(of: sdtNhap) { moi in
                    tenXemTruoc = nil; loiNhap = nil
                    let so = moi.filter(\.isNumber)
                    guard so.count == 10 else { return }
                    Task {
                        let r = await APIClient.shared.xemTruocMoiBan(sdt: so)
                        guard so == sdtNhap.filter(\.isNumber) else { return }
                        if r.isSuccess { tenXemTruoc = r.data } else { loiNhap = r.message }
                    }
                }
            if let tenXemTruoc {
                Label(dien(NoiDung.text("moiBanNguoiMoiCuaBan"), d, ten: tenXemTruoc), systemImage: "checkmark.seal.fill")
                    .font(.system(size: 13, weight: .semibold)).foregroundColor(.green)
            }
            if let loiNhap {
                Text(loiNhap).font(.system(size: 13)).foregroundColor(Theme.danger)
            }
            Button {
                Task { await nhap() }
            } label: {
                Text(NoiDung.text("moiBanNhapNut"))
                    .font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(tenXemTruoc == nil ? Theme.textFaint : Theme.primary))
            }
            .buttonStyle(.plain)
            .disabled(tenXemTruoc == nil || dangNhap)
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
        VStack(alignment: .leading, spacing: 8) {
            TKTieuDe(icon: "person.3.fill", tieuDe: NoiDung.text("moiBanDanhSachTieuDe")) {
                if d.tongXuDaNhan > 0 {
                    Text("+\(SoDuCard.so(d.tongXuDaNhan)) Xu").font(.system(size: 14, weight: .bold)).foregroundColor(.green)
                }
            }
            if d.banDaMoi.isEmpty {
                Text(NoiDung.text("moiBanDanhSachTrong")).font(.system(size: 13)).foregroundColor(Theme.textMuted).padding(.vertical, 6)
            } else {
                ForEach(Array(d.banDaMoi.enumerated()), id: \.offset) { i, b in
                    if i > 0 { TKKe() }
                    HStack(spacing: 12) {
                        TKIcon(ten: "person.fill", mau: b.trangThai == 1 ? .green : Theme.textMuted)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(b.ten).font(.system(size: 15, weight: .semibold))
                            Text(Self.ngay(b.ngayTao)).font(.system(size: 12)).foregroundColor(Theme.textFaint)
                            if let g = b.ghiChu, !g.isEmpty {
                                Text(g).font(.system(size: 12)).foregroundColor(Theme.textMuted)
                            }
                        }
                        Spacer(minLength: 8)
                        if b.trangThai == 1 && b.xu > 0 {
                            Text(dien(NoiDung.text("moiBanDaNhan"), d, xu: b.xu)).font(.system(size: 14, weight: .bold)).foregroundColor(.green)
                        } else if b.trangThai == 0 {
                            Text(NoiDung.text("moiBanChoDonDau")).font(.system(size: 12, weight: .semibold)).foregroundColor(.orange)
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
        }
        .tkThe()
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

    private func nhap() async {
        dangNhap = true
        defer { dangNhap = false }
        let r = await APIClient.shared.nhapMoiBan(sdt: sdtNhap.filter(\.isNumber))
        thongBao = r.message ?? (r.isSuccess ? chu("Đã ghi nhận.") : chu("Không ghi nhận được, thử lại sau."))
        if r.isSuccess { sdtNhap = ""; tenXemTruoc = nil; await load() }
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
