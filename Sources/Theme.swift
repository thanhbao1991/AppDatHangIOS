import SwiftUI
import UIKit

extension Color {
    /// Trộn với trắng ra bản pastel đặc (không dùng opacity) — dùng làm nền card cảnh báo (vd công
    /// nợ), giống cách AppQuanLyIOS tô nền card bằng 1 màu pastel cố định thay vì border color mờ đi
    /// (opacity phụ thuộc nền phía sau, dễ ra xám/đậm khác ý muốn). Port từ HoaDonFormatting.swift
    /// bên AppQuanLyIOS (2026-09-22) để 2 app khớp phong cách card công nợ.
    func pastelBackground(_ amount: CGFloat = 0.85) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func mix(_ c: CGFloat) -> CGFloat { c + (1 - c) * amount }
        return Color(red: mix(r), green: mix(g), blue: mix(b))
    }
}

/// Port từ src/theme.ts (bản RN cũ) — xanh navy chuyên nghiệp, khớp tông AppShippingIOS/AppQuanLyIOS.
/// Từ 2026-09-16: primary/primaryDark đổi màu theo KhachHangSession.shared.hang (2026-09-16) — để
/// khách lên hạng Bạc/Vàng/Kim Cương thấy app "sang" hơn hẳn ngay khi mở app, không chỉ ở badge nhỏ
/// trong tab Tài khoản. "Thành Viên" (chưa đạt hạng) giữ nguyên đúng tông navy cũ.
enum Theme {
    /// Cặp màu (sáng, tối) từng hạng — dùng cho cả Theme.primary/primaryDark (toàn app) lẫn gradient
    /// thẻ hạng ở SettingsView (gom về đây để không lệch màu giữa 2 nơi).
    // Lịch sử đổi tông: Bạc/Kim Cương bản đầu (xám ám nâu + xanh rêu đục) bị chê "sai tông". Kim
    // Cương thử tím amethyst rồi đổi hẳn sang đen thẻ ngân hàng theo yêu cầu. 2026-09-17: sau khi
    // xem 4 hạng cạnh nhau, tinh chỉnh theo review chi tiết — giữ nguyên Kim Cương (đen/xám đen,
    // được chấm "tốt nhất") + Thành Viên (navy, "khá ổn"), CHỈ đổi Bạc (xám ghi "tối/xỉn" → xám thép
    // sáng hơn có ánh xanh) và Vàng (nâu vàng "tương phản không cao" → vàng kim/gold đậm rõ ràng
    // hơn) theo đúng mã hex được duyệt.
    static let hangColors: [String: (primary: Color, dark: Color)] = [
        // 2026-09-17 lần 2: vẫn bị chê "như solid" dù đã giãn (#0A0A0D→#45474E) — lý do: mắt người
        // RẤT kém phân biệt gradient trong dải màu tối (đặc biệt khi gradient trải theo đường CHÉO
        // trên 1 khung RỘNG/DẸT như nút/voucher, chênh lệch màu dồn theo chiều ngang nên nhìn 1 điểm
        // bất kỳ gần như không đổi). Đẩy mạnh tay: gần đen tuyền → xám trung tính rõ ràng (không pha
        // xanh, khác hẳn tông Bạc) để chênh lệch đủ lớn mắt thường thấy được.
        "Kim Cương": (hex(0x08, 0x08, 0x08), hex(0x5A, 0x5A, 0x5A)),
        "Vàng": (hex(0xB7, 0x79, 0x1F), hex(0x74, 0x42, 0x10)),
        "Bạc": (hex(0x4A, 0x55, 0x68), hex(0x2D, 0x37, 0x48)),
        "Thành Viên": (hex(0x1E, 0x4E, 0x8C), hex(0x15, 0x35, 0x5F)),
    ]
    private static func hex(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Color {
        Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
    }
    /// Dịp lễ đang diễn ra (SeasonalEvent.active) tạm thời ĐÈ màu hạng mấy ngày đó — chủ quán đồng ý
    /// đánh đổi (2026-11-05): ưu tiên không khí lễ hơn giữ nguyên màu hạng trong khoảng thời gian rất
    /// ngắn (1-3 ngày/dịp). Hết dịp tự quay lại màu hạng như cũ, không cần build lại app.
    static var primary: Color { SeasonalEvent.active?.primary ?? hangColors[KhachHangSession.shared.hang]?.primary ?? hangColors["Thành Viên"]!.primary }
    static var primaryDark: Color { SeasonalEvent.active?.primaryDark ?? hangColors[KhachHangSession.shared.hang]?.dark ?? hangColors["Thành Viên"]!.dark }
    /// Trước là hex cố định #EAF1FA (navy nhạt) — giờ tính theo primary hiện tại để lên tông tự động
    /// khi đổi hạng, xấp xỉ đúng độ nhạt của tông cũ khi hang == "Thành Viên" (opacity 0.12 trên nền trắng).
    static var primaryTint: Color { primary.opacity(0.12) }
    /// Gradient chéo sáng→tối — CÙNG công thức với card "Hạng thành viên" ở SettingsView (được khen
    /// "đẹp, không phẳng"). Dùng cho nút CTA chính + cuống voucher (VoucherTicketCard) thay vì nền
    /// đặc Theme.primary, để có cùng cảm giác "sang" ở mọi nơi nổi bật, không chỉ riêng 1 card.
    static var primaryGradient: LinearGradient {
        LinearGradient(colors: [primary, primaryDark], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static let success = Color(red: 0x2E / 255, green: 0x7D / 255, blue: 0x32 / 255)
    static let danger = Color(red: 0xC6 / 255, green: 0x28 / 255, blue: 0x28 / 255)
    static let warning = Color(red: 0xF9 / 255, green: 0xA8 / 255, blue: 0x25 / 255)
    static let textMuted = Color(red: 0x66 / 255, green: 0x66 / 255, blue: 0x66 / 255)
    static let textFaint = Color(red: 0x99 / 255, green: 0x99 / 255, blue: 0x99 / 255)
    /// Viên "Xu tặng" (nhãn nút Nạp Xu, ô gói nạp) — vàng kem dịu + chữ hổ phách (07/11/2026: vàng chói
    /// #FFD633 lệch tông với nền xám/xanh của hạng, user chê "màu hơi xấu").
    static let xuTangNen = Color(red: 1, green: 0.953, blue: 0.839)
    static let xuTangChu = Color(red: 0.706, green: 0.325, blue: 0.035)
    static let xuTangVien = Color(red: 0.961, green: 0.831, blue: 0.541)
    static let divider = Color(red: 0xEE / 255, green: 0xEE / 255, blue: 0xEE / 255)
    /// Nền xám trung tính như cũ — dịp lễ thì đổi sang tông kem ấm của dịp (SeasonalTheme.surface).
    static var bg: Color {
        SeasonalEvent.active?.surface ?? Color(red: 0xF5 / 255, green: 0xF5 / 255, blue: 0xF5 / 255)
    }


    /// Emoji dự phòng cho từng nhóm — dùng khi món chưa có ảnh thật (MenuView.productRow,
    /// CheckoutView.itemThumbnail). Gom về đây (trước ở riêng MenuView) để CheckoutView dùng chung
    /// được, không phải tách bản riêng. Chọn theo đúng nghĩa đồ uống của từng nhóm.
    static let nhomIcons: [String: String] = [
        "Ăn Vặt": "🥫",
        "Bạc Xỉu": "🥃",
        "Ca Cao": "🧉",
        "Cà Phê": "☕",
        "Đá Xay": "🍧",
        "Khác": "🥫",
        "Latte": "🍶",
        "Nước Ép": "🍊",
        "Nước Lon": "🥫",
        "Sinh Tố": "🍓",
        "Soda": "🥤",
        "Sữa Chua": "🥣",
        "Sữa Tươi": "🥛",
        "Thuốc lá": "🥫",
        "Trà": "🍃",
        "Trà Hiện Đại": "🍹",
        "Trà Sữa": "🧋",
        "Trà Truyền Thống": "🍵",
        "Yêu thích": "❤️",
    ]
    static let defaultNhomIcon = "🥤"

    /// Icon Xu dùng chung — ảnh đồng xu vàng thật (Assets.xcassets/XuIcon, khách cung cấp 2026-09-26,
    /// nền trắng gốc đã xoá thành trong suốt), thay cho bản vẽ tay bằng shape trước đó (emoji 🪙 gốc
    /// trước nữa từng bị chê "xấu", render phẳng/xỉn màu tuỳ font hệ thống). Dùng ở cả UuDaiView
    /// (banner tổng Xu, card Điểm danh) và LichSuViView (icon từng dòng giao dịch cộng Xu).
    @ViewBuilder
    static func xuIcon(_ size: CGFloat) -> some View {
        Image("XuIcon")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }

    /// Set UINavigationBar.appearance() theo Theme.primary hiện tại — tách khỏi AppDatHangIOSApp.init()
    /// để gọi lại được mỗi khi KhachHangSession đổi hạng (không chỉ lúc khởi động app). Proxy UIAppearance
    /// chỉ ăn cho bar tạo MỚI nên còn phải tự tay áp lại cho các UINavigationController ĐANG hiển thị.
    static func applyNavBarAppearance() {
        let navAppearance = UINavigationBarAppearance()
        navAppearance.configureWithOpaqueBackground()
        // UINavigationBarAppearance không nhận LinearGradient thẳng — vẽ gradient ra UIImage rồi gán
        // backgroundImage, khớp hướng chéo (topLeading→bottomTrailing) với Theme.primaryGradient dùng
        // ở nút CTA/voucher/card hạng, để nav bar không còn là 1 mảng màu đặc lệch tông với phần còn lại.
        navAppearance.backgroundImage = gradientImage(top: UIColor(primary), bottom: UIColor(primaryDark))
        // .scaleToFill — mặc định backgroundImageContentMode có thể crop ảnh vuông theo tỉ lệ thanh
        // nav bar (rộng/lùn), ép kéo giãn full để gradient trải liền mạch, không bị cắt méo.
        navAppearance.backgroundImageContentMode = .scaleToFill
        navAppearance.backgroundColor = UIColor(primary)
        navAppearance.titleTextAttributes = [.foregroundColor: UIColor.white]
        navAppearance.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        let backItemAppearance = UIBarButtonItemAppearance()
        backItemAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.white]
        navAppearance.backButtonAppearance = backItemAppearance

        UINavigationBar.appearance().standardAppearance = navAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navAppearance
        UINavigationBar.appearance().compactAppearance = navAppearance
        UINavigationBar.appearance().tintColor = .white

        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                applyNavBarAppearance(to: window.rootViewController, appearance: navAppearance)
            }
        }
    }

    /// Vẽ gradient chéo (trái trên → phải dưới, khớp Theme.primaryGradient) ra 1 UIImage nhỏ (44x44 —
    /// UINavigationBarAppearance.backgroundImage tự stretch ra full chiều rộng/cao thanh nav bar,
    /// không cần vẽ đúng kích thước thật) để gán vào backgroundImage.
    private static func gradientImage(top: UIColor, bottom: UIColor) -> UIImage {
        let size = CGSize(width: 44, height: 44)
        let renderer = UIGraphicsImageRenderer(size: size)
        return renderer.image { ctx in
            guard let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [top.cgColor, bottom.cgColor] as CFArray,
                locations: [0, 1]
            ) else { return }
            ctx.cgContext.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: size.width, y: size.height),
                options: []
            )
        }
    }

    private static func applyNavBarAppearance(to viewController: UIViewController?, appearance: UINavigationBarAppearance) {
        guard let viewController else { return }
        if let nav = viewController as? UINavigationController {
            nav.navigationBar.standardAppearance = appearance
            nav.navigationBar.scrollEdgeAppearance = appearance
            nav.navigationBar.compactAppearance = appearance
            nav.navigationBar.tintColor = .white
        }
        for child in viewController.children {
            applyNavBarAppearance(to: child, appearance: appearance)
        }
        if let presented = viewController.presentedViewController {
            applyNavBarAppearance(to: presented, appearance: appearance)
        }
    }
}

/// Thay thế .buttonStyle(.borderedProminent).tint(Theme.primary) ở MỌI nút CTA chính trong app —
/// .borderedProminent là style hệ thống, tự vẽ nền PHẲNG theo .tint(), không nhận gradient được.
/// Cố tình KHÔNG tự đặt .frame ở đây: label truyền vào (Text/ProgressView) đã tự set .frame riêng
/// ở từng call site (vd .frame(maxWidth: .infinity) hay .frame(minWidth: 120)) — giữ nguyên layout
/// cũ, style này chỉ đổi CÁCH TÔ MÀU nền.
struct GradientProminentButtonStyle: ButtonStyle {
    /// true cho hành động phá hoại (vd "Xoá món") — KHÔNG theo màu hạng, giữ đỏ cảnh báo cố định
    /// bất kể khách đang hạng gì (Kim Cương đen, Vàng gold... đỏ luôn phải là đỏ để còn cảnh báo được).
    var danger: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    private var gradient: LinearGradient {
        danger
            ? LinearGradient(colors: [Theme.danger, Theme.danger.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing)
            : Theme.primaryGradient
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(gradient)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
    }
}

extension ButtonStyle where Self == GradientProminentButtonStyle {
    /// Dùng như .buttonStyle(.gradientProminent) — khớp cú pháp .buttonStyle(.borderedProminent) cũ,
    /// đổi call site tối thiểu (chỉ bỏ .tint(Theme.primary) đi kèm, không cần đổi gì khác).
    static var gradientProminent: GradientProminentButtonStyle { GradientProminentButtonStyle() }
    static func gradientProminent(danger: Bool) -> GradientProminentButtonStyle { GradientProminentButtonStyle(danger: danger) }
}

extension View {
    /// Style card trắng bo góc dùng chung cho MỌI tab (Giỏ hàng/Đơn hàng/Ưu đãi/Tài khoản) — trước
    /// đây mỗi màn tự định nghĩa card() riêng (padding/corner/border na ná nhau nhưng không giống
    /// hệt), giờ gom 1 chỗ để khoảng cách card-với-top và card-với-card đồng bộ thật sự trên cả 4 tab
    /// thay vì "trông giống giống" do trùng hợp copy-paste.
    func cardBoxStyle() -> some View {
        // 09/11/2026: đồng bộ bộ khung TK của tab Tài khoản (TaiKhoanUI.swift) — bo 18, bóng nhẹ, không viền.
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: TK.bo, style: .continuous)
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
            )
            .padding(.horizontal)
            .padding(.vertical, 6)
    }

    /// Nền xám Theme.bg thống nhất cho List(.plain) ở mọi tab card-based — .plain tự thân nền trắng,
    /// cần lật nền hệ thống mới lộ ra Theme.bg phía dưới để card trắng nổi lên.
    func cardListBackground() -> some View {
        self
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
    }
}

/// Vòng loading toàn màn hình dùng chung mọi tab — mặc định ProgressView() màu xám hệ thống, kích
/// thước nhỏ, dễ tưởng app treo trên nền sáng (feedback 2026-09-18: "mờ lắm, cứ tưởng app bị
/// treo"). Phóng to 1.4x + tint theo Theme.primary (đổi màu theo hạng, khớp phong cách toàn app)
/// để rõ ràng là đang tải chứ không phải đứng hình.
func fullScreenLoading() -> some View {
    ProgressView()
        .scaleEffect(1.4)
        .tint(Theme.primary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
}

@ViewBuilder
func cardBox<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 10, content: content)
        .cardBoxStyle()
}

/// Card số lớn + chú thích bên trái, nút viên thuốc bên phải — DÙNG CHUNG cho card Xu (tab Ưu đãi + Tài khoản)
/// và card Công nợ (2026-10-26: đồng bộ theo card Xu tab Ưu đãi, tách Công nợ ra card riêng).
struct SoDuCard: View {
    var icon: AnyView? = nil
    /// Tiêu đề card (vd "Ví Xu") + đường kẻ — nil thì không hiện (card Công nợ).
    var tieuDe: String? = nil
    let giaTri: String
    /// Đơn vị viết nhỏ SAU số (vd "Xu", "đ") — cùng kiểu cho card Ví Xu và Công nợ (chủ quán 2026-11-08).
    var donVi: String? = nil
    var mauGiaTri: Color = .primary
    var chuThich: String = ""
    /// Link nhỏ cạnh chú thích (vd "Lịch sử") — nil thì không hiện
    var link: (text: String, action: () -> Void)? = nil
    let nut: String
    /// Nhãn khuyến mãi vàng gắn góc trên nút (vd "Lần đầu tặng x2" cho nút Nạp Xu) — nil thì nút như cũ.
    var nhanNut: String? = nil
    var iconNut: String? = nil
    let onNut: () -> Void

    var body: some View {
        cardBox {
            if let tieuDe {
                // Canh TRÁI như tiêu đề card Địa chỉ giao hàng / Ngày sinh ở tab Tài khoản.
                // Link (vd "Lịch sử") nằm bên PHẢI hàng tiêu đề (chủ quán 2026-11-08).
                HStack {
                    Text(tieuDe).font(.system(size: 16, weight: .bold))
                    Spacer()
                    if let link {
                        Button(action: link.action) {
                            Text(link.text).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Divider()
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        if let icon { icon }
                        (Text(giaTri).font(.system(size: 30, weight: .bold))
                            + Text(donVi.map { " \($0)" } ?? "").font(.system(size: 16, weight: .semibold)))
                            .foregroundColor(mauGiaTri)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                    // chuThich rỗng (chủ quán 2026-11-08 bỏ dòng "Số dư hiện tại"/"Số tiền đang nợ") → không hiện chữ; còn link
                    // (Lịch sử) thì hiện riêng, bỏ dấu "·" đầu.
                    if !chuThich.isEmpty || (link != nil && tieuDe == nil) {
                        HStack(spacing: 6) {
                            if !chuThich.isEmpty {
                                Text(chuThich).font(.system(size: 12)).foregroundColor(Theme.textMuted)
                            }
                            if let link, tieuDe == nil {
                                Button(action: link.action) {
                                    Text(chuThich.isEmpty ? link.text : "· \(link.text)").font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                Spacer()
                Button(action: onNut) {
                    // alignment .trailing: nút luôn sát MÉP PHẢI card (nhãn vàng rộng hơn nút cũng không đẩy nút vào giữa) — Nạp Xu và
                    // Xem chi tiết canh phải thẳng hàng (chủ quán 2026-11-08).
                    VStack(alignment: .trailing, spacing: -6) {
                        // Nhãn nằm TRÊN nút, đè nhẹ mép trên (spacing âm) — không dùng overlay để nhãn dài hơn nút
                        // vẫn chiếm chỗ thật, không tràn ra ngoài card (07/11/2026).
                        if let nhanNut { NhanKhuyenMaiNut(text: nhanNut).zIndex(1) }
                        HStack(spacing: 4) {
                            if let iconNut { Image(systemName: iconNut).font(.system(size: 13, weight: .bold)) }
                            Text(nut).font(.system(size: 13, weight: .semibold))
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(.white)
                        // Nút CÙNG kiểu cho mọi card, lấy nút "Xem chi tiết" làm chuẩn (chủ quán 2026-11-08): chữ 13 semibold,
                        // đệm 14 × 8, không bóng. Nhãn vàng (nếu có) chỉ nằm phía trên, không đổi kiểu nút.
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Theme.primaryGradient).clipShape(Capsule())
                    }
                    .fixedSize()
                }
                .buttonStyle(.plain) // nhiều Button trong 1 row List — xem chú thích xuCongNoCard cũ ở SettingsView
            }
        }
    }

    /// Nhãn vàng "🎁 …" trên nút — đập nhẹ (phóng 1 → 1,08) để mắt khách dừng lại ở nút Nạp Xu.
    struct NhanKhuyenMaiNut: View {
        let text: String

        var body: some View {
            // Đập theo thời gian (TimelineView) thay withAnimation lặp mãi — cái đó kéo theo cả vị trí, nhãn trôi khi thẻ dời chỗ.
            TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                let p = (sin(tl.date.timeIntervalSinceReferenceDate * 2 * .pi / 1.4) + 1) / 2
                Text("🎁 \(text)")
                    .font(.system(size: 10, weight: .heavy))
                    .foregroundColor(Theme.xuTangChu)
                    .lineLimit(1)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Theme.xuTangNen))
                    .overlay(Capsule().stroke(Theme.xuTangVien, lineWidth: 1))
                    .scaleEffect(1 + 0.08 * p)
            }
            .fixedSize()
        }
    }

    /// 1234567 → "1.234.567" (số Xu không kèm chữ "Xu" — đã có icon đồng xu)
    static func so(_ value: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "."
        f.maximumFractionDigits = 0
        return f.string(from: NSNumber(value: value)) ?? "\(Int(value))"
    }
}

/// Bọc 1 card thành Section của List — topExtra CHỈ dùng cho card ĐẦU TIÊN của mỗi tab (thêm 6pt để
/// khoảng cách với TitleBar bằng đúng khoảng cách giữa 2 card liền nhau: 6pt padding riêng của mỗi
/// card cộng lại thành 12, còn card đầu chỉ có 6 từ chính nó nên thiếu 6pt so với các card sau).
@ViewBuilder
func cardRow<Content: View>(topExtra: CGFloat = 0, @ViewBuilder content: () -> Content) -> some View {
    // KHÔNG bọc bằng Section — List tự thêm khoảng cách ngầm giữa các Section (kể cả không có
    // header/footer), khiến đường nối dọc (đường kẻ nối các khoanh số bước) bị đứt đoạn ở ranh
    // giới giữa 2 card liền nhau dù mỗi card tự vẽ đường kẻ tràn hết chiều cao của nó.
    content()
        .listRowInsets(EdgeInsets(top: topExtra, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
}

/// "Mặc định"/"Size Chuẩn"/"Chuẩn" là biến thể mặc định — khớp cách AppQuanLyIOS ẩn hậu tố size khi
/// là size mặc định (chỉ hiện "(size)" khi khác size chuẩn). Dùng chung cho OrderDetailView và
/// CheckoutView thay vì mỗi chỗ tự viết lại 1 bản.
func bienTheSuffix(_ ten: String) -> String {
    ["", "Mặc định", "Size Chuẩn", "Chuẩn"].contains(ten) ? "" : " (\(ten))"
}

/// Badge nhỏ đánh dấu giá đang hiện là GIÁ RIÊNG (KhachHangGiaBans) chứ không phải giá catalog
/// chung — feedback 2026-09-29 "cần hiển thị cho khách nhận biết đây là giá áp dụng riêng", tránh
/// khách thắc mắc/nghi ngờ khi thấy giá khác bạn bè (giá riêng có thể CAO hơn hoặc THẤP hơn giá
/// catalog tuỳ thoả thuận). Dùng chung MenuView (danh sách món/chip size/dải đề xuất) và
/// GioHangView (dòng giỏ hàng) để không lệch style.
func giaRiengBadge() -> some View {
    Text(chu("Giá riêng"))
        .font(.system(size: 9, weight: .bold))
        .foregroundColor(.white)
        .padding(.horizontal, 5).padding(.vertical, 2)
        .background(Theme.primary)
        .clipShape(Capsule())
}

/// Khớp "Size L" và lỗi chính tả có thật "Soze L" trong menu — cùng pattern LIKE '%ze L%' bên Backend
/// (VoucherDieuKien.UpsizeMonMoi). Dùng chung MenuView (chip VIP) và CheckoutView (tính giảm giá
/// preview cho voucher UpsizeMonMoi) để không lệch nhau.
func isSizeLBienThe(_ tenBienThe: String) -> Bool {
    tenBienThe.range(of: "ze L", options: [.caseInsensitive, .diacriticInsensitive]) != nil
}

/// Khớp "Size XL" — dùng cho giao diện chip 👑👑 (MenuView) VÀ điều kiện voucher UpsizeXL
/// (CartStore.voucherDuDieuKien, khớp backend "%ze XL%"). KHÔNG dùng thay cho isSizeLBienThe trong
/// điều kiện voucher UpsizeMonMoi — backend UpsizeMonMoi chỉ match "%ze L%", không nhận Size XL, 2
/// voucher này ĐỘC LẬP nhau nên 2 hàm match phải giữ tách riêng, trộn chung sẽ làm preview báo có
/// giảm giá nhưng đặt đơn thật lại bị backend từ chối (sai voucher).
func isSizeXLBienThe(_ tenBienThe: String) -> Bool {
    tenBienThe.range(of: "ze XL", options: [.caseInsensitive, .diacriticInsensitive]) != nil
}

/// Chuẩn hoá chuỗi tiếng Việt để so khớp không dấu — dùng cho tìm kiếm món (MenuView) và gợi ý tên
/// đường khi nhập địa chỉ (CheckoutView). Gom về 1 chỗ thay vì mỗi màn tự viết lại 1 bản.
func normalizeVN(_ s: String) -> String {
    s.folding(options: .diacriticInsensitive, locale: Locale(identifier: "vi_VN"))
        .replacingOccurrences(of: "đ", with: "d", options: .caseInsensitive)
        .lowercased()
        .trimmingCharacters(in: .whitespaces)
}

/// Text tiền tự "đếm chạy" qua từng số trung gian khi value đổi (vd 50.000đ → 49.999đ → 49.998đ →
/// ... → 45.000đ) thay vì nhảy thẳng 1 phát — animatableData cho SwiftUI nội suy Double mượt qua
/// nhiều khung hình, formatTien() làm tròn mỗi khung thành 1 số nguyên nên trông y hệt bộ đếm chạy
/// số thật (feedback 2026-09-27: "làm theo kiểu số giảm dần á, 50000 49999 49998"). Dùng kèm
/// `.animation(_:value:)` ở call site để kích hoạt nội suy mỗi khi value thay đổi.
struct AnimatableTienText: View, Animatable {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(formatTien(value))
    }
}

func formatTien(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = "."
    formatter.maximumFractionDigits = 0
    let number = formatter.string(from: NSNumber(value: value)) ?? "\(Int(value))"
    return "\(number)đ"
}

/// Viết tắt kiểu "5k" — khớp HoaDonFormatting.moneyShort bên AppQuanLyIOS, dùng cho phụ chú ngắn
/// (giá topping đi kèm tên) nơi không cần rõ số, chỉ cần ước lượng nhanh.
func formatTienShort(_ value: Double) -> String {
    "\(Int((value / 1000).rounded()))k"
}

/// Số dư ví/giao dịch ví hiển thị dưới nhãn "Xu" thay vì "đ" — quy đổi 1 Xu = 1đ y hệt bên dưới
/// (dùng thẳng để trừ trực tiếp vào hoá đơn), CHỈ đổi tên hiển thị. Lý do: gắn số tiền thật (15.000đ)
/// kích hoạt "nỗi đau chi tiêu" khiến khách ngại tiêu/nạp hơn hẳn so với 1 đơn vị game-hoá (15.000
/// Xu) — quy ước phổ biến ở app thương mại/loyalty (Shopee, ShopeeFood, Baemin...). Đừng dùng cho
/// giá món/công nợ/hoá đơn — những cái đó vẫn phải hiện đúng "đ" là tiền thật.
func formatXu(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.groupingSeparator = "."
    formatter.maximumFractionDigits = 0
    let number = formatter.string(from: NSNumber(value: value)) ?? "\(Int(value))"
    return "\(number) Xu"
}

extension View {
    /// Gắn .alert()/.confirmationDialog() lên 1 view nền riêng có tint Theme.primary (màu theo hạng).
    /// SwiftUI lấy màu chữ nút của popup từ tint trong environment TẠI NƠI GẮN modifier — mà
    /// MainTabView bọc mọi NavigationStack bằng .tint(.white) (cho mũi tên back), nên popup gắn thẳng
    /// lên màn hình ra nút trắng vô hình. .tint() đặt trên Button bên trong popup không có tác dụng.
    func popupHost<P: View>(@ViewBuilder _ attach: (Color) -> P) -> some View {
        background(attach(Color.clear).tint(Theme.primary))
    }
}
