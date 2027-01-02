import SwiftUI

/// Port từ LoginScreen.tsx (bản RN cũ). SĐT đã có mật khẩu → đăng nhập 1 bước; SĐT chưa có mật khẩu
/// (mới hoặc khách cũ do staff tạo, chưa từng dùng app) → gửi OTP (Zalo ZNS) rồi đặt mật khẩu.
private enum LoginStep { case phone, password, otpCode, otpPassword }

// Khớp OtpResendCooldownSeconds phía backend.
private let otpResendCooldown = 60
// Nhịp hỏi server "quán có báo SĐT không đúng chưa" khi khách đang chờ mã (server cho 60 lượt/phút/IP).
private let nhipHoiSdtGiay: UInt64 = 8

/// Bước nhập mã đang dở (04/12/2026). iOS hay TẮT app khi khách sang Zalo xem mã; trước đây mở lại là về bước nhập SĐT,
/// nhập lại thì gặp "đợi 60 giây" và không có chỗ nhập mã đang có — tối 03/12 có khách nhận đủ 3 tin mà bỏ cuộc. Giờ nhớ
/// SĐT + bước 10 phút: mở lại app là tự mở màn đăng nhập ở đúng ô nhập mã (MainTabView). Server cũng coi "gửi lại" khi mã
/// cũ còn dùng được là thành công (cùng mã) nên bản cũ hơn vẫn qua được.
struct OtpDangCho: Codable {
    let phone: String
    let laDangKy: Bool
    let guiLuc: Date
    /// Mã khách đã nhập ĐÚNG (31/12/2026): khách qua được ô mã rồi mà app bị tắt ở màn đặt mật khẩu (0328937832) → mở lại vào
    /// thẳng màn đặt mật khẩu nếu mã còn hạn, không bắt nhập lần nữa. nil = chưa nhập đúng.
    var maDung: String?

    private static let khoa = "otpDangCho"
    private static let hieuLuc: TimeInterval = 10 * 60

    static func luu(phone: String, laDangKy: Bool) {
        ghi(OtpDangCho(phone: phone, laDangKy: laDangKy, guiLuc: Date()))
    }

    /// Ghi thêm mã vừa nhập đúng vào bước đang dở (giữ nguyên giờ gửi). Màn đăng nhập đã đóng = không còn bước dở → bỏ qua.
    static func nhoMaDung(_ ma: String) {
        guard var p = conHieuLuc() else { return }
        p.maDung = ma
        ghi(p)
    }

    private static func ghi(_ p: OtpDangCho) {
        if let data = try? JSONEncoder().encode(p) { UserDefaults.standard.set(data, forKey: khoa) }
    }

    static func xoa() { UserDefaults.standard.removeObject(forKey: khoa) }

    /// Bước nhập mã còn dở (chưa quá 10 phút), nil nếu không có.
    static func conHieuLuc() -> OtpDangCho? {
        guard let data = UserDefaults.standard.data(forKey: khoa),
              let p = try? JSONDecoder().decode(OtpDangCho.self, from: data) else { return nil }
        guard Date().timeIntervalSince(p.guiLuc) < hieuLuc else { xoa(); return nil }
        return p
    }
}

struct LoginView: View {
    @Binding var isLoggedIn: Bool

    @State private var step: LoginStep = .phone
    @State private var phone = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var otpCode = ""
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var showNewPassword = false
    /// Đăng ký lần đầu (SĐT chưa có mật khẩu) — khác "Quên mật khẩu" cùng đi qua bước OTP. Chỉ đăng ký
    /// mới hỏi "Tên gọi" (2026-10-21), để app không hiện SĐT làm tên cho khách mới.
    @State private var laDangKy = false
    @State private var tenGoi = ""
    /// Mời bạn (02/12/2026): SĐT người mời — chỉ hỏi khi đăng ký mới, bỏ trống được.
    @State private var sdtNguoiMoi = ""
    @State private var ketQuaMoiBan: String?
    @State private var moiBanLoi = false
    /// Tài khoản đã tạo xong (OTP đã dùng) — bấm Xác nhận lần nữa chỉ gửi lại SĐT người giới thiệu.
    @State private var daTaoTaiKhoan = false
    /// Zalo hỏng cho mọi khách lúc đăng ký (26/12/2026): backend cho bỏ qua ô nhập mã — mã nằm ngầm trong otpCode.
    @State private var boQuaMa = false
    /// Chủ quán 26/12/2026: Zalo hỏng → nhập lại SĐT lần 2 thay cho mã (chống gõ nhầm số).
    @State private var sdtNhapLai = ""
    /// Bản dev (DEV_LOGIN): bấm "Đăng ký bằng SĐT" để chạy luồng thật — bản thường luôn false.
    @State private var devLuongThat = false
    @State private var loading = false
    @State private var error = ""
    @State private var resendConLai = 0
    @State private var showChinhSach = false
    /// SĐT đã xin mã và đang chờ (02/01/2027) — kể cả khi Zalo không gửi được nên vẫn đứng ở bước nhập SĐT chờ quán gọi.
    @State private var sdtChoMa = ""
    /// Máy chủ gửi khi lần "Gửi lại mã" này không có tin Zalo nào (đang chờ quán gọi đọc mã).
    @State private var thongBaoGuiLai: String?
    /// Câu server báo khi quán gọi mà số không đúng ("Bạn vui lòng kiểm tra lại SĐT …").
    @State private var baoSdtSai: String?
    @FocusState private var focusedField: String?

    private let phoneRegex = try! NSRegularExpression(pattern: "^0\\d{9}$")
    private var isPhoneValid: Bool { phoneRegex.firstMatch(in: phone, range: NSRange(phone.startIndex..., in: phone)) != nil }

    /// Số đang cần hỏi server: ở ô nhập mã, hoặc ở bước nhập SĐT sau khi đã xin mã mà chưa sửa số. Rỗng = không hỏi.
    private var sdtDangHoi: String {
        switch step {
        case .otpCode: return boQuaMa ? "" : phone
        case .phone, .password: return sdtChoMa == phone ? sdtChoMa : ""
        case .otpPassword: return ""
        }
    }

    private let resendTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            // Trước [primary, primary.opacity(0.75)] — cùng 1 màu khác độ mờ, nhìn gần như phẳng.
            Theme.primaryGradient
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 32) {
                    VStack(spacing: 8) {
                        // Ô icon kiểu TK (bo góc, nền trắng mờ) — cùng ngôn ngữ ô icon toàn app.
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 64, height: 64)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white.opacity(0.18)))
                            .padding(.bottom, 6)
                        Text(chu("Đenn Coffee"))
                            .font(.system(size: 34, weight: .bold))
                            .foregroundColor(.white)
                        Text(chu("Quán nhỏ cảm ơn to"))
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    .padding(.top, 90)

                    VStack(spacing: 14) {
                        if !error.isEmpty {
                            HStack(spacing: 8) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                Text(error).font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundColor(Theme.danger)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.danger.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }

                        switch step {
                        case .phone: phoneStep
                        case .password: passwordStep
                        case .otpCode: otpCodeStep
                        case .otpPassword: otpPasswordStep
                        }
                    }
                    .padding(24)
                    .background(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(Color(.systemBackground))
                            .shadow(color: .black.opacity(0.18), radius: 24, x: 0, y: 12)
                    )

                    // Chính sách bảo mật phải xem được TRƯỚC khi tạo tài khoản (App Store 5.1.1) —
                    // trước chỉ có trong Tài khoản > Bảo mật, tức phải đăng nhập xong mới đọc được.
                    Button { showChinhSach = true } label: {
                        Text(chu("Chính sách bảo mật"))
                            .font(.system(size: 13, weight: .semibold))
                            .underline()
                            .foregroundColor(.white.opacity(0.9))
                    }
                }
                .padding(28)
                .frame(maxWidth: 400)
                .frame(maxWidth: .infinity)
            }
        }
        .onReceive(resendTimer) { _ in
            if resendConLai > 0 { resendConLai -= 1 }
        }
        .onAppear {
            khoiPhucOtp()
            BaoLoi.manHinh = "dang-nhap:\(step)"
        }
        // Đăng nhập xong hoặc bấm đóng → không còn bước dở. App bị tắt thì không chạy tới đây → lần mở sau còn khôi phục.
        .onDisappear { OtpDangCho.xoa() }
        .onChange(of: step) { s in BaoLoi.manHinh = "dang-nhap:\(s)" }
        .task(id: sdtDangHoi) { await theoDoiSdtSai(sdtDangHoi) }
        .alert(baoSdtSai ?? "", isPresented: Binding(get: { baoSdtSai != nil }, set: { if !$0 { baoSdtSai = nil } })) {
            Button(chu("Đổi SĐT khác")) { backToPhone(); focusedField = "phone" }
            Button(chu("Đóng"), role: .cancel) {}
        }
        .alert(moiBanLoi ? chu("Người giới thiệu") : chu("Đã xác nhận người giới thiệu"), isPresented: Binding(get: { ketQuaMoiBan != nil }, set: { if !$0 { ketQuaMoiBan = nil } })) {
            // 03/12: nhập sai SĐT người giới thiệu → "Nhập lại" ngay (server nhận trong 15 phút đầu), không mất lượt mời.
            if moiBanLoi {
                Button(chu("Nhập lại")) { focusedField = "sdtNguoiMoi" }
                Button(chu("Bỏ qua"), role: .cancel) { isLoggedIn = true }
            } else {
                Button(chu("OK")) { isLoggedIn = true }
            }
        } message: {
            Text(ketQuaMoiBan ?? "")
        }
        .sheet(isPresented: $showChinhSach) {
            NavigationStack {
                ChinhSachBaoMatView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(chu("Đóng")) { showChinhSach = false }
                        }
                    }
            }
        }
    }

    // MARK: - Steps

    private var phoneStep: some View {
        VStack(spacing: 14) {
            #if DEV_LOGIN
            if !devLuongThat {
                devKhachSearch
                // 03/12/2026: bản dev cũng thử được luồng đăng ký thật (OTP, mật khẩu, SĐT người giới thiệu).
                Button(chu("Đăng ký bằng SĐT (thử luồng thật)")) { devLuongThat = true }
                    .foregroundColor(Theme.primary).fontWeight(.semibold)
            }
            #endif
            if !laBanDev || devLuongThat {
            fieldBox(icon: "phone") {
                TextField(chu("Số điện thoại Zalo"), text: $phone)
                    .keyboardType(.numberPad)
                    .textContentType(.telephoneNumber)
                    .focused($focusedField, equals: "phone")
                    .onChange(of: phone) { phone = String($0.filter(\.isNumber).prefix(10)) }
            }
            // OTP chỉ gửi qua Zalo ZNS (backend đã gỡ SMS 2026-09-29) — số không dùng Zalo sẽ không
            // bao giờ nhận được mã, nên nói rõ ngay từ bước nhập SĐT.
            // 17/11/2026: server để trống (ô nhập đã ghi "Số điện thoại Zalo") thì ẩn hẳn.
            if !NoiDung.text("otpGhiChu").isEmpty {
                Text(NoiDung.text("otpGhiChu"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            primaryButton(chu("Tiếp tục"), disabled: loading || !isPhoneValid) { Task { await continuePhone() } }
            }
        }
    }

    #if DEV_LOGIN
    private let laBanDev = true
    #else
    private let laBanDev = false
    #endif

    #if DEV_LOGIN
    @State private var devQuery = ""
    @State private var devKetQua: [APIClient.DevKhach] = []
    @State private var devSearchTask: Task<Void, Never>?

    private var devKhachSearch: some View {
        VStack(spacing: 8) {
            fieldBox(icon: "magnifyingglass") {
                TextField(chu("Tìm khách theo tên"), text: $devQuery)
                    .autocorrectionDisabled()
                    .onChange(of: devQuery) { q in
                        devSearchTask?.cancel()
                        devSearchTask = Task {
                            try? await Task.sleep(nanoseconds: 300_000_000)
                            if Task.isCancelled { return }
                            let r = await APIClient.shared.devTimKhach(q)
                            if Task.isCancelled { return }
                            devKetQua = r.data ?? []
                            if !r.isSuccess { error = r.message ?? "" }
                        }
                    }
            }
            ForEach(devKetQua) { k in
                Button {
                    phone = k.soDienThoai
                    Task { await continuePhone() }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(k.ten).fontWeight(.semibold)
                            if let tenDat = k.tenKhachDat, !tenDat.isEmpty, tenDat != k.ten {
                                Text(chu("Khách đặt: \(tenDat)")).font(.caption).foregroundColor(Theme.textMuted)
                            }
                        }
                        Spacer()
                        Text(k.soDienThoai).foregroundColor(Theme.textMuted)
                    }
                    .padding(.vertical, 6)
                }
                .disabled(loading)
                Divider()
            }
        }
    }
    #endif

    private var passwordStep: some View {
        VStack(spacing: 14) {
            fieldBox(icon: "checkmark.circle") { Text(phone) }
            fieldBox(icon: "lock") {
                Group {
                    if showPassword { TextField(chu("Mật khẩu"), text: $password) }
                    else { SecureField(chu("Mật khẩu"), text: $password) }
                }
                .focused($focusedField, equals: "password")
                Button { showPassword.toggle() } label: {
                    Image(systemName: showPassword ? "eye.slash" : "eye").foregroundColor(Theme.textMuted)
                }
            }
            primaryButton(chu("Đăng nhập"), disabled: loading || password.isEmpty) { Task { await submitPassword() } }
            // Quên mật khẩu = đi lại đúng luồng OTP → đặt mật khẩu mới như lần đăng ký đầu. Backend
            // (KhachHangAuthService.CompletePhoneVerifiedLoginAsync) thấy SĐT đã có mật khẩu + gửi kèm
            // mật khẩu mới sau OTP đúng thì đặt lại và thu hồi mọi phiên cũ.
            Button(chu("Quên mật khẩu?")) { Task { await forgotPassword() } }
                .foregroundColor(Theme.primary).fontWeight(.semibold)
                .disabled(loading)
            Button(chu("Đổi SĐT khác")) { backToPhone() }.foregroundColor(Theme.primary).fontWeight(.semibold)
        }
    }

    @ViewBuilder private var otpCodeStep: some View {
        if boQuaMa { nhapLaiSdtStep } else { otpCodeStepThuong }
    }

    /// Zalo hỏng cho mọi khách (26/12/2026): thay ô mã bằng ô nhập lại SĐT — KHÔNG hiện số đã nhập để khách gõ lại thật.
    private var nhapLaiSdtStep: some View {
        VStack(spacing: 14) {
            fieldBox(icon: "phone") {
                TextField(chu("Nhập lại số điện thoại"), text: $sdtNhapLai)
                    .keyboardType(.phonePad)
                    .focused($focusedField, equals: "sdtNhapLai")
            }
            Text(chu("Nhân viên quán sẽ gọi vào số này để xác nhận khi bạn đặt đơn."))
                .font(.footnote).foregroundColor(Theme.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            primaryButton(chu("Tiếp tục"), disabled: loading || sdtNhapLai.filter(\.isNumber).isEmpty) {
                if sdtNhapLai.filter(\.isNumber) == phone.filter(\.isNumber) {
                    error = ""
                    step = .otpPassword
                } else {
                    error = chu("Hai số điện thoại không khớp, bạn kiểm tra lại nhé.")
                }
            }
            Button(chu("Đổi SĐT khác")) { backToPhone() }.foregroundColor(Theme.primary).fontWeight(.semibold)
        }
    }

    private var otpCodeStepThuong: some View {
        VStack(spacing: 14) {
            // Mở lại app ở bước này (OtpDangCho) thì khách vẫn thấy mã gửi cho số nào.
            fieldBox(icon: "checkmark.circle") { Text(phone) }
            fieldBox(icon: "number") {
                TextField(chu("Mã xác thực (Zalo)"), text: $otpCode)
                    .keyboardType(.numberPad)
                    .focused($focusedField, equals: "otpCode")
                    .onChange(of: otpCode) { otpCode = String($0.filter(\.isNumber).prefix(6)) }
            }
            primaryButton(chu("Tiếp tục"), disabled: loading || otpCode.trimmingCharacters(in: .whitespaces).isEmpty) {
                Task { await continueOtpCode() }
            }
            Button(resendConLai > 0 ? chu("Gửi lại mã sau \(resendConLai)s") : chu("Gửi lại mã")) { Task { await resendOtp() } }
                .foregroundColor(resendConLai > 0 ? Theme.textFaint : Theme.primary)
                .fontWeight(.semibold)
                .disabled(loading || resendConLai > 0)
            Button(chu("Đổi SĐT khác")) { backToPhone() }.foregroundColor(Theme.primary).fontWeight(.semibold)
        }
    }

    private var otpPasswordStep: some View {
        VStack(spacing: 14) {
            if laDangKy {
                fieldBox(icon: "person") {
                    TextField(chu("Tên gọi của bạn"), text: $tenGoi)
                        .textContentType(.givenName)
                        .focused($focusedField, equals: "tenGoi")
                        .onChange(of: tenGoi) { if $0.count > 50 { tenGoi = String($0.prefix(50)) } }
                }
            }
            fieldBox(icon: "lock") {
                Group {
                    if showNewPassword { TextField(chu("Mật khẩu mới"), text: $newPassword) }
                    else { SecureField(chu("Mật khẩu mới"), text: $newPassword) }
                }
                .focused($focusedField, equals: "newPassword")
                Button { showNewPassword.toggle() } label: {
                    Image(systemName: showNewPassword ? "eye.slash" : "eye").foregroundColor(Theme.textMuted)
                }
            }
            fieldBox(icon: "lock") {
                Group {
                    if showNewPassword { TextField(chu("Nhập lại mật khẩu"), text: $confirmPassword) }
                    else { SecureField(chu("Nhập lại mật khẩu"), text: $confirmPassword) }
                }
                .focused($focusedField, equals: "confirmPassword")
            }
            // 03/12/2026 (chủ quán): ô SĐT người mời xuống dưới cùng, ngay trên nút Xác nhận.
            if laDangKy {
                fieldBox(icon: "person.2") {
                    TextField(NoiDung.text("moiBanNhapTieuDe"), text: $sdtNguoiMoi)
                        .keyboardType(.phonePad)
                        .focused($focusedField, equals: "sdtNguoiMoi")
                }
            }
            primaryButton(chu("Xác nhận"), disabled: loading || newPassword.isEmpty || confirmPassword.isEmpty
                          || (laDangKy && tenGoi.trimmingCharacters(in: .whitespaces).isEmpty)) {
                Task { await submitOtpPassword() }
            }
            Button(chu("Quay lại")) { step = .otpCode }.foregroundColor(Theme.primary).fontWeight(.semibold)
        }
    }

    // MARK: - Components

    @ViewBuilder
    private func fieldBox<Content: View>(icon: String, @ViewBuilder content: () -> Content) -> some View {
        let isFocused = focusedField != nil && fieldBoxFocusIcons.contains(icon)
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundColor(isFocused ? Theme.primary : Theme.textMuted).frame(width: 20)
            content()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .frame(height: 50)
        // 09/11/2026: cùng kiểu ô nhập TK toàn app — nền xám nhạt, không viền; chỉ viền màu chủ đạo khi đang gõ.
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isFocused ? Theme.primary : Color.clear, lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.15), value: isFocused)
    }

    /// fieldBox không nhận field id riêng cho border focus (khác fieldContainer AppQuanLyIOS nhận
    /// isFocused tường minh) — set rỗng vì mỗi icon chỉ dùng ở 1 field tại 1 thời điểm hiển thị nên
    /// so theo icon vẫn đúng, tránh phải sửa lại chữ ký gọi ở 4 step.
    private var fieldBoxFocusIcons: Set<String> {
        guard let focusedField else { return [] }
        switch focusedField {
        case "phone": return ["phone"]
        case "tenGoi": return ["person"]
        case "password": return ["lock"]
        case "otpCode": return ["number"]
        case "newPassword", "confirmPassword": return ["lock"]
        default: return []
        }
    }

    @ViewBuilder
    private func primaryButton(_ label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if loading { ProgressView().tint(.white) }
                else { Text(label).fontWeight(.semibold) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .foregroundColor(.white)
            .background(Theme.primaryGradient.opacity(disabled ? 0.35 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(disabled)
    }

    // MARK: - Actions

    private func resetFields() {
        password = ""; otpCode = ""; newPassword = ""; confirmPassword = ""; error = ""
        laDangKy = false; tenGoi = ""; sdtNguoiMoi = ""; daTaoTaiKhoan = false; boQuaMa = false; sdtNhapLai = ""
    }

    private func backToPhone() {
        step = .phone
        resetFields()
        OtpDangCho.xoa()
        sdtChoMa = ""
    }

    /// Hỏi server đều đặn tới khi quán báo số này không đúng → hiện câu báo ngay, khách không phải bấm gì. Đổi số / qua bước khác /
    /// đóng màn thì .task tự huỷ.
    private func theoDoiSdtSai(_ sdt: String) async {
        guard !sdt.isEmpty else { return }
        while !Task.isCancelled {
            let cau = await APIClient.shared.sdtKhongDung(sdt)
            if Task.isCancelled { return }
            if let cau {
                focusedField = nil
                error = cau
                baoSdtSai = cau
                return
            }
            try? await Task.sleep(nanoseconds: nhipHoiSdtGiay * 1_000_000_000)
        }
    }

    /// Mở lại màn đăng nhập (kể cả sau khi app bị tắt) mà còn bước nhập mã dở → vào thẳng ô nhập mã. Mã đã nhập đúng từ trước thì
    /// tự hỏi lại server: còn hạn → sang màn đặt mật khẩu, hết hạn → ở lại ô mã kèm câu báo của server.
    private func khoiPhucOtp() {
        guard step == .phone, let p = OtpDangCho.conHieuLuc() else { return }
        phone = p.phone
        laDangKy = p.laDangKy
        resendConLai = max(0, otpResendCooldown - Int(Date().timeIntervalSince(p.guiLuc)))
        step = .otpCode
        if let ma = p.maDung {
            otpCode = ma
            Task { await continueOtpCode() }
        }
    }

    private func sendOtp() async -> Bool {
        let result = await APIClient.shared.guiOtp(phone)
        thongBaoGuiLai = result.data?.thongBaoGuiLai
        sdtChoMa = phone
        if !result.isSuccess {
            error = result.message ?? chu("Không gửi được mã xác thực.")
            return false
        }
        if result.data?.boQuaMa == true, let ma = result.data?.otp, !ma.isEmpty {
            otpCode = ma
            boQuaMa = true
        }
        return true
    }

    private func continuePhone() async {
        guard isPhoneValid else { error = chu("Số điện thoại không hợp lệ."); return }
        loading = true; error = ""
        defer { loading = false }
        #if DEV_LOGIN
        // Bản ipa nội bộ của chủ quán: vào thẳng bằng SĐT, không OTP/mật khẩu (xem build-ios.yml, cờ DEV_LOGIN).
        if !devLuongThat {
            let dev = await APIClient.shared.devDangNhap(soDienThoai: phone)
            if dev.isSuccess, dev.data != nil { isLoggedIn = true } else { error = dev.message ?? chu("Đăng nhập thất bại.") }
            return
        }
        #endif
        let result = await APIClient.shared.kiemTraSdt(phone)
        guard result.isSuccess else {
            error = result.message ?? chu("Không kiểm tra được số điện thoại.")
            return
        }
        if result.data == true {
            step = .password
        } else if await sendOtp() {
            laDangKy = true
            if boQuaMa { sdtNhapLai = ""; step = .otpCode; return }
            // Đăng ký mới trước đây KHÔNG đếm ngược (Android có) → bấm "Gửi lại mã" ngay là gặp lỗi đợi 60 giây.
            resendConLai = otpResendCooldown
            OtpDangCho.luu(phone: phone, laDangKy: true)
            step = .otpCode
        }
    }

    private func submitPassword() async {
        loading = true; error = ""
        defer { loading = false }
        let result = await APIClient.shared.dangNhapMatKhau(soDienThoai: phone, matKhau: password)
        if result.isSuccess, result.data != nil {
            isLoggedIn = true
        } else {
            error = result.message ?? chu("Đăng nhập thất bại.")
        }
    }

    private func continueOtpCode() async {
        loading = true; error = ""
        defer { loading = false }
        let code = otpCode.trimmingCharacters(in: .whitespaces)
        let result = await APIClient.shared.kiemTraOtp(soDienThoai: phone, otp: code)
        // Trong lúc chờ khách bấm "Đổi SĐT khác" → bỏ kết quả của số cũ.
        guard step == .otpCode else { return }
        if result.isSuccess, result.data == true {
            OtpDangCho.nhoMaDung(code)
            // Khách cũ đã có tên trong hệ thống → điền sẵn cho tự sửa (backend chỉ trả khi mã đúng).
            if laDangKy, tenGoi.isEmpty, let goiY = await APIClient.shared.tenGoiY(soDienThoai: phone, otp: code).data {
                guard step == .otpCode else { return }
                tenGoi = goiY
            }
            guard step == .otpCode else { return }
            step = .otpPassword
        } else {
            error = result.message ?? chu("Mã xác thực không đúng hoặc đã hết hạn.")
        }
    }

    private func submitOtpPassword() async {
        guard newPassword.count >= 6 else { error = chu("Mật khẩu tối thiểu 6 ký tự."); return }
        guard newPassword == confirmPassword else { error = chu("Mật khẩu nhập lại không khớp."); return }
        loading = true; error = ""
        defer { loading = false }
        if !daTaoTaiKhoan {
            let code = otpCode.trimmingCharacters(in: .whitespaces)
            let ten = tenGoi.trimmingCharacters(in: .whitespaces)
            let result = await APIClient.shared.xacNhanOtp(soDienThoai: phone, otp: code, matKhau: newPassword,
                                                           tenHienThi: laDangKy && !ten.isEmpty ? ten : nil)
            guard result.isSuccess, result.data != nil else {
                error = result.message ?? chu("Xác nhận thất bại.")
                return
            }
            daTaoTaiKhoan = true
        }
        // 03/12/2026: ghi nhận SĐT người giới thiệu ngay sau khi tạo tài khoản (trước đây code này nằm nhầm ở
        // submitPassword nên đăng ký trên iOS không bao giờ gửi) — báo kết quả rồi mới vào app.
        let so = sdtNguoiMoi.filter(\.isNumber)
        if laDangKy, !so.isEmpty {
            let r = await APIClient.shared.nhapMoiBan(sdt: so)
            moiBanLoi = !r.isSuccess
            ketQuaMoiBan = r.message ?? (r.isSuccess ? chu("Đã ghi nhận người mời.") : chu("Chưa ghi nhận được người mời."))
            return
        }
        isLoggedIn = true
    }

    private func forgotPassword() async {
        loading = true; error = ""
        defer { loading = false }
        password = ""
        if await sendOtp() {
            resendConLai = otpResendCooldown
            OtpDangCho.luu(phone: phone, laDangKy: false)
            step = .otpCode
        }
    }

    private func resendOtp() async {
        guard resendConLai <= 0 else { return }
        loading = true; error = ""
        defer { loading = false }
        if await sendOtp() {
            if let cau = thongBaoGuiLai, !cau.isEmpty { error = cau } else { error = chu("Đã gửi lại mã xác thực.") }
            if !boQuaMa { otpCode = "" } // mã cũ còn nằm trong ô thì khách phải tự xoá mới gõ được mã mới
            resendConLai = otpResendCooldown
            OtpDangCho.luu(phone: phone, laDangKy: laDangKy)
        }
    }
}
