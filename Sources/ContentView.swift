import SwiftUI

/// Giai đoạn 0 (khung dự án): route đăng nhập/đã đăng nhập đã nối APIClient thật, nhưng UI hai bên
/// vẫn là placeholder — LoginView/MainTabView thật sẽ thay vào ở Giai đoạn 1-5 (xem project memory
/// nếu tìm bối cảnh: kế hoạch chuyển AppDatHangIOS từ React Native sang native SwiftUI).
struct ContentView: View {
    @State private var isLoggedIn = Prefs.isLoggedIn
    @State private var batBuocCapNhat: AppVersionPolicy?
    /// Có dịp lưu máy → màn chào hiện ngay khung hình đầu (không chờ server), xem SeasonalEvent.dipLe.
    @State private var seasonalSplash: SeasonalTheme? = SeasonalEvent.canHienSplash() ? SeasonalEvent.active : nil
    /// Màn chào đang hiện là bản bật sẵn từ dịp lưu máy lúc mở app → hiện đầy ngay, không mờ dần vào (SeasonalSplashView).
    @State private var splashHienNgay = SeasonalEvent.canHienSplash()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // Apple 5.1.1(v): khách chưa đăng nhập vẫn xem được thực đơn/giỏ hàng — chỉ bắt đăng nhập ở
        // tính năng gắn với tài khoản (đặt hàng, đơn hàng, voucher, ưu đãi, tài khoản), xem MainTabView.
        MainTabView(isLoggedIn: $isLoggedIn)
        .onReceive(NotificationCenter.default.publisher(for: .sessionExpired)) { _ in
            isLoggedIn = false
        }
        // Cổng chặn phiên bản tối thiểu, xem VersionGate.swift. Phủ lên TRÊN cùng, không đóng được.
        .overlay {
            if let policy = batBuocCapNhat { ForceUpdateView(policy: policy) }
        }
        // Màn thoáng qua dịp lễ (kiểu banner sale Shopee) — chỉ lúc mở app (cold launch), không lặp lại
        // mỗi lần quay lại từ nền (xem onChange scenePhase bên dưới, không gọi hàm này). 1 lần/ngày/dịp,
        // xem SeasonalEvent.canHienSplash. zIndex cao hơn ForceUpdateView phòng cả 2 cùng true lúc khởi
        // động (hiếm, nhưng không nên để splash kẹt dưới cổng chặn không đóng được).
        .overlay {
            if let theme = seasonalSplash {
                SeasonalSplashView(theme: theme, hienNgay: splashHienNgay) {
                    SeasonalEvent.danhDauDaHienSplash()
                    seasonalSplash = nil
                    splashHienNgay = false
                    SeasonalEvent.doiIconSauManChao()
                    // Màn sinh nhật chờ màn chào dịp lễ — kiểm lại ngay khi màn chào đóng.
                    Task { try? await Task.sleep(nanoseconds: 400_000_000); await kiemTraQua() }
                }
                .zIndex(10)
            }
        }
        .task { await kiemTraPhienBan() }
        .task { await NoiDung.taiLai() }
        .task { await kiemTraQua() }
        .task {
            // Đã hiện sẵn từ bản lưu máy → chỉ tải lại ngầm. Chưa có (lần đầu vào dịp) thì chỉ hiện nếu server trả kịp
            // ~1,5s; chậm hơn thì bỏ lần này — khỏi bật màn chào đè lên lúc khách đang xem thực đơn.
            let daHienSan = seasonalSplash != nil
            let batDau = Date()
            await SeasonalEvent.load()
            if !daHienSan, Date().timeIntervalSince(batDau) < 1.5, SeasonalEvent.canHienSplash() {
                seasonalSplash = SeasonalEvent.active
            }
        }
        #if DEV_LOGIN
        .onReceive(NotificationCenter.default.publisher(for: .xemTruocSinhNhat)) { _ in
            // Ưu tiên voucher sinh nhật thật của tài khoản; không có thì dùng voucher mẫu.
            Task {
                let thatSu = await APIClient.shared.getVoucherCuaToi().first { $0.laSinhNhat == true }
                sinhNhat = thatSu ?? VoucherCuaToi(
                    id: "xem-truoc", thuTu: nil, ma: "BIRTHDAY", ten: "Quà sinh nhật",
                    moTa: "Dùng 1 lần trong tháng sinh nhật của bạn", soTienGiam: 0, loaiGiam: "PhanTram",
                    phanTramGiam: 15, giamToiDa: 10000, donToiThieu: nil, daSuDung: false)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .xemTruocSplash)) { _ in
            // Xem trước: tải ảnh dịp (nếu chưa có) rồi mới mở màn chào.
            Task {
                if let t = SeasonalEvent.active { await ManChaoCache.taiNeuCan(ma: t.maDaiDien, duongDan: nil) }
                seasonalSplash = SeasonalEvent.active
            }
        }
        #endif
        .onChange(of: scenePhase) { phase in
            // Cờ "đang mở" cho báo lỗi văng app (BaoLoi.swift): chỉ bật khi app thật sự đang hiện.
            BaoLoi.dangMo(phase == .active)
            // SeasonalEvent.load: iOS chỉ cho đổi icon khi app đang mở → kiểm mỗi lần quay lại app.
            if phase == .active { Task { await kiemTraPhienBan(); await kiemTraQua(); await SeasonalEvent.load(); await NoiDung.taiLai(batBuoc: false) } }
        }
        .onChange(of: isLoggedIn) { v in
            // Chờ màn đăng nhập đóng hẳn: bật màn mới lúc màn cũ đang đóng thì iOS bỏ qua — khách mới quét card, vừa đăng ký
            // xong sẽ không thấy lì xì.
            if v { Task { try? await Task.sleep(nanoseconds: 800_000_000); await kiemTraQua() } }
        }
        #if DEV_LOGIN
        .onReceive(NotificationCenter.default.publisher(for: .xemTruocLiXi)) { _ in
            liXiXemThu = true
            liXi = LiXiTetInfo(dangTet: true, daNhan: false, voucher: Self.liXiMau, tuMo: true, soBao: 1)
        }
        #endif
        // Lì xì Tết: vào app là mở luôn (chủ quán 27/12/2026).
        .fullScreenCover(isPresented: Binding(get: { liXi != nil }, set: { if !$0 { liXi = nil } })) {
            LiXiTetMoView(soBao: max(1, liXi?.soBao ?? 1), moBao: moBaoLiXi) { dongLiXi() }
        }
        .alert(chu("Chưa mở được lì xì"), isPresented: Binding(get: { loiLiXi != nil }, set: { if !$0 { loiLiXi = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(loiLiXi ?? "") }
        // Màn chúc mừng quà đầu tháng — ở cấp toàn app (06/11/2026): trước đây chỉ MenuView kiểm, khách hay mở
        // thẳng tab Đơn hàng bấm "Đặt lại" (app còn sống nền) nên không bao giờ thấy màn "Nhận ngay" → lỡ quà.
        .fullScreenCover(item: $chucMung) { q in
            ChucMungHangView(qua: q) {
                _ = await ChucMungHang.nhan(q)
                chucMung = nil
                // Quà kế tiếp (hạng xong tới Top) — đợi màn cũ đóng hẳn rồi mới mở
                if !quaConLai.isEmpty {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    // 04/12/2026: trong 0,5s chờ, kiemTraQua (quay lại app/đăng nhập) có thể đã lấy hết quà → removeFirst trên
                    // mảng rỗng làm VĂNG app. Kiểm lại sau khi chờ.
                    if chucMung == nil, !quaConLai.isEmpty { chucMung = quaConLai.removeFirst() }
                } else {
                    // Hết quà đầu tháng → tới màn chúc mừng sinh nhật (nếu có).
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    await kiemTraQua()
                }
            }
            .id(q.id) // mỗi quà 1 màn mới — không mang trạng thái "đang nhận" của màn trước
        }
        .fullScreenCover(item: $sinhNhat) { v in
            ChucMungSinhNhatView(voucher: v) {
                ChucMungSinhNhat.danhDauDaXem()
                sinhNhat = nil
            }
        }
    }

    @State private var chucMung: QuaChucMung?
    @State private var quaConLai: [QuaChucMung] = []
    @State private var sinhNhat: VoucherCuaToi?
    @State private var liXi: LiXiTetInfo?
    @State private var liXiXemThu = false
    @State private var loiLiXi: String?

    /// Dữ liệu mẫu cho nút xem thử (bản dev) — bản thật lấy hết từ máy chủ.
    private static let liXiMau = LiXiTetVoucher(nhan: "Voucher", soTien: "20.000đ", dieuKien: "Cho đơn từ 50.000đ", hanDung: "Dùng đến hết 28/02")

    /// Khách chạm phong bì ở màn tự mở. nil = lỗi → màn tự đóng, báo lý do.
    private func moBaoLiXi(_ i: Int) async -> LiXiTetResult? {
        if liXiXemThu {
            try? await Task.sleep(nanoseconds: 900_000_000)
            return LiXiTetResult(soXu: 0, loiChuc: "An khang thịnh vượng", viTri: 0, cacBao: [20_000], voucher: Self.liXiMau)
        }
        let res = await APIClient.shared.nhanLiXiTet(viTri: i)
        if res.isSuccess, let d = res.data {
            NotificationCenter.default.post(name: .liXiTetDaNhan, object: nil)
            return d
        }
        let ly = res.message ?? ""
        Task { try? await Task.sleep(nanoseconds: 600_000_000); loiLiXi = ly } // đợi màn lì xì đóng hẳn
        return nil
    }

    private func dongLiXi() {
        liXi = nil
        liXiXemThu = false
        // Tới màn kế tiếp nếu có (sinh nhật, quà đầu tháng).
        Task { try? await Task.sleep(nanoseconds: 500_000_000); await kiemTraQua() }
    }

    /// Gọi lúc mở app, mỗi lần quay lại từ nền và khi vừa đăng nhập. Đang hiện màn quà thì thôi.
    private func kiemTraQua() async {
        guard isLoggedIn, chucMung == nil, liXi == nil, batBuocCapNhat == nil else { return }
        // Lì xì Tết trước hết (27/12/2026) — chờ màn chào dịp lễ đóng, đóng xong hàm này được gọi lại.
        if sinhNhat == nil, seasonalSplash == nil, let lx = await LiXiTetTuMo.kiemTra(),
           chucMung == nil, liXi == nil, sinhNhat == nil, seasonalSplash == nil, batBuocCapNhat == nil {
            LiXiTetTuMo.danhDauDaHoi()
            liXi = lx
            return
        }
        guard liXi == nil else { return }
        // Màn chúc mừng sinh nhật (11/11/2026) — nhường màn quà đầu tháng nếu đang có.
        if sinhNhat == nil, seasonalSplash == nil, let v = await ChucMungSinhNhat.kiemTra(), chucMung == nil, liXi == nil, seasonalSplash == nil {
            sinhNhat = v
            return
        }
        guard let vi = await APIClient.shared.getVi() else { return }
        guard chucMung == nil, liXi == nil else { return }
        quaConLai = ChucMungHang.quaCho(vi)
        if !quaConLai.isEmpty { chucMung = quaConLai.removeFirst() }
    }

    /// Lỗi mạng/server → fetchPolicy trả nil → giữ nguyên trạng thái hiện tại (fail-open).
    private func kiemTraPhienBan() async {
        guard let policy = await VersionGate.fetchPolicy() else { return }
        batBuocCapNhat = VersionGate.isOutdated(current: VersionGate.currentVersion, minimum: policy.toiThieu) ? policy : nil
    }
}
