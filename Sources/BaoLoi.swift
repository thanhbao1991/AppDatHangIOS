import Foundation
import MetricKit

/// Tự báo lỗi về server (04/12/2026, chủ quán: "cảnh báo vào mục Cần xử lý nếu nhiều khách bị crash"). Trước đây app văng
/// không ai biết — chỉ đoán được từ log nginx (khách mở lại app liên tục), không biết văng ở đâu.
///
/// 3 nguồn, gửi ở lần mở app kế tiếp (POST /dat-hang/bao-loi, KHÔNG kèm token, không gắn tài khoản):
///  - "tat-dot-ngot": cờ `dangMo` bật khi app đang hiện (scenePhase .active), tắt khi inactive/background. Mở app mà cờ
///    còn bật = lần trước đang dùng thì mất (văng / iOS ép tắt vì treo). Vuốt tắt ở màn đa nhiệm thì app qua inactive
///    trước nên không tính nhầm.
///  - "crash"/"treo": MetricKit của Apple (stack đầy đủ, iOS gửi ở lần mở sau).
///  - "thoat": thống kê lý do thoát theo ngày của MetricKit (văng, quá RAM, bị tắt khi chạy nền…) — để biết vì sao app
///    hay bị mở lại từ đầu sau khi khách sang Zalo/app ngân hàng.
/// Server: bảng BaoLoiApps + CanhBaoCrashAppService (≥3 máy văng/1 giờ hoặc 1 máy văng liên tục → "Cần xử lý").
enum BaoLoi {
    private static let khoaDangMo = "baoLoi.dangMo"
    private static let khoaManHinh = "baoLoi.manHinh"
    private static let khoaPhienBanLucMo = "baoLoi.phienBanLucMo"
    private static let khoaHangCho = "baoLoi.hangCho"
    private static let khoaMaCaiDat = "baoLoi.maCaiDat"
    private static let toiDaHangCho = 20

    /// Máy ảo iPhone KHÔNG báo lỗi (15/12/2026). Chỉ CI GitHub chạy app trên máy ảo: UI test mở bản Release gọi API thật,
    /// mỗi bài `app.launch()` giết bản đang chạy → bị tính "tat-dot-ngot" → "Cần xử lý" báo nhầm "1 khách bị văng app liên
    /// tục" (máy x86_64, bản 1.0.21 (1)). Khách không chạy app trên máy ảo nên không mất báo lỗi thật nào.
    #if targetEnvironment(simulator)
    static let laMayAo = true
    #else
    static let laMayAo = false
    #endif

    /// Mã ngẫu nhiên riêng cho báo lỗi (KHÔNG phải thietBiId đăng nhập) — server chỉ dùng để đếm số máy.
    static let maCaiDat: String = {
        if let m = UserDefaults.standard.string(forKey: khoaMaCaiDat) { return m }
        let m = UUID().uuidString
        UserDefaults.standard.set(m, forKey: khoaMaCaiDat)
        return m
    }()

    static let phienBanHienTai: String = {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }()

    private static let heDieuHanh: String = {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "iOS \(v.majorVersion).\(v.minorVersion)" + (v.patchVersion > 0 ? ".\(v.patchVersion)" : "")
    }()

    /// Mã máy kiểu "iPhone14,5".
    private static let thietBi: String = {
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { b in
            String(decoding: b.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }()

    /// Màn đang mở — ghi kèm khi văng để biết văng ở đâu (MainTabView/LoginView cập nhật).
    static var manHinh: String {
        get { UserDefaults.standard.string(forKey: khoaManHinh) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: khoaManHinh) }
    }

    private static let hangCho = BienAnToan<[[String: String]]>(
        (UserDefaults.standard.array(forKey: khoaHangCho) as? [[String: String]]) ?? [])
    private static let dangGui = BienAnToan(false)

    /// Gọi 1 lần lúc khởi động (AppDelegate).
    static func khoiDong() {
        guard !laMayAo else { return }
        let d = UserDefaults.standard
        if d.bool(forKey: khoaDangMo) {
            them(loai: "tat-dot-ngot", manHinh: d.string(forKey: khoaManHinh),
                 phienBan: d.string(forKey: khoaPhienBanLucMo))
        }
        d.set(false, forKey: khoaDangMo)
        MXMetricManager.shared.add(NguoiNgheMetricKit.shared)
        Task.detached(priority: .utility) { await BaoLoi.gui() }
    }

    /// scenePhase đổi: true khi .active, false khi inactive/background.
    static func dangMo(_ mo: Bool) {
        let d = UserDefaults.standard
        d.set(mo, forKey: khoaDangMo)
        if mo { d.set(phienBanHienTai, forKey: khoaPhienBanLucMo) }
    }

    static func them(loai: String, manHinh: String? = nil, tomTat: String? = nil, chiTiet: String? = nil,
                     xayRa: Date? = nil, phienBan: String? = nil, heDieuHanh hdh: String? = nil) {
        var bao: [String: String] = [
            "nenTang": "iOS", "phienBan": phienBan ?? phienBanHienTai, "heDieuHanh": hdh ?? heDieuHanh,
            "thietBi": thietBi, "maCaiDat": maCaiDat, "loai": loai,
        ]
        if let manHinh, !manHinh.isEmpty { bao["manHinh"] = String(manHinh.prefix(100)) }
        if let tomTat, !tomTat.isEmpty { bao["tomTat"] = String(tomTat.prefix(400)) }
        if let chiTiet, !chiTiet.isEmpty { bao["chiTiet"] = String(chiTiet.prefix(20_000)) }
        if let xayRa { bao["xayRaLuc"] = ISO8601DateFormatter().string(from: xayRa) }
        hangCho.sua { (ds: inout [[String: String]]) -> Void in
            ds.append(bao)
            if ds.count > toiDaHangCho { ds.removeFirst(ds.count - toiDaHangCho) }
            UserDefaults.standard.set(ds, forKey: khoaHangCho)
        }
    }

    /// Gửi các báo lỗi đang chờ. Lỗi mạng / server 5xx / 429 thì giữ lại gửi lần sau; bị từ chối (4xx) thì bỏ.
    static func gui() async {
        guard !laMayAo else { return }
        let batDau = dangGui.sua { (dang: inout Bool) -> Bool in
            if dang { return false }
            dang = true
            return true
        }
        guard batDau else { return }
        defer { dangGui.value = false }

        let ds = hangCho.value
        guard !ds.isEmpty, let url = URL(string: Prefs.apiBase + "/dat-hang/bao-loi") else { return }
        var conLai: [[String: String]] = []
        for bao in ds {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.timeoutInterval = 20
            req.httpBody = try? JSONSerialization.data(withJSONObject: bao)
            do {
                let (_, resp) = try await URLSession.shared.data(for: req)
                let ma = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if ma == 429 || ma >= 500 || ma == 0 { conLai.append(bao) }
            } catch {
                conLai.append(bao)
            }
        }
        hangCho.sua { (hienTai: inout [[String: String]]) -> Void in
            let moiThem = hienTai.filter { !ds.contains($0) }
            hienTai = Array((conLai + moiThem).suffix(toiDaHangCho))
            UserDefaults.standard.set(hienTai, forKey: khoaHangCho)
        }
    }
}

/// Nhận báo cáo MetricKit (iOS gọi trên luồng nền — BaoLoi.them an toàn đa luồng).
final class NguoiNgheMetricKit: NSObject, MXMetricManagerSubscriber {
    static let shared = NguoiNgheMetricKit()

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for p in payloads {
            for c in p.crashDiagnostics ?? [] {
                let json = c.jsonRepresentation()
                BaoLoi.them(loai: "crash", tomTat: Self.tomTat(c, json),
                            chiTiet: String(data: json, encoding: .utf8), xayRa: p.timeStampEnd,
                            phienBan: c.metaData.applicationBuildVersion, heDieuHanh: c.metaData.osVersion)
            }
            for h in p.hangDiagnostics ?? [] {
                let json = h.jsonRepresentation()
                let giay = Int(h.hangDuration.converted(to: .seconds).value.rounded())
                BaoLoi.them(loai: "treo", tomTat: "Treo \(giay)s · " + (Self.khungDau(json) ?? ""),
                            chiTiet: String(data: json, encoding: .utf8), xayRa: p.timeStampEnd,
                            phienBan: h.metaData.applicationBuildVersion, heDieuHanh: h.metaData.osVersion)
            }
        }
        Task.detached(priority: .utility) { await BaoLoi.gui() }
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        for p in payloads {
            guard let thoat = p.applicationExitMetrics else { continue }
            BaoLoi.them(loai: "thoat", tomTat: Self.tomTatThoat(thoat),
                        chiTiet: String(data: thoat.jsonRepresentation(), encoding: .utf8), xayRa: p.timeStampEnd,
                        phienBan: p.latestApplicationVersion)
        }
        Task.detached(priority: .utility) { await BaoLoi.gui() }
    }

    /// "exc 1 · signal 11 · <lý do> · <ObjC exception> · khung: AppDatHangIOS+0x1a2b ← SwiftUI+0x…"
    private static func tomTat(_ c: MXCrashDiagnostic, _ json: Data) -> String {
        var phan: [String] = []
        if let t = c.exceptionType { phan.append("exc \(t)") }
        if let s = c.signal { phan.append("signal \(s)") }
        if let r = c.terminationReason, !r.isEmpty { phan.append(r) }
        if #available(iOS 17.0, *), let e = c.exceptionReason {
            phan.append("\(e.exceptionName): \(e.composedMessage)")
        }
        if let k = khungDau(json) { phan.append("khung: " + k) }
        return phan.joined(separator: " · ")
    }

    /// 6 khung đầu của luồng văng ("binary+offset") — đủ thấy văng trong code app hay trong SwiftUI/UIKit.
    private static func khungDau(_ json: Data) -> String? {
        guard let goc = try? JSONSerialization.jsonObject(with: json) as? [String: Any],
              let cay = goc["callStackTree"] as? [String: Any],
              let cacLuong = cay["callStacks"] as? [[String: Any]] else { return nil }
        let luong = cacLuong.first { ($0["threadAttributed"] as? Bool) == true } ?? cacLuong.first
        var khung = (luong?["callStackRootFrames"] as? [[String: Any]])?.first
        var ds: [String] = []
        while let k = khung, ds.count < 6 {
            let ten = k["binaryName"] as? String ?? "?"
            let lech = (k["offsetIntoBinaryTextSegment"] as? NSNumber)?.intValue ?? 0
            ds.append("\(ten)+0x\(String(lech, radix: 16))")
            khung = (k["subFrames"] as? [[String: Any]])?.first
        }
        return ds.isEmpty ? nil : ds.joined(separator: " ← ")
    }

    private static func tomTatThoat(_ m: MXAppExitMetric) -> String {
        let f = m.foregroundExitData, b = m.backgroundExitData
        return "Đang mở: thường \(f.cumulativeNormalAppExitCount), văng \(f.cumulativeBadAccessExitCount + f.cumulativeIllegalInstructionExitCount + f.cumulativeAbnormalExitCount), " +
            "quá RAM \(f.cumulativeMemoryResourceLimitExitCount), treo \(f.cumulativeAppWatchdogExitCount) · " +
            "Chạy nền: thường \(b.cumulativeNormalAppExitCount), iOS thu hồi RAM \(b.cumulativeMemoryPressureExitCount), " +
            "quá RAM \(b.cumulativeMemoryResourceLimitExitCount), văng \(b.cumulativeBadAccessExitCount + b.cumulativeIllegalInstructionExitCount + b.cumulativeAbnormalExitCount), " +
            "treo \(b.cumulativeAppWatchdogExitCount)"
    }
}
