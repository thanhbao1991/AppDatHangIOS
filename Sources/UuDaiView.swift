import SwiftUI

extension Notification.Name {
    /// Phát sau khi điểm danh/mở hộp quà xong để MainTabView cập nhật chấm đỏ trên tab Ưu đãi.
    static let uuDaiDaThayDoi = Notification.Name("uuDaiDaThayDoi")
    /// Phát khi khách mở phong bì ở màn lì xì tự mở lúc vào app.
    static let liXiTetDaNhan = Notification.Name("liXiTetDaNhan")
    /// Dev: xem thử màn lì xì tự mở (dữ liệu mẫu, không gọi máy chủ).
    static let xemTruocLiXi = Notification.Name("xemTruocLiXi")
}

/// Port từ UuDaiScreen.tsx — vòng quay may mắn. Ngày sinh (khai báo + nhận quà sinh nhật) đã chuyển
/// sang SettingsView (mục "Thông tin cá nhân", tab Tài khoản) — đây là thông tin cá nhân, không phải
/// phần thưởng, nên không thuộc tab Ưu đãi. Thẻ sưu tập ly VÀ giới thiệu bạn bè đã XOÁ HẲN 2026-09-23
/// (backend không còn endpoint the-tem/gioi-thieu nữa — yêu cầu "app đơn giản thôi").
struct UuDaiView: View {
    var notificationBell: AnyView
    /// false khi nhúng trong UuDaiVoucherView (thanh tiêu đề do view cha vẽ).
    var showHeader: Bool = true

    // Có dữ liệu lần trước (BoNhoTam) thì hiện ngay, load() tải lại rồi thay vào (09/11/2026).
    @State private var loading = BoNhoTam.diemDanh == nil

    @State private var dangQuay = false
    @State private var ketQuaQuay: String?
    // -1 = chưa tải xong/lỗi (ẩn dòng chữ), >=0 = số lượt thật. Cập nhật lại NGAY sau mỗi lần quay
    // từ VongQuayResult.soLuotConLai (server trả kèm), không cần gọi thêm request.
    @State private var soLuotConLai = BoNhoTam.soLuotConLai ?? -1
    @State private var alertMessage: (title: String, message: String)?

    @State private var diemDanh: DiemDanhInfo? = BoNhoTam.diemDanh
    @State private var dangDiemDanh = false
    #if DEV_LOGIN
    /// Nút thử nghiệm ở menu ⚡ chung mọi tab (DevXemThu.swift) — ở đây chỉ nhận lệnh + đọc ngày đang thử.
    @ObservedObject private var dev = DevXemThu.shared
    private var thuNgay: Int { dev.thuNgay }
    #else
    private let thuNgay = 0
    #endif

    @State private var soDuXu: Double?
    @State private var nhanNapXu: String?
    @State private var showTheLe = false
    @State private var nhanMoiBan: String? = BoNhoTam.vi?.nhanMoiBan
    @State private var showMoiBan = false

    @State private var boxScale: CGFloat = 1
    @State private var boxRotation: Double = 0
    // quaMo: hộp mở (nắp bật ra + ánh sáng + xu) ngay khi chạm, giữ vài giây sau khi có kết quả rồi đóng lại.
    @State private var quaMo = false

    // Lì xì Tết (19/12/2026): nil = không phải dịp Tết / chưa tải → không hiện gì.
    @State private var liXi: LiXiTetInfo?
    @State private var dangMoLiXi = false
    @State private var liXiXemThu = false
    /// Chụp lúc mở màn: đã nhận từ trước → xem lại; nil → màn chọn phong bì.
    @State private var liXiXemLai: LiXiTetResult?

    var body: some View {
        VStack(spacing: 0) {
            if showHeader { TitleBar(title: "Ưu đãi", icon: "gift", centerTitle: true, trailing: notificationBell) }

            Group {
                if loading {
                    fullScreenLoading()
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            // Bỏ card số dư Xu + nút Nạp Xu ở tab Ưu đãi (chủ quán 2026-11-07) — Nạp Xu và số dư vẫn ở card Xu tab Tài khoản.
                            if let liXi, liXi.dangTet { LiXiTetCard(info: liXi) { moLiXi() } }
                            diemDanhCard
                            moiBanBanner // 27/12/2026 chủ quán: "Mời bạn bè" chèn giữa Điểm danh và Hộp quà
                            vongQuayCard
                        }
                        .padding(.top, 6)
                    }
                    .refreshable { await load() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
        }
        #if DEV_LOGIN
        // Lệnh từ menu ⚡ (có thể bấm ở tab khác rồi chuyển sang đây — @Published phát lại giá trị hiện tại khi màn hiện).
        .onReceive(dev.$hieuUngDiemDanh) { n in
            guard let n, let dd = diemDanh else { return }
            DispatchQueue.main.async { dev.hieuUngDiemDanh = nil }
            if n >= 7 {
                hienKetQuaDiemDanh(ngay: 7, "Nhận ngay +\(formatXu(dd.thuongNgay7)) và voucher giảm 10% từ Đenn nhé!")
            } else {
                hienKetQuaDiemDanh(ngay: n, "+\(formatXu(dd.thuongThuong)) đã vào ví.")
            }
        }
        .onReceive(dev.$liXi) { bat in
            guard bat else { return }
            DispatchQueue.main.async { dev.liXi = false }
            liXiXemThu = true
            liXi = LiXiTetInfo(dangTet: true, daNhan: false, soBao: 4)
        }
        .onReceive(dev.$moQua) { bat in
            guard bat else { return }
            DispatchQueue.main.async { dev.moQua = false }
            xemThuMoQua()
        }
        #endif
        .task { await load() }
        // Vừa nhận lì xì ở màn tự mở lúc vào app (ContentView) → thẻ ở đây chuyển sang đã nhận.
        .onReceive(NotificationCenter.default.publisher(for: .liXiTetDaNhan)) { _ in
            Task { liXi = await APIClient.shared.getLiXiTet() ?? liXi }
        }
        .fullScreenCover(isPresented: $dangMoLiXi) {
            LiXiTetMoView(soBao: max(1, liXi?.soBao ?? 4), xemLai: liXiXemLai, moBao: moBaoLiXi) { dangMoLiXi = false }
        }
        .onDisappear { luuBoNhoTam() } // giữ cả lượt quay/điểm danh vừa làm
        .navigationDestination(isPresented: $showTheLe) { TheLeXuView() }
        .navigationDestination(isPresented: $showMoiBan) { MoiBanView() }
        .popupHost { host in
            host.alert(alertMessage?.title ?? "", isPresented: Binding(get: { alertMessage != nil }, set: { if !$0 { alertMessage = nil } })) {
                Button(chu("OK")) {}
            } message: {
                Text(alertMessage?.message ?? "")
            }
        }
    }

    /// Icon Xu dùng chung — xem xuIcon(_:) trong Theme.swift.
    private func xuIcon(_ size: CGFloat) -> some View { Theme.xuIcon(size) }

    /// "Điểm danh nhận Xu" — chu kỳ 7 ngày LIÊN TIẾP, thưởng Xu THẲNG (không random như vòng quay).
    /// Bỏ lỡ 1 ngày là chuỗi reset về ngày 1 (khác vòng quay không quan tâm hôm qua) — xem
    /// GamificationService.DiemDanhNhanXuAsync ở backend.
    private var diemDanhCard: some View {
        Group {
            if let dd = diemDanh {
                cardBox {
                    // Bỏ tiêu đề "Điểm danh nhận Xu" (chủ quán thử 2026-11-07) — nút "Điểm danh nhận N Xu" dưới đã nói rõ.
                    HStack(spacing: 6) {
                        // Đang thử (bản dev): ô ngày tick tới ngày đang thử.
                        let hienThi = thuNgay > 0
                            ? DiemDanhInfo(ngayTiepTheo: thuNgay, daDiemDanhHomNay: true, thuongThuong: dd.thuongThuong, thuongNgay7: dd.thuongNgay7, voucherNgay7: dd.voucherNgay7)
                            : dd
                        ForEach(1...7, id: \.self) { day in
                            diemDanhDayBox(day: day, info: hienThi)
                        }
                    }

                    // "Đã điểm danh" là trạng thái HOÀN THÀNH (tích cực), không phải "không dùng
                    // được" — nếu dùng chung nút disable mờ xám như "hết lượt quay" thì trông như 2
                    // trạng thái giống hệt nhau (bị khoá) trong khi ý nghĩa ngược nhau hẳn.
                    if dd.daDiemDanhHomNay {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                            Text(chu("Bạn đã điểm danh hôm nay")).fontWeight(.bold)
                        }
                        .foregroundColor(Theme.success)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Theme.success.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    } else {
                        Button {
                            Task { await lamDiemDanh() }
                        } label: {
                            if dangDiemDanh {
                                ProgressView().tint(.white)
                            } else {
                                Text(chu("Điểm danh nhận \(formatXu(thuongChoDay(dd.ngayTiepTheo, dd)))")).fontWeight(.bold)
                            }
                        }
                        .buttonStyle(.gradientProminent).frame(maxWidth: .infinity)
                        .disabled(dangDiemDanh)
                    }
                }
            }
        }
    }

    private func thuongChoDay(_ day: Int, _ info: DiemDanhInfo) -> Double {
        day >= 7 ? info.thuongNgay7 : info.thuongThuong
    }

    /// Số Xu ngắn gọn cho ô ngày (không kèm chữ "Xu" — 7 ô chen chúc trên 1 hàng, đã có icon đồng
    /// xu bên dưới làm rõ đơn vị rồi).
    private func soNgan(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "."
        formatter.maximumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? "\(Int(value))"
    }

    // Style port từ card "Điểm Danh Nhận Xu" kiểu Shopee: số thưởng NẰM TRÊN icon (không phải dưới),
    // nhãn ngày nằm NGOÀI/DƯỚI khung màu (không phải trong) — ô "hôm nay" viền màu nhấn nổi bật.
    // 7 ô LUÔN cùng 1 bố cục (số + icon) — ô đã điểm danh chỉ khác bằng badge tick nhỏ đè góc + làm
    // mờ nội dung, tránh trước đây ô "Hôm nay đã xong" thay hẳn bằng 1 icon to trơ trọi, nhìn như 2
    // bộ giao diện khác nhau ghép chung 1 hàng.
    @ViewBuilder
    private func diemDanhDayBox(day: Int, info: DiemDanhInfo) -> some View {
        // Ô đại diện "hôm nay" LUÔN là ngayTiepTheo — dù đã điểm danh (ngayTiepTheo = ngày vừa nhận)
        // hay chưa (ngayTiepTheo = ngày mục tiêu sắp nhận).
        let isToday = day == info.ngayTiepTheo
        let daXong = info.daDiemDanhHomNay ? info.ngayTiepTheo : max(0, info.ngayTiepTheo - 1)
        let daXongNgayNay = day <= daXong
        let isDay7 = day == 7

        VStack(spacing: 6) {
            Group {
                if isDay7 {
                    // Ngày 7 = hình chủ quán gửi 22/11/2026 (+1.000 Xu · voucher -10% · hộp quà) — chữ VẼ SẴN trong hình,
                    // đổi mức thưởng/voucher thì phải đổi hình (Assets DiemDanhNgay7, Android drawable diem_danh_ngay7).
                    Image("DiemDanhNgay7").resizable().scaledToFill()
                        .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70)
                } else {
                    VStack(spacing: 4) {
                        Text("+\(soNgan(thuongChoDay(day, info)))")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(daXongNgayNay ? Theme.textFaint : Theme.textMuted)
                        xuIcon(24)
                    }
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .padding(.vertical, 10)
                    .background(Theme.bg)
                }
            }
            .opacity(daXongNgayNay ? 0.45 : 1)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(isToday ? Theme.primary : Color.clear, lineWidth: 2)
            )
            .overlay(alignment: .topTrailing) {
                if daXongNgayNay {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.success)
                        .background(Circle().fill(.white).padding(1))
                        .offset(x: 5, y: -5)
                }
            }

            Text(isToday ? "Hôm nay" : (isDay7 ? "Ngày 7" : "N.\(day)"))
                .font(.system(size: 10, weight: isToday ? .bold : .regular))
                .foregroundColor(isToday ? Theme.primary : Theme.textFaint)
        }
    }

    /// Thẻ "Voucher mời bạn bè": không viền, số tiền trong khung cuống vé (chủ quán 27/12/2026 — chỉ tab Ưu đãi; thẻ "Mời bạn bè"
    /// ở tab Tài khoản, SettingsView.moiBanCard, giữ kiểu viền nét đứt). Không bọc thẻ trắng, chỉ canh lề như card.
    private var moiBanBanner: some View {
        Button { showMoiBan = true } label: {
            BannerCamNoiBat(icon: "person.2.fill", tieuDe: NoiDung.text("moiBanTheVoucher"),
                            nhan: nhanMoiBan ?? (NoiDung.text("moiBanTheNhan").isEmpty ? nil : NoiDung.text("moiBanTheNhan")),
                            phu: NoiDung.text("moiBanTheTaiKhoan").isEmpty ? nil : NoiDung.text("moiBanTheTaiKhoan"),
                            nut: chu("Mời"), iconNut: "person.badge.plus", nhanVe: true)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    private var vongQuayCard: some View {
        cardBox {
            if let ketQuaQuay {
                Text("🎉 " + ketQuaQuay)
                    .font(.system(size: 16, weight: .bold)).foregroundColor(Theme.primary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 10)
                    .background(Theme.primaryTint).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            giftBoxView.frame(maxWidth: .infinity, alignment: .center)

            // Dòng trạng thái + nút ⓘ ở CUỐI dòng (chủ quán 2026-11-07, thay tiêu đề đã bỏ). ⓘ chứa câu ghi rõ Apple không tài
            // trợ chương trình quà tặng — App Store Review Guideline 5.3.2 (26/10/2026) — nên hiện ở mọi trạng thái.
            HStack(spacing: 5) {
                if dangQuay {
                    Text(chu("Đang mở..."))
                        .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.primary)
                } else if soLuotConLai == 0 {
                    Text(chu("Mời bạn quay lại vào ngày mai nhé"))
                        .font(.system(size: 12)).foregroundColor(Theme.textFaint)
                } else if soLuotConLai > 0 {
                    Text(chu("Còn \(soLuotConLai) lượt mở"))
                        .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.textMuted)
                }
                Button {
                    alertMessage = (chu("Hộp quà may mắn"), NoiDung.hopQuaTaiTro)
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.textMuted)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity, alignment: .center)

            // Công khai tỉ lệ trúng (hộp quà có yếu tố ngẫu nhiên) — bảng tỉ lệ nằm trong trang Thể lệ Xu.
            Button { showTheLe = true } label: {
                Text(chu("Tỉ lệ trúng · Thể lệ Xu"))
                    .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.primary)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    // ===== Hộp quà may mắn (thay bánh xe — yêu cầu 2026-09-24 "làm hộp quà cho đơn giản") =====

    /// Còn lượt mà chưa mở: hộp lắc liên tục gợi khách chạm (chủ quán 2026-11-07).
    private var hopQuaCho: Bool { !dangQuay && !quaMo && soLuotConLai > 0 && !loading }

    // Ảnh hộp quà do chủ quán gửi (2026-11-07): QuaDong = hộp đóng nơ đỏ, QuaMo = hộp mở nắp bật ra, ánh sáng + xu ngôi sao bay.
    // Hai ảnh cùng đáy, hộp mở phóng to hơn vì có nắp + xu bay phía trên. Giải mã sẵn ảnh (byPreparingForDisplay) — lần đầu
    // hiện ảnh chưa giải mã gây khựng ngay lúc mở.
    @State private var anhDong: UIImage?
    @State private var anhMo: UIImage?

    private func chuanBiAnhHop() {
        guard anhMo == nil else { return }
        Task.detached(priority: .userInitiated) {
            let d = await UIImage(named: "QuaDong")?.byPreparingForDisplay()
            let m = await UIImage(named: "QuaMo")?.byPreparingForDisplay()
            await MainActor.run { anhDong = d; anhMo = m }
        }
    }

    private static let dongRong: CGFloat = 168   // bề rộng ảnh hộp đóng (pt)
    private static let moRong: CGFloat = 212     // bề rộng ảnh hộp mở (pt) — lớn hơn vì có nắp + xu bay
    private static let moCao: CGFloat = 212 * 1229 / 1168 // theo tỉ lệ ảnh mở

    @ViewBuilder
    private var giftBoxView: some View {
        ZStack(alignment: .bottom) {
            // Vòng sáng vàng phía sau, sáng + nở ra khi hộp mở.
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 1, green: 0.84, blue: 0.40).opacity(quaMo ? 0.55 : 0.24), Color(red: 1, green: 0.84, blue: 0.40).opacity(0)],
                    center: .center, startRadius: 4, endRadius: 98))
                .frame(width: 204, height: 204)
                .scaleEffect(quaMo ? 1.15 : 1)
                .offset(y: -8)

            // Lắc liên tục tính theo thời gian (TimelineView) — chắc chắn không bị animation khác cắt giữa chừng.
            TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !hopQuaCho)) { tl in
                let goc: Double = hopQuaCho ? 5 * sin(tl.date.timeIntervalSinceReferenceDate * 2 * .pi * 2.2) : 0
                ZStack(alignment: .bottom) {
                    (anhDong.map { Image(uiImage: $0) } ?? Image("QuaDong")).resizable().scaledToFit()
                        .frame(width: Self.dongRong)
                        .scaleEffect(quaMo ? 1.12 : 1, anchor: .bottom)
                        .opacity(quaMo ? 0 : 1)
                    // Mở: ảnh hộp mở nảy ra từ đáy (lò xo, vọt quá rồi về) — cảm giác nắp bật tung.
                    (anhMo.map { Image(uiImage: $0) } ?? Image("QuaMo")).resizable().scaledToFit()
                        .frame(width: Self.moRong)
                        .scaleEffect(quaMo ? 1 : 0.6, anchor: .bottom)
                        .opacity(quaMo ? 1 : 0)
                }
                .frame(width: Self.moRong, height: Self.moCao, alignment: .bottom)
                .scaleEffect(boxScale, anchor: .bottom)
                .rotationEffect(.degrees(boxRotation + goc), anchor: .bottom)
            }
        }
        .frame(height: Self.moCao + 8)
        .opacity(soLuotConLai == 0 && !quaMo ? 0.55 : 1)
        .contentShape(Rectangle())
        .onTapGesture { onBoxTap() }
        .onAppear { chuanBiAnhHop() }
    }

    /// Mở hộp: ảnh hộp mở bật ra bằng lò xo; đóng lại: về hộp đóng.
    private func moHop() {
        withAnimation(.interpolatingSpring(stiffness: 170, damping: 10)) {
            boxRotation = 0
            boxScale = 1
            quaMo = true
        }
    }

    private func dongHop() {
        withAnimation(.easeInOut(duration: 0.4)) { quaMo = false }
    }

    private func onBoxTap() {
        guard !dangQuay, soLuotConLai != 0 else { return }
        // Chạm: dừng lắc (spin() đặt dangQuay) và MỞ NGAY — không đợi server mới mở, đỡ cảm giác trễ. Kết quả (dòng 🎉)
        // hiện khi server trả; lỗi thì đóng hộp lại và báo alert.
        moHop()
        Task {
            await spin()
            if ketQuaQuay != nil {
                try? await Task.sleep(nanoseconds: 2_800_000_000)
            }
            dongHop()
        }
    }

    #if DEV_LOGIN
    private func xemThuMoQua() {
        guard !dangQuay, !quaMo else { return }
        dangQuay = true
        ketQuaQuay = nil
        moHop()
        Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            dangQuay = false
            ketQuaQuay = "Xem thử: bạn nhận +500 Xu"
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            dongHop()
        }
    }
    #endif

    /// Đã nhận → mở lại màn phong bì ở trạng thái lật hết (xem lại cho minh bạch).
    private var liXiDaMo: LiXiTetResult? {
        guard let liXi, liXi.daNhan, let ds = liXi.cacBao else { return nil }
        return LiXiTetResult(soXu: liXi.soXu ?? 0, loiChuc: chu("Chúc mừng năm mới"), viTri: liXi.viTri, cacBao: ds, voucher: liXi.voucher)
    }

    private func moLiXi() {
        liXiXemLai = liXiDaMo
        var t = Transaction(); t.disablesAnimations = true
        withTransaction(t) { dangMoLiXi = true }
    }

    /// Màn phong bì gọi khi khách chạm phong bì i. nil = lỗi → màn tự đóng, ở đây báo lý do.
    private func moBaoLiXi(_ i: Int) async -> LiXiTetResult? {
        if liXiXemThu {
            try? await Task.sleep(nanoseconds: 900_000_000)
            liXiXemThu = false
            var ds: [Double] = [15_000, 20_000, 25_000].shuffled()
            ds.insert(10_000, at: min(i, ds.count))
            liXi = LiXiTetInfo(dangTet: true, daNhan: true, soXu: 10_000, soBao: 4, viTri: i, cacBao: ds)
            return LiXiTetResult(soXu: 10_000, loiChuc: "An khang thịnh vượng", viTri: i, cacBao: ds)
        }
        let res = await APIClient.shared.nhanLiXiTet(viTri: i)
        if res.isSuccess, let d = res.data {
            liXi = LiXiTetInfo(dangTet: true, daNhan: true, voucher: d.voucher, soXu: d.soXu, soBao: liXi?.soBao, viTri: d.viTri, cacBao: d.cacBao)
            soDuXu = await APIClient.shared.getVi()?.soDu ?? soDuXu
            return d
        }
        liXi = await APIClient.shared.getLiXiTet() ?? liXi
        alertMessage = (chu("Chưa mở được lì xì"), res.message ?? "")
        return nil
    }

    private func load() async {
        async let liXiKq = APIClient.shared.getLiXiTet()
        async let quay = APIClient.shared.getVongQuayInfo()
        async let diemDanhKq = APIClient.shared.getDiemDanhInfo()
        async let viKq = APIClient.shared.getVi()
        let quayKq = await quay
        let ddKq = await diemDanhKq
        // Lỗi mạng thì giữ số cũ, không xoá về rỗng.
        if let quayKq { soLuotConLai = quayKq.soLuotConLai }
        if let ddKq { diemDanh = ddKq }
        if !liXiXemThu, let lx = await liXiKq { liXi = lx }
        // Tab này không còn hiện số dư Xu (bỏ 07/11) → không bắt khách chờ /vi (chậm nhất) mới hết vòng xoay.
        loading = false
        luuBoNhoTam()
        if let vi = await viKq {
            soDuXu = vi.soDu
            nhanNapXu = vi.nhanNapXu
            nhanMoiBan = vi.nhanMoiBan
        }
    }

    private func luuBoNhoTam() {
        if soLuotConLai >= 0 { BoNhoTam.soLuotConLai = soLuotConLai }
        if let diemDanh { BoNhoTam.diemDanh = diemDanh }
    }

    private func spin() async {
        guard !dangQuay, soLuotConLai != 0 else { return }
        dangQuay = true
        ketQuaQuay = nil
        let res = await APIClient.shared.quayVongQuay()
        guard res.isSuccess, let data = res.data else {
            dangQuay = false
            alertMessage = (chu("Chưa mở được"), res.message ?? "")
            return
        }
        soLuotConLai = data.soLuotConLai
        if data.soTienThuong > 0 {
            soDuXu = await APIClient.shared.getVi()?.soDu ?? soDuXu
        }
        ketQuaQuay = data.label
        dangQuay = false
        NotificationCenter.default.post(name: .uuDaiDaThayDoi, object: nil)
    }

    /// Ngày 1–6: không báo gì (chủ quán 10/11: giữ như cũ, ô ngày tick là đủ); ngày 7: popup (có voucher cần đọc).
    private func hienKetQuaDiemDanh(ngay: Int, _ m: String) {
        if ngay >= 7 { alertMessage = (chu("Hoàn thành 7 ngày điểm danh"), m) }
    }

    private func lamDiemDanh() async {
        dangDiemDanh = true
        defer { dangDiemDanh = false }
        let res = await APIClient.shared.diemDanh()
        if res.isSuccess {
            diemDanh = await APIClient.shared.getDiemDanhInfo() ?? diemDanh
            soDuXu = await APIClient.shared.getVi()?.soDu ?? soDuXu
            NotificationCenter.default.post(name: .uuDaiDaThayDoi, object: nil)
            // 10/11/2026: chúc mừng sau khi bấm — câu chữ từ server (ngày 7 kèm voucher "7 Ngày Chăm Chỉ").
            if let m = res.message, !m.isEmpty { hienKetQuaDiemDanh(ngay: res.data?.ngay ?? 0, m) }
        } else {
            alertMessage = (chu("Chưa điểm danh được"), res.message ?? "")
        }
    }
}
