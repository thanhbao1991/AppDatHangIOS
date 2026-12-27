#if DEV_LOGIN
import SwiftUI

/// Bản dev (10/11/2026 chủ quán: "tất cả button thử nghiệm gom vào đây, hiển thị trên tất cả tab"): menu ⚡ cạnh chuông ở
/// MỌI tab (gắn trong MainTabView.notificationBell). Trạng thái xem thử để chung ở đây cho các màn đọc.
@MainActor
final class DevXemThu: ObservableObject {
    static let shared = DevXemThu()

    /// Tab Tài khoản: thẻ Xu như ngày 1 tháng sau + chuỗi màn chúc mừng.
    @Published var xemTruocNgay1 = false
    /// Tab Ưu đãi: ngày đang thử điểm danh (0 = tắt) — ô ngày tick tới ngày này.
    @Published var thuNgay = 0
    /// Hiệu ứng điểm danh đang chờ hiện (ngày) — UuDaiView nhận rồi đặt về nil.
    @Published var hieuUngDiemDanh: Int?
    /// Lệnh "xem thử hiệu ứng mở quà" — UuDaiView nhận rồi đặt về false.
    @Published var moQua = false
    /// Lệnh "xem thử lì xì Tết" — UuDaiView hiện thẻ + màn mở bao với số Xu giả (không gọi server).
    @Published var liXi = false
    /// Chỉ để nhãn "Xem trước dịp lễ" vẽ lại (SeasonalEvent.previewOverride là static var).
    @Published var tickDipLe = 0

    /// Chọn thẳng 1 dịp để xem trước (nil = tắt xem trước).
    func chonDipLe(_ dip: SeasonalTheme?) {
        SeasonalEvent.previewOverride = dip
        Theme.applyNavBarAppearance()
        SeasonalEvent.capNhatIcon()
        tickDipLe += 1
        NotificationCenter.default.post(name: .christmasPreviewToggled, object: nil)
        Task {
            await SeasonalEvent.taiXemTruoc()
            if SeasonalEvent.previewOverride != nil {
                NotificationCenter.default.post(name: .xemTruocSplash, object: nil)
            }
        }
    }

    /// Bấm lần lượt ngày 1 → 7, sau ngày 7 thì tắt.
    func buocDiemDanh() {
        if thuNgay >= 7 { thuNgay = 0; return }
        thuNgay += 1
        hieuUngDiemDanh = thuNgay
    }
}

/// Icon ⚡ — menu các nút thử nghiệm. `moTab` chuyển sang tab cần thiết để thấy hiệu ứng.
struct DevMenuButton: View {
    @ObservedObject private var x = DevXemThu.shared
    var moTab: (AppTab) -> Void

    private var dangThu: Bool { x.xemTruocNgay1 || x.thuNgay > 0 || SeasonalEvent.previewOverride != nil }

    var body: some View {
        let _ = x.tickDipLe
        Menu {
            Button(x.xemTruocNgay1 ? "🧪 Tắt xem trước ngày 1" : "🧪 Xem trước ngày 1 tháng sau") {
                x.xemTruocNgay1.toggle()
                if x.xemTruocNgay1 { moTab(.settings) }
            }
            Menu(SeasonalEvent.previewOverride.map { "🧪 Đang xem: \($0.previewTen)" } ?? "🧪 Xem trước dịp lễ") {
                if SeasonalEvent.previewOverride != nil {
                    Button(chu("Tắt xem trước"), role: .destructive) { x.chonDipLe(nil) }
                }
                ForEach(SeasonalTheme.allCases, id: \.self) { dip in
                    Button(dip.previewTen) { x.chonDipLe(dip) }
                }
            }
            Button(chu("🧪 Xem trước chúc mừng sinh nhật")) {
                NotificationCenter.default.post(name: .xemTruocSinhNhat, object: nil)
            }
            Button(x.thuNgay == 0 ? "🧪 Thử điểm danh: ngày 1" : x.thuNgay < 7 ? "🧪 Thử điểm danh: ngày \(x.thuNgay + 1)" : "🧪 Tắt thử điểm danh") {
                x.buocDiemDanh()
                if x.thuNgay > 0 { moTab(.sanThuong) }
            }
            Button(chu("🧪 Xem thử Flash sale (99 giây)")) {
                moTab(.home)
                NotificationCenter.default.post(name: .xemThuSaleOff, object: nil)
            }
            Button(chu("🧪 Xem thử hiệu ứng mở quà")) {
                moTab(.sanThuong)
                x.moQua = true
            }
            Button(chu("🧪 Xem thử lì xì Tết (voucher, tự mở)")) {
                NotificationCenter.default.post(name: .xemTruocLiXi, object: nil)
            }
            Button(chu("🧪 Xem thử lì xì chọn phong bì (đang ẩn)")) {
                moTab(.sanThuong)
                x.liXi = true
            }
        } label: {
            Image(systemName: dangThu ? "bolt.fill" : "bolt")
                .font(.system(size: 18))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
        }
        // Chữ mục menu theo màu chủ đạo — header bọc .tint(.white) sẽ làm chữ trắng vô hình.
        .tint(Theme.primary)
        .accessibilityLabel("Xem trước")
    }
}
#endif
