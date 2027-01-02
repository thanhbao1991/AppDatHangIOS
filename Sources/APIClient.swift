import Foundation
import UIKit

/// Port 1:1 từ src/api.ts (bản RN cũ) — actor thay cho các biến module-level + Promise coalescing
/// trong JS. Bearer token tự đính kèm, tự refresh 1 lần khi gặp 401 rồi retry đúng request gốc.
actor APIClient {
    static let shared = APIClient()

    private let catalogTTL: TimeInterval = 5 * 60
    private var catalogCache: [String: (at: Date, envelope: Any)] = [:]
    // Gộp các lần gọi TRÙNG endpoint bắn gần như cùng lúc (vd tab Thực đơn và tab Giỏ hàng cùng load
    // menu/san-pham lúc mới mở app, cache 5 phút ở trên chưa kịp có gì) thành 1 network call — cùng ý
    // tưởng với refreshTask bên dưới. Trước đây không có gộp: 2 request trùng cùng bắn đi, cạnh tranh
    // luôn với nhau + với các request khác của cùng tab kia trong giới hạn kết nối đồng thời/host của
    // URLSession, khiến request "tới sau" (thường là tab vừa mở) phải XẾP HÀNG chờ request kia xong
    // mới thực sự chạy — nhìn như tab Giỏ hàng "mờ mãi" tới khi tab Thực đơn tải menu xong.
    private var inFlightCatalog: [String: Task<Any, Never>] = [:]

    /// "1.0.3 (551)" — backend ghi lên phiên khách để biết từng khách đang dùng bản nào.
    private static let appVersion: String = {
        let info = Bundle.main.infoDictionary
        let ver = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(ver) (\(build))"
    }()

    private func jsonBody<T: Encodable>(_ obj: T) -> Data {
        try! JSONEncoder().encode(obj)
    }

    private func makeRequest(_ path: String, method: String = "GET", body: Data? = nil, authorized: Bool = true) -> URLRequest {
        var req = URLRequest(url: URL(string: Prefs.apiBase + path)!)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.appVersion, forHTTPHeaderField: "X-App-Version")
        if authorized, let token = Prefs.token {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = body
        req.timeoutInterval = 15
        return req
    }

    // Gộp các refresh song song thành 1 network call — xem giải thích chi tiết trong api.ts cũ
    // (incident_multiclient_refresh_token_race_2026_09): nhiều màn hình bắn request song song lúc
    // mount, nếu mỗi request tự refresh riêng thì request thắng race lưu token mới, các request thua
    // bị BE từ chối refresh token cũ (đã tiêu) → xoá sạch luôn token mới vừa refresh thành công.
    private var refreshTask: Task<KetQuaLamMoi, Never>?

    /// Kết quả xin token mới. `tuChoi` = máy chủ TRẢ LỜI dứt khoát refresh token không còn hiệu lực (thu hồi/hết hạn/
    /// đăng xuất ở máy khác) → đăng xuất thật. `loi(status)` = không tới được máy chủ (-1) hoặc máy chủ bận/lỗi (5xx,
    /// 429…) → GIỮ phiên, lượt gọi sau tự xin lại (09/12/2026 — trước đây cũng đăng xuất, bắt OTP lại: 4 lần/30 ngày).
    private enum KetQuaLamMoi {
        case moi(String)
        case tuChoi
        case loi(Int)
    }

    // 19/11/2026 (rà API chậm): lúc mở app 5 màn cùng gọi /vi (22% lượt /vi là trùng cùng giây), điểm danh/vòng quay/sinh
    // nhật cũng vậy → GET cùng URL + cùng token đang chạy thì dùng chung 1 request (kết quả "mới tại lúc này" như nhau).
    private var getDangChay: [String: Task<(data: Data?, status: Int), Never>] = [:]

    private func send(_ req: URLRequest, allowRefresh: Bool = true) async -> (data: Data?, status: Int) {
        guard allowRefresh, req.httpMethod == "GET", let url = req.url?.absoluteString else {
            return await sendThat(req, allowRefresh: allowRefresh)
        }
        let khoa = url + "|" + (req.value(forHTTPHeaderField: "Authorization") ?? "")
        if let dangChay = getDangChay[khoa] { return await dangChay.value }
        let task = Task { await self.sendThat(req, allowRefresh: true) }
        getDangChay[khoa] = task
        let kq = await task.value
        getDangChay[khoa] = nil
        return kq
    }

    private func sendThat(_ req: URLRequest, allowRefresh: Bool) async -> (data: Data?, status: Int) {
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if status == 401, allowRefresh, req.value(forHTTPHeaderField: "Authorization") != nil {
                let usedToken = req.value(forHTTPHeaderField: "Authorization")?.replacingOccurrences(of: "Bearer ", with: "")
                switch await refreshTokenCoalesced(previousToken: usedToken) {
                case .moi(let newToken):
                    var retried = req
                    retried.setValue("Bearer \(newToken)", forHTTPHeaderField: "Authorization")
                    return await send(retried, allowRefresh: false)
                case .loi(let s):
                    // Rớt mạng/máy chủ bận lúc xin token mới: GIỮ phiên, báo như lỗi mạng thường. Lượt sau xin lại được —
                    // máy chủ cho dùng lại token cũ 2 phút nếu lượt này đã đổi mà câu trả lời không về tới máy.
                    return (nil, s)
                case .tuChoi:
                    break
                }
                // 04/12/2026: xoá phiên + báo giao diện TRÊN LUỒNG CHÍNH — trước đây chạy ngay trong actor (luồng nền):
                // KhachHangSession @Published + UINavigationBar.appearance + @State ContentView bị đổi từ luồng nền → dễ văng.
                await MainActor.run {
                    Prefs.clear()
                    NotificationCenter.default.post(name: .sessionExpired, object: nil)
                }
                catalogCache.removeAll()
                return (nil, 401)
            }
            return (data, status)
        } catch {
            return (nil, -1)
        }
    }

    private func refreshTokenCoalesced(previousToken: String?) async -> KetQuaLamMoi {
        if let current = Prefs.token, !current.isEmpty, current != previousToken { return .moi(current) }
        if let existing = refreshTask { return await existing.value }
        guard let rt = Prefs.refreshToken else { return .tuChoi }
        let task = Task<KetQuaLamMoi, Never> { await self.doRefresh(rt) }
        refreshTask = task
        let result = await task.value
        refreshTask = nil
        return result
    }

    private func doRefresh(_ refreshToken: String) async -> KetQuaLamMoi {
        let req = makeRequest(
            "/khachhang-auth/refresh", method: "POST",
            body: jsonBody(RefreshRequest(refreshToken: refreshToken, thietBi: await deviceName(), nenTang: "iOS", thietBiId: Prefs.thietBiId)),
            authorized: false
        )
        let (data, status) = await send(req, allowRefresh: false)
        // Máy chủ trả lời dứt khoát (KhachHangAuthController.Refresh: 401 khi token thu hồi/hết hạn/sai; 400 = yêu cầu hỏng).
        if status == 401 || status == 400 { return .tuChoi }
        // Không tới được máy chủ, máy chủ bận/lỗi, hay trang lạ (Wi-Fi bắt đăng nhập trả HTML 200) → chưa biết token
        // còn hay không → giữ phiên.
        guard status == 200, let data,
              let env = try? JSONDecoder().decode(ApiEnvelope<KhachHangLoginResponse>.self, from: data) else {
            return .loi(status == 200 || status <= 0 ? -1 : status)
        }
        guard env.isSuccess, let resp = env.data,
              let token = resp.token, let rt = resp.refreshToken, let ten = resp.tenKhachHang else { return .tuChoi }
        Prefs.saveSession(token: token, refreshToken: rt, khachHangId: resp.khachHangId, tenKhachHang: ten, avatarUrl: resp.avatarUrl)
        return .moi(token)
    }

    // UIDevice thuộc MainActor — đọc từ actor này phải qua MainActor (Swift 6 coi đọc thẳng là lỗi).
    private func deviceName() async -> String { await MainActor.run { UIDevice.current.name } }

    /// Envelope chuẩn — mọi lỗi mạng/HTTP đều gói lại thành cùng shape để UI chỉ cần đọc 1 chỗ,
    /// khớp hành vi request() bên bản RN cũ (không throw ra ngoài).
    private func decode<T: Decodable>(_ path: String, method: String = "GET", body: Data? = nil, authorized: Bool = true, onRawData: ((Data) -> Void)? = nil) async -> ApiEnvelope<T> {
        let req = makeRequest(path, method: method, body: body, authorized: authorized)
        let (data, status) = await send(req)

        if status == 401 {
            // Request chưa đăng nhập (vd dev login máy chưa được phép): giữ nguyên lý do backend trả về.
            if !authorized, let data, let env = try? JSONDecoder().decode(ApiEnvelope<T>.self, from: data) { return env }
            return ApiEnvelope(isSuccess: false, message: chu("Phiên đăng nhập đã hết hạn, vui lòng đăng nhập lại."), data: nil, warnings: nil)
        }
        if let data, let env = try? JSONDecoder().decode(ApiEnvelope<T>.self, from: data) {
            onRawData?(data)
            return env
        }
        if status >= 500 {
            return ApiEnvelope(isSuccess: false, message: chu("Server đang gặp sự cố, vui lòng thử lại sau ít phút."), data: nil, warnings: nil)
        }
        if status == 429 {
            return ApiEnvelope(isSuccess: false, message: chu("Bạn thao tác hơi nhanh, vui lòng chờ một chút rồi thử lại."), data: nil, warnings: nil)
        }
        if status == 403 {
            return ApiEnvelope(isSuccess: false, message: chu("Bạn không có quyền thực hiện thao tác này."), data: nil, warnings: nil)
        }
        if status == -1 {
            return ApiEnvelope(isSuccess: false, message: chu("Không kết nối được server."), data: nil, warnings: nil)
        }
        return ApiEnvelope(isSuccess: false, message: chu("Không đọc được phản hồi từ server."), data: nil, warnings: nil)
    }

    // ===== Đăng nhập khách =====

    struct SdtBody: Encodable { let soDienThoai: String }
    func kiemTraSdt(_ soDienThoai: String) async -> ApiEnvelope<Bool> {
        await decode("/khachhang-auth/kiem-tra-sdt", method: "POST", body: jsonBody(SdtBody(soDienThoai: soDienThoai)), authorized: false)
    }

    func dangNhapMatKhau(soDienThoai: String, matKhau: String) async -> ApiEnvelope<KhachHangLoginResponse> {
        let body = LoginRequest(soDienThoai: soDienThoai, matKhau: matKhau, thietBi: await deviceName(), nenTang: "iOS", thietBiId: Prefs.thietBiId)
        let result: ApiEnvelope<KhachHangLoginResponse> = await decode("/khachhang-auth/dang-nhap", method: "POST", body: jsonBody(body), authorized: false)
        if result.isSuccess, let d = result.data, let token = d.token, let rt = d.refreshToken, let ten = d.tenKhachHang {
            Prefs.saveSession(token: token, refreshToken: rt, khachHangId: d.khachHangId, tenKhachHang: ten, avatarUrl: d.avatarUrl)
            if let pushToken = await AppDelegate.deviceTokenHex { await registerPushToken(pushToken) }
        }
        return result
    }

    #if DEV_LOGIN
    // Chỉ biên dịch vào bản ipa sideload nội bộ (CI đặt cờ DEV_LOGIN); bản App Store KHÔNG có đoạn này.
    private struct DevLoginRequest: Encodable { let soDienThoai: String; let key: String; let thietBi: String?; let nenTang: String?; let thietBiId: String? }
    private struct DevLoginKeyFile: Decodable { let key: String }

    struct DevKhach: Decodable, Identifiable { let ten: String; let tenKhachDat: String?; let soDienThoai: String; var id: String { soDienThoai } }
    // thietBiId: backend chỉ cho máy nằm trong DevLogin:ThietBiIds (bản dev có lên TestFlight).
    private struct DevTimKhachRequest: Encodable { let key: String; let tuKhoa: String; let thietBiId: String }

    private func devKey() -> String? {
        guard let url = Bundle.main.url(forResource: "DevLogin.local", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let k = try? JSONDecoder().decode(DevLoginKeyFile.self, from: data) else { return nil }
        return k.key
    }

    func devTimKhach(_ tuKhoa: String) async -> ApiEnvelope<[DevKhach]> {
        guard let key = devKey() else {
            return ApiEnvelope(isSuccess: false, message: "Thiếu DevLogin.local.json trong bản build.", data: nil, warnings: nil)
        }
        return await decode("/khachhang-auth/dev-tim-khach", method: "POST", body: jsonBody(DevTimKhachRequest(key: key, tuKhoa: tuKhoa, thietBiId: Prefs.thietBiId)), authorized: false)
    }

    func devDangNhap(soDienThoai: String) async -> ApiEnvelope<KhachHangLoginResponse> {
        guard let key = devKey() else {
            return ApiEnvelope(isSuccess: false, message: "Thiếu DevLogin.local.json trong bản build.", data: nil, warnings: nil)
        }
        let body = DevLoginRequest(soDienThoai: soDienThoai, key: key, thietBi: await deviceName(), nenTang: "iOS", thietBiId: Prefs.thietBiId)
        let result: ApiEnvelope<KhachHangLoginResponse> = await decode("/khachhang-auth/dev-dang-nhap", method: "POST", body: jsonBody(body), authorized: false)
        if result.isSuccess, let d = result.data, let token = d.token, let rt = d.refreshToken, let ten = d.tenKhachHang {
            Prefs.saveSession(token: token, refreshToken: rt, khachHangId: d.khachHangId, tenKhachHang: ten, avatarUrl: d.avatarUrl)
            if let pushToken = await AppDelegate.deviceTokenHex { await registerPushToken(pushToken) }
        }
        return result
    }
    #endif

    // thongBaoGuiLai (02/01/2027): mã đang chờ quán gọi đọc, "Gửi lại mã" không gửi tin nào → hiện câu này. nil = như cũ.
    struct OtpResponse: Decodable { let moPhong: Bool?; let otp: String?; let boQuaMa: Bool?; let thongBaoGuiLai: String? }
    // hoTroBoQuaMa (26/12/2026): Zalo hỏng cho mọi khách + SĐT mới → backend trả boQuaMa = true, app sang thẳng bước đặt mật khẩu.
    struct GuiOtpBody: Encodable { let soDienThoai: String; let hoTroBoQuaMa: Bool }
    func guiOtp(_ soDienThoai: String) async -> ApiEnvelope<OtpResponse> {
        await decode("/khachhang-auth/gui-otp", method: "POST", body: jsonBody(GuiOtpBody(soDienThoai: soDienThoai, hoTroBoQuaMa: true)), authorized: false)
    }

    struct SdtChoMaBody: Encodable { let soDienThoai: String }
    /// Quán gọi đọc mã mà số không đúng → bấm "SĐT không đúng" ở AppQuanLy (02/01/2027). Trả câu báo của server, nil = chưa / lỗi mạng
    /// (máy chủ cũ chưa có API này cũng rơi vào nil).
    func sdtKhongDung(_ soDienThoai: String) async -> String? {
        let r: ApiEnvelope<String> = await decode("/khachhang-auth/sdt-khong-dung", method: "POST", body: jsonBody(SdtChoMaBody(soDienThoai: soDienThoai)), authorized: false)
        guard r.isSuccess, let cau = r.data, !cau.isEmpty else { return nil }
        return cau
    }

    struct KiemTraOtpBody: Encodable { let soDienThoai: String; let otp: String }
    func kiemTraOtp(soDienThoai: String, otp: String) async -> ApiEnvelope<Bool> {
        await decode("/khachhang-auth/kiem-tra-otp", method: "POST", body: jsonBody(KiemTraOtpBody(soDienThoai: soDienThoai, otp: otp)), authorized: false)
    }

    /// Tên điền sẵn ô "Tên gọi" khi đăng ký — backend chỉ trả khi mã OTP đúng, rỗng nếu không có gì gợi ý.
    func tenGoiY(soDienThoai: String, otp: String) async -> ApiEnvelope<String> {
        await decode("/khachhang-auth/ten-goi-y", method: "POST", body: jsonBody(KiemTraOtpBody(soDienThoai: soDienThoai, otp: otp)), authorized: false)
    }

    func xacNhanOtp(soDienThoai: String, otp: String, matKhau: String, tenHienThi: String? = nil) async -> ApiEnvelope<KhachHangLoginResponse> {
        let body = OtpConfirmRequest(soDienThoai: soDienThoai, otp: otp, matKhau: matKhau, tenHienThi: tenHienThi, thietBi: await deviceName(), nenTang: "iOS", thietBiId: Prefs.thietBiId)
        let result: ApiEnvelope<KhachHangLoginResponse> = await decode("/khachhang-auth/xac-nhan-otp", method: "POST", body: jsonBody(body), authorized: false)
        if result.isSuccess, let d = result.data, let token = d.token, let rt = d.refreshToken, let ten = d.tenKhachHang {
            Prefs.saveSession(token: token, refreshToken: rt, khachHangId: d.khachHangId, tenKhachHang: ten, avatarUrl: d.avatarUrl)
            if let pushToken = await AppDelegate.deviceTokenHex { await registerPushToken(pushToken) }
        }
        return result
    }

    func logout() async {
        _ = await decode("/khachhang-auth/logout", method: "POST") as ApiEnvelope<Bool>
        Prefs.clear()
        catalogCache.removeAll()
    }

    func getSessions() async -> [PhienDangNhapKhachHang] {
        let env: ApiEnvelope<[PhienDangNhapKhachHang]> = await decode("/khachhang-auth/sessions")
        return env.isSuccess ? (env.data ?? []) : []
    }

    func revokeSession(_ id: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/khachhang-auth/sessions/\(id)", method: "DELETE")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    /// token: chuỗi hex của Data nhận từ didRegisterForRemoteNotificationsWithDeviceToken (xem
    /// DennCoffeeApp.swift) — truyền nil để gỡ đăng ký (app tắt quyền thông báo).
    func registerPushToken(_ token: String?) async {
        _ = await decode("/khachhang-auth/push-token", method: "PUT", body: jsonBody(PushTokenRequest(apnsDeviceToken: token))) as ApiEnvelope<Bool>
    }

    /// Xoá tài khoản giờ đòi 2 bước: guiOtpXoaTaiKhoan (xác minh mật khẩu, gửi OTP về SĐT) rồi mới
    /// gọi xoaTaiKhoan(matKhau:otp:) — tránh khách bị người khác cầm máy đã đăng nhập sẵn xoá hộ.
    struct MatKhauBody: Encodable { let matKhau: String }
    func guiOtpXoaTaiKhoan(matKhau: String) async -> ActionResult {
        let env: ApiEnvelope<OtpResponse> = await decode("/khachhang-auth/tai-khoan/gui-otp-xoa", method: "POST", body: jsonBody(MatKhauBody(matKhau: matKhau)))
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    struct XoaTaiKhoanBody: Encodable { let matKhau: String; let otp: String }
    func xoaTaiKhoan(matKhau: String, otp: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/khachhang-auth/tai-khoan", method: "DELETE", body: jsonBody(XoaTaiKhoanBody(matKhau: matKhau, otp: otp)))
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func doiMatKhau(matKhauCu: String, matKhauMoi: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/khachhang-auth/doi-mat-khau", method: "PUT", body: jsonBody(DoiMatKhauRequest(matKhauCu: matKhauCu, matKhauMoi: matKhauMoi)))
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func capNhatTenHienThi(_ tenHienThi: String?) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/khachhang-auth/ten-hien-thi", method: "PUT", body: jsonBody(CapNhatTenHienThiRequest(tenHienThi: tenHienThi)))
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    /// imageData đã được crop/resize nhẹ ở client (xem UIImage.resizedForMenuUpload) — server chỉ
    /// giới hạn 2MB để chặn client không tuân thủ, không tự resize lại.
    func uploadAvatar(imageData: Data, mimeType: String = "image/jpeg") async -> (url: String?, message: String?) {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"image\"; filename=\"avatar.jpg\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var req = makeRequest("/khachhang-auth/avatar", method: "POST")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let (data, _) = await send(req)
        guard let data else { return (nil, chu("Không có phản hồi từ server.")) }
        guard let env = try? JSONDecoder().decode(ApiEnvelope<String>.self, from: data) else {
            return (nil, chu("Không đọc được phản hồi từ server."))
        }
        return (env.data, env.isSuccess ? nil : (env.message ?? chu("Cập nhật ảnh thất bại.")))
    }

    // ===== Catalog (cache 5 phút RAM + cache đĩa không hạn) =====
    //
    // Cache RAM (catalogCache, 5 phút) mất sạch mỗi lần app bị kill — khách tắt mở lại app trong
    // ngày là coi như cache rỗng, MenuView phải chờ network xong mới hiện được gì (thấy "hơi chậm").
    // Ghi thêm 1 bản xuống đĩa (không hết hạn, chỉ ghi đè khi có bản mới) để lúc cold-start có ngay
    // dữ liệu CŨ hiện tạm trong lúc network thật chạy nền — xem MenuView.load().

    private lazy var diskCacheDir: URL = {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MenuCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private func diskCacheURL(for path: String) -> URL {
        diskCacheDir.appendingPathComponent(path.replacingOccurrences(of: "/", with: "_") + ".json")
    }

    private func loadDiskCache<T: Decodable>(_ path: String) -> ApiEnvelope<T>? {
        guard let data = try? Data(contentsOf: diskCacheURL(for: path)) else { return nil }
        return try? JSONDecoder().decode(ApiEnvelope<T>.self, from: data)
    }

    private func saveDiskCache(_ path: String, data: Data) {
        try? data.write(to: diskCacheURL(for: path), options: .atomic)
    }

    private func cachedDecode<T: Decodable>(_ path: String) async -> ApiEnvelope<T> {
        if let hit = catalogCache[path], Date().timeIntervalSince(hit.at) < catalogTTL,
           let env = hit.envelope as? ApiEnvelope<T> {
            return env
        }
        // Đã có request TRÙNG path đang bay tới server (do 1 lần gọi khác trước đó) — chờ chung kết
        // quả đó thay vì bắn thêm 1 request nữa. await task.value KHÔNG chặn actor (actor được nhả ra
        // ở điểm suspend), nên các path KHÁC vẫn xử lý bình thường song song.
        if let existing = inFlightCatalog[path], let env = await existing.value as? ApiEnvelope<T> {
            return env
        }
        let task = Task<Any, Never> { () -> Any in
            let env: ApiEnvelope<T> = await self.decode(path, onRawData: { raw in self.saveDiskCache(path, data: raw) })
            return env
        }
        inFlightCatalog[path] = task
        let env = await task.value as! ApiEnvelope<T>
        inFlightCatalog[path] = nil
        if env.isSuccess {
            catalogCache[path] = (Date(), env)
        }
        return env
    }

    func xoaCacheCatalog() { catalogCache.removeAll() }

    /// Bản cache đĩa cuối cùng (không quan tâm mới/cũ) — đọc thẳng, không gọi mạng. Dùng để hiện
    /// menu ngay lúc app vừa mở lại (cache RAM rỗng) trong lúc network thật chạy nền, xem MenuView.load().
    struct MenuSnapshot {
        let sanPhams: [SanPham]
        let nhoms: [NhomSanPham]
        let toppings: [Topping]
        let banChayIds: [String]
        let giaRieng: [String: Double]
    }

    func getMenuDiskSnapshot() -> MenuSnapshot? {
        guard let spEnv: ApiEnvelope<[SanPham]> = loadDiskCache("/dat-hang/menu/san-pham"),
              let sp = spEnv.data, !sp.isEmpty else { return nil }
        let nhomEnv: ApiEnvelope<[NhomSanPham]>? = loadDiskCache("/dat-hang/menu/nhom")
        let topEnv: ApiEnvelope<[Topping]>? = loadDiskCache("/dat-hang/menu/topping")
        let banChayEnv: ApiEnvelope<[String]>? = loadDiskCache("/dat-hang/menu/ban-chay")
        let giaRiengEnv: ApiEnvelope<[String: Double]>? = loadDiskCache("/dat-hang/gia-rieng")
        return MenuSnapshot(
            sanPhams: sp,
            nhoms: nhomEnv?.data ?? [],
            toppings: topEnv?.data ?? [],
            banChayIds: banChayEnv?.data ?? [],
            giaRieng: giaRiengEnv?.data ?? [:]
        )
    }

    func getSanPhamList() async -> [SanPham] {
        let env: ApiEnvelope<[SanPham]> = await cachedDecode("/dat-hang/menu/san-pham")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// Bản có kèm isSuccess/message — getSanPhamList() ở trên nuốt hẳn lỗi thành [] rỗng, không phân
    /// biệt được "thực đơn thật sự trống" với "mất mạng/server lỗi". MenuView cần phân biệt 2 trường
    /// hợp đó để hiện đúng thông báo (xem MenuView.load) — các nơi khác không cần thì cứ dùng bản cũ.
    func getSanPhamListResult() async -> ApiEnvelope<[SanPham]> {
        await cachedDecode("/dat-hang/menu/san-pham")
    }

    func getNhomSanPhamList() async -> [NhomSanPham] {
        let env: ApiEnvelope<[NhomSanPham]> = await cachedDecode("/dat-hang/menu/nhom")
        return env.isSuccess ? (env.data ?? []) : []
    }

    func getToppingList() async -> [Topping] {
        let env: ApiEnvelope<[Topping]> = await cachedDecode("/dat-hang/menu/topping")
        return env.isSuccess ? (env.data ?? []) : []
    }

    func getTenDuongList() async -> [TenDuong] {
        let env: ApiEnvelope<[TenDuong]> = await cachedDecode("/dat-hang/menu/ten-duong")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// SanPhamId theo tổng số lượng bán ra giảm dần (30 ngày gần nhất) — dùng để xếp "bán chạy"
    /// lên trước trong từng nhóm ở màn Thực đơn.
    func getBanChayIds() async -> [String] {
        let env: ApiEnvelope<[String]> = await cachedDecode("/dat-hang/menu/ban-chay")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// Dịp lễ đang trang trí hôm nay (data nil = không dịp nào). Trả cả envelope để SeasonalEvent phân
    /// biệt "không có dịp" với "lỗi mạng" (lỗi mạng thì giữ nguyên icon, không đổi qua lại vô cớ).
    /// AllowAnonymous ở Backend nên gọi được cả khi chưa đăng nhập.
    func getDipLeHienThi() async -> ApiEnvelope<DipLeHienThi> {
        await cachedDecode("/dat-hang/dip-le/hien-thi")
    }

    /// Vài ưu đãi sắp diễn ra (tab "Event" ở dải đề xuất). nil = lỗi mạng → giữ danh sách đang hiện.
    func getUuDaiSapToi() async -> UuDaiSapToi? {
        let env: ApiEnvelope<UuDaiSapToi> = await cachedDecode("/dat-hang/uu-dai-sap-toi")
        return env.isSuccess ? env.data : nil
    }

    #if DEV_LOGIN
    /// Nút xem trước dịp lễ (bản dev): lấy voucher của đúng 1 dịp bất kể ngày.
    func getDipLe(xemTruoc ma: String) async -> ApiEnvelope<DipLe?> {
        await cachedDecode("/dat-hang/dip-le?xemTruoc=\(ma)")
    }
    #endif

    /// Giá riêng của khách đang đăng nhập (KhachHangGiaBans, key sanPhamBienTheId) — feedback
    /// 2026-09-29 "áp giá riêng vào app". Server đã áp ĐÚNG giá này lúc DatMon tính tiền thật
    /// (DatHangService.DatMonAsync), gọi đây chỉ để HIỂN THỊ đúng giá trên menu/giỏ hàng, tránh
    /// khách thấy giá catalog rồi bất ngờ khi thanh toán ra số khác. Cache đĩa như mọi endpoint
    /// catalog khác (2026-09-30 dọn lại) — trước đó CỐ Ý không cache vì sợ hiện giá cũ, nhưng
    /// sanPhams/giaBan catalog cũng bị đúng rủi ro staleness y hệt mà vẫn cache đĩa bình thường:
    /// snapshot đĩa chỉ hiện tạm vài trăm ms-vài giây lúc cold-start, network thật luôn chạy nền
    /// và ghi đè ngay sau đó (xem MenuView.load) — không phải nguồn sự thật lâu dài.
    /// Món đang "Pha kèm" (giảm 3K/ly trong 3 phút) — KHÔNG cache, xem PhaKemStore. nil = lỗi mạng.
    func getPhaKem() async -> [PhaKemMon]? {
        // Đã đăng nhập thì gửi token: server bỏ món chỉ đang giảm nhờ đơn của CHÍNH khách (15/12/2026 — khách đặt 2 đơn liền
        // để đơn sau được giảm; server đã tính giá thường cho trường hợp này, gửi token để giỏ hiện đúng giá).
        let env: ApiEnvelope<[PhaKemMon]> = await decode("/dat-hang/menu/pha-kem", authorized: Prefs.isLoggedIn)
        return env.isSuccess ? (env.data ?? []) : nil
    }

    /// nil = không hỏi được server (mất mạng) — nơi gọi GIỮ giá đang có, đừng coi như khách không có giá riêng.
    func getGiaRieng() async -> [String: Double]? {
        guard Prefs.isLoggedIn else { return [:] }
        let env: ApiEnvelope<[String: Double]> = await decode("/dat-hang/gia-rieng", onRawData: { raw in self.saveDiskCache("/dat-hang/gia-rieng", data: raw) })
        return env.isSuccess ? (env.data ?? [:]) : nil
    }

    /// Câu ghi chú tự gõ của chính khách (GoiYGhiChu) — có sẵn trong bộ nhớ thì dùng luôn, không thì tải rồi giữ lại.
    /// Lỗi mạng/server cũ chưa có API → nil, màn chọn món chỉ không hiện gợi ý.
    func getGhiChuGoiY() async -> GhiChuGoiY? {
        guard Prefs.isLoggedIn else { return nil }
        if let daCo = BoNhoTam.ghiChuGoiY { return daCo }
        let env: ApiEnvelope<GhiChuGoiY> = await decode("/dat-hang/ghi-chu-goi-y")
        guard env.isSuccess, let g = env.data else { return nil }
        BoNhoTam.ghiChuGoiY = g
        return g
    }

    // ===== Đặt món =====

    func datMon(items: [DatMonItem], diaChiText: String, ghiChu: String?, soDienThoaiText: String?, deliveryLat: Double?, deliveryLong: Double?, ghimDoKhachChinh: Bool = false, clientOrderId: String?, nhanTaiQuan: Bool = false, dungVi: Bool = false, hinhThucThanhToan: String? = nil, voucherId: String? = nil, laDatLai: Bool = false, muaHo: Bool = false) async -> ApiEnvelope<DatMonResponse> {
        let body = DatMonRequest(items: items, ghiChu: ghiChu, diaChiText: diaChiText, soDienThoaiText: soDienThoaiText, deliveryLat: deliveryLat, deliveryLong: deliveryLong, ghimDoKhachChinh: ghimDoKhachChinh, clientOrderId: clientOrderId, nhanTaiQuan: nhanTaiQuan, dungVi: dungVi, hinhThucThanhToan: hinhThucThanhToan, voucherId: voucherId, laDatLai: laDatLai, muaHo: muaHo)
        return await decode("/dat-hang/dat-mon", method: "POST", body: jsonBody(body))
    }

    /// Amount đã tính sẵn + info tài khoản nhận tiền cho ThanhToanView tự vẽ QR native — xem
    /// ThanhToanInfoDto/DatHangService.GetThanhToanInfoAsync (thay hẳn WebView nhúng trang HTML cũ).
    func getThanhToanInfo(hoaDonId: String) async -> ApiEnvelope<ThanhToanInfoDto> {
        await decode("/dat-hang/thanh-toan-info/\(hoaDonId)")
    }

    /// Ảnh QR PNG do backend tự vẽ (BankQrConfig, cùng 1 nguồn với AppQuanLyIOS) — client không tự
    /// build VietQR payload để tránh lệch định dạng nếu backend đổi sau này.
    func getBillQrImage(amount: Double, addInfo: String) async -> Data? {
        let vnd = Int(amount.rounded())
        let query = "amount=\(vnd)&addInfo=\(addInfo.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")"
        let req = makeRequest("/HoaDon/bill-qr?\(query)", authorized: false)
        let (data, status) = await send(req)
        return status == 200 ? data : nil
    }

    /// Voucher khách hiện tại ĐANG đủ điều kiện dùng — không cache (điều kiện đổi ngay sau đơn đầu
    /// tiên, không muốn khách thấy voucher "còn dùng được" đã hết hạn vì cache cũ).
    func getVoucherKhaDung() async -> [Voucher] {
        let env: ApiEnvelope<[Voucher]> = await decode("/dat-hang/voucher/kha-dung")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// Sheet "Chọn voucher" — nil khi lỗi mạng/server.
    func getVoucherChon() async -> VoucherChon? {
        let env: ApiEnvelope<VoucherChon> = await decode("/dat-hang/voucher/chon")
        return env.isSuccess ? env.data : nil
    }

    /// Toàn bộ voucher của tài khoản (kể cả đã dùng) cho tab Ưu đãi.
    func getVoucherCuaToi() async -> [VoucherCuaToi] {
        let env: ApiEnvelope<[VoucherCuaToi]> = await decode("/dat-hang/voucher/cua-toi")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// Voucher hệ thống khách CHƯA đủ điều kiện dùng — tab "Sắp có" ở VoucherCuaToiView.
    func getVoucherSapCo() async -> [VoucherCuaToi] {
        let env: ApiEnvelope<[VoucherCuaToi]> = await decode("/dat-hang/voucher/sap-co")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// SanPhamId khách ĐÃ TỪNG đặt (mọi kênh bán) — CheckoutView dùng để tự kiểm tra voucher
    /// MonMoiTraiNghiem (Voucher.chiApDungKhiCoMonMoi) trước khi cho chọn.
    /// nil = lỗi mạng/server — KHÁC danh sách rỗng (khách chưa đặt món nào): rỗng thì món nào cũng là "món mới".
    func getSanPhamDaTungDat() async -> [String]? {
        let env: ApiEnvelope<[String]> = await decode("/dat-hang/voucher/san-pham-da-dat")
        return env.isSuccess ? (env.data ?? []) : nil
    }

    /// SanPhamId món không pha chế — voucher không áp dụng cho các món này (CartStore.itemsApDungVoucher).
    /// nil = lỗi mạng/server (giữ danh sách đang có).
    func getSanPhamKhongApDungVoucher() async -> [String]? {
        let env: ApiEnvelope<[String]> = await decode("/dat-hang/menu/khong-ap-dung-voucher")
        return env.isSuccess ? (env.data ?? []) : nil
    }

    /// soLuong = tổng số ly (drinks, không tính topping) trong giỏ — miễn phí ship từ 2 ly
    /// (xem ShippingFeeHelper.TinhPhiShip), tongTienDon chỉ để ghi log.
    func uocTinhShip(lat: Double, long: Double, tongTienDon: Double, soLuong: Int) async -> ApiEnvelope<UocTinhShip> {
        await decode("/dat-hang/uoc-tinh-ship", method: "POST", body: jsonBody(UocTinhShipRequest(lat: lat, long: long, tongTienDon: tongTienDon, soLuong: soLuong)))
    }

    /// Toạ độ địa chỉ tra từ dữ liệu quán (backend DiaChiToaDoService); nil = không có, rơi về Apple.
    /// Lớp tên đường + địa danh của bản đồ quán (GeoJSON thô, có ETag) — xem BanDoQuan.swift. data = nil khi
    /// không đổi (304) hoặc lỗi/mất mạng → giữ bản đã lưu máy.
    func getBanDoQuan(etag: String?) async -> (data: Data?, etag: String?) {
        var req = makeRequest("/dat-hang/ban-do")
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 30
        if let etag { req.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        guard let kq = try? await URLSession.shared.data(for: req), let http = kq.1 as? HTTPURLResponse,
              http.statusCode == 200, !kq.0.isEmpty else { return (nil, nil) }
        return (kq.0, http.value(forHTTPHeaderField: "ETag"))
    }

    func traToaDoDiaChi(_ diaChi: String) async -> ToaDoDiaChi? {
        let q = diaChi.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let env: ApiEnvelope<ToaDoDiaChi?> = await decode("/dat-hang/dia-chi/toa-do?q=\(q)")
        return env.isSuccess ? (env.data ?? nil) : nil
    }

    /// Không ra toạ độ → chỗ đưa bản đồ tới (đầu hẻm / giữa đường), KHÔNG dùng làm ghim.
    func traKhuVucDiaChi(_ diaChi: String) async -> ToaDoDiaChi? {
        let q = diaChi.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let env: ApiEnvelope<ToaDoDiaChi?> = await decode("/dat-hang/dia-chi/khu-vuc?q=\(q)")
        return env.isSuccess ? (env.data ?? nil) : nil
    }

    /// Lỗi/bị huỷ → nil (phân biệt với "chưa có đơn nào") để màn giữ danh sách cũ.
    /// coDaGiao=true: app này hiểu trạng thái "DaGiao" (04/12/2026) — thiếu cờ thì backend không gửi.
    func getDonCuaToiOpt() async -> [DonHangKhach]? {
        let env: ApiEnvelope<[DonHangKhach]> = await decode("/dat-hang/don-cua-toi?take=50&coDaGiao=true")
        return env.isSuccess ? (env.data ?? []) : nil
    }

    func getDonCuaToi() async -> [DonHangKhach] {
        let env: ApiEnvelope<[DonHangKhach]> = await decode("/dat-hang/don-cua-toi?take=50&coDaGiao=true")
        return env.isSuccess ? (env.data ?? []) : []
    }

    // ===== Địa chỉ =====

    func getDiaChiList() async -> [DiaChiKhachHang] {
        let env: ApiEnvelope<[DiaChiKhachHang]> = await decode("/dat-hang/dia-chi")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// Như getDiaChiList nhưng phân biệt "lỗi/bị huỷ" (nil) với "khách thật sự chưa có địa chỉ" ([]).
    func getDiaChiListOpt() async -> [DiaChiKhachHang]? {
        let env: ApiEnvelope<[DiaChiKhachHang]> = await decode("/dat-hang/dia-chi")
        return env.isSuccess ? (env.data ?? []) : nil
    }

    struct DiaChiBody: Encodable { let diaChi: String }

    func themDiaChi(_ diaChi: String) async -> ActionResult {
        let env: ApiEnvelope<DiaChiKhachHang> = await decode("/dat-hang/dia-chi", method: "POST", body: jsonBody(DiaChiBody(diaChi: diaChi)))
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func suaDiaChi(_ id: String, diaChi: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/dat-hang/dia-chi/\(id)", method: "PUT", body: jsonBody(DiaChiBody(diaChi: diaChi)))
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func xoaDiaChi(_ id: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/dat-hang/dia-chi/\(id)", method: "DELETE")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func datDiaChiMacDinh(_ id: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/dat-hang/dia-chi/\(id)/mac-dinh", method: "PATCH")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    // ===== Yêu thích (khách tự chọn qua nút tim ở MenuView) =====

    func themYeuThich(_ sanPhamId: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/dat-hang/yeu-thich/\(sanPhamId)", method: "POST")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func nhanThuongHang() async -> ActionResult {
        let env: ApiEnvelope<Double> = await decode("/dat-hang/thuong-hang/nhan", method: "POST")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func nhanThuongTopKhach() async -> ActionResult {
        let env: ApiEnvelope<Double> = await decode("/dat-hang/thuong-top-khach/nhan", method: "POST")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func nhanThuongTop() async -> ActionResult {
        let env: ApiEnvelope<Double> = await decode("/dat-hang/thuong-top/nhan", method: "POST")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    func xoaYeuThich(_ sanPhamId: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/dat-hang/yeu-thich/\(sanPhamId)", method: "DELETE")
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    // ===== Thông báo =====

    /// Lỗi/bị huỷ → nil để màn giữ danh sách cũ.
    func getThongBaoOpt() async -> [ThongBao]? {
        let env: ApiEnvelope<[ThongBao]> = await decode("/dat-hang/thong-bao")
        return env.isSuccess ? (env.data ?? []) : nil
    }

    func getThongBao() async -> [ThongBao] {
        let env: ApiEnvelope<[ThongBao]> = await decode("/dat-hang/thong-bao")
        return env.isSuccess ? (env.data ?? []) : []
    }

    // ===== Ví / gamification =====

    func getBangXepHang() async -> BangXepHang? {
        let env: ApiEnvelope<BangXepHang> = await decode("/dat-hang/bang-xep-hang")
        return env.isSuccess ? env.data : nil
    }

    // MARK: Mời bạn (02/12/2026) — SĐT người mời là mã mời, chỉ tài khoản app mới đăng ký nhập được.
    func getMoiBan() async -> MoiBanCuaToi? {
        let env: ApiEnvelope<MoiBanCuaToi> = await decode("/dat-hang/moi-ban")
        return env.isSuccess ? env.data : nil
    }

    struct MoiBanNhapBody: Encodable { let soDienThoai: String }
    func nhapMoiBan(sdt: String) async -> ApiEnvelope<String> {
        await decode("/dat-hang/moi-ban/nhap", method: "POST", body: jsonBody(MoiBanNhapBody(soDienThoai: sdt)))
    }

    func getVi() async -> KhachHangVi? {
        let env: ApiEnvelope<KhachHangVi> = await decode("/dat-hang/vi")
        return env.isSuccess ? env.data : nil
    }

    /// Câu chữ giải thích trong app (NoiDung.swift) — công khai, không cần đăng nhập.
    /// phienBan: bản đang lưu — server trả rỗng nếu không đổi (xem NoiDung.taiLai).
    func getNoiDung(phienBan: String? = nil) async -> [String: String]? {
        let v = phienBan.flatMap { $0.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) }.map { "&v=\($0)" } ?? ""
        let env: ApiEnvelope<[String: String]> = await decode("/dat-hang/noi-dung?nenTang=ios" + v)
        return env.isSuccess ? env.data : nil
    }

    func getNapXuInfo() async -> ApiEnvelope<NapXuInfoDto> {
        await decode("/dat-hang/nap-xu")
    }

    func getLichSuVi() async -> [ViGiaoDich] {
        let env: ApiEnvelope<[ViGiaoDich]> = await decode("/dat-hang/vi-giao-dich")
        return env.isSuccess ? (env.data ?? []) : []
    }

    func getLichSuCongNo() async -> [CongNoLichSu] {
        let env: ApiEnvelope<[CongNoLichSu]> = await decode("/dat-hang/cong-no-lich-su")
        return env.isSuccess ? (env.data ?? []) : []
    }

    /// Giờ mở/đóng cửa quán — dùng để chặn UI đặt hàng ngoài giờ + hiện banner (server vẫn chặn thật
    /// ở DatMonAsync, đây chỉ để tránh khách điền hết giỏ hàng rồi mới báo lỗi lúc bấm Đặt hàng).
    func getGioMoBan() async -> GioMoBanDto? {
        let env: ApiEnvelope<GioMoBanDto> = await decode("/dat-hang/gio-mo-ban")
        return env.isSuccess ? env.data : nil
    }

    func getSinhNhat() async -> SinhNhatInfo? {
        let env: ApiEnvelope<SinhNhatInfo> = await decode("/dat-hang/sinh-nhat")
        return env.isSuccess ? env.data : nil
    }

    func capNhatNgaySinh(_ ngaySinh: String) async -> ActionResult {
        let env: ApiEnvelope<Bool> = await decode("/dat-hang/sinh-nhat", method: "PUT", body: jsonBody(CapNhatNgaySinhRequest(ngaySinh: ngaySinh)))
        return ActionResult(success: env.isSuccess, message: env.message)
    }

    /// Đổi 2026-09-23: không còn thưởng Xu trực tiếp — quà sinh nhật giờ tặng +1 lượt quay may mắn.
    func nhanQuaSinhNhat() async -> ApiEnvelope<Bool> {
        await decode("/dat-hang/sinh-nhat/nhan-qua", method: "POST")
    }

    func quayVongQuay() async -> ApiEnvelope<VongQuayResult> {
        await decode("/dat-hang/vong-quay", method: "POST")
    }

    /// Lượt còn lại hôm nay (miễn phí + thưởng) — gọi lúc mở tab Ưu đãi.
    func getVongQuayInfo() async -> VongQuayInfo? {
        let env: ApiEnvelope<VongQuayInfo> = await decode("/dat-hang/vong-quay/thong-tin")
        return env.isSuccess ? env.data : nil
    }

    /// Danh sách ô thưởng để vẽ bánh xe quay thật — gọi 1 lần lúc load tab, không đổi giữa các lần.
    func getVongQuayMoTa() async -> [VongQuayMoTaItem]? {
        let env: ApiEnvelope<[VongQuayMoTaItem]> = await decode("/dat-hang/vong-quay/mo-ta")
        return env.isSuccess ? env.data : nil
    }

    func getDiemDanhInfo() async -> DiemDanhInfo? {
        let env: ApiEnvelope<DiemDanhInfo> = await decode("/dat-hang/diem-danh")
        return env.isSuccess ? env.data : nil
    }

    func diemDanh() async -> ApiEnvelope<DiemDanhResult> {
        await decode("/dat-hang/diem-danh", method: "POST")
    }

    /// Bộ sưu tập món của khách (31/12/2026, SuuTapView.swift).
    func getSuuTap() async -> ApiEnvelope<SuuTap> {
        await decode("/dat-hang/suu-tap")
    }

    /// Trò chơi Rót Chuẩn (27/12/2026, RotChuanView.swift): bộ ly chung hôm nay, lượt, bảng tuần.
    func getRotChuan() async -> ApiEnvelope<RCTrangThaiDto> {
        await decode("/dat-hang/tro-choi/rot-chuan")
    }

    /// Bắt đầu một ván — lượt bị trừ ngay (thoát giữa chừng không trả lại).
    func batDauRotChuan() async -> ApiEnvelope<RCBatDauDto> {
        await decode("/dat-hang/tro-choi/rot-chuan/bat-dau", method: "POST")
    }

    func ketThucRotChuan(luotId: String, diem: [Int]) async -> ApiEnvelope<RCKetThucDto> {
        await decode("/dat-hang/tro-choi/rot-chuan/ket-thuc", method: "POST", body: jsonBody(RCKetThucReq(luotId: luotId, diem: diem)))
    }

    /// Lì xì Tết (19/12/2026) — dangTet=false thì tab Ưu đãi ẩn hẳn thẻ lì xì.
    func getLiXiTet() async -> LiXiTetInfo? {
        let env: ApiEnvelope<LiXiTetInfo> = await decode("/dat-hang/li-xi-tet?coVoucher=true")
        return env.isSuccess ? env.data : nil
    }

    /// viTri = phong bì khách chạm (0-based).
    func nhanLiXiTet() async -> ApiEnvelope<LiXiTetResult> {
        await decode("/dat-hang/li-xi-tet", method: "POST", body: jsonBody(NhanLiXiTetRequest()))
    }
}
