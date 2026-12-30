import SwiftUI
import UIKit

/// Port 1:1 từ SearchBar.swift/DateNav.swift bên AppQuanLyIOS — thanh tìm kiếm gradient tràn lên
/// status bar, thay cho .searchable() hệ thống ở các tab gốc để khớp phong cách chung toàn app.
enum HeaderBarMetrics {
    static let rowHeight: CGFloat = 38
    static let verticalPadding: CGFloat = 10
}

struct SearchBar: View {
    @Binding var text: String
    var placeholder: String = chu("Tìm...")
    /// Nút phụ đặt bên phải cùng, sau ô tìm kiếm (vd nút "Xem giỏ hàng" thu gọn).
    var trailing: AnyView?
    /// Tô nền gradient brandPrimary tràn lên status bar — khớp DaySearchBar(tinted:) bên AppQuanLyIOS.
    var tinted: Bool = true

    var body: some View {
        HStack(spacing: 8) {
            SearchFieldRow(text: $text, placeholder: placeholder)
            if let trailing { trailing }
        }
        .frame(height: HeaderBarMetrics.rowHeight)
        .padding(.horizontal)
        .padding(.top, HeaderBarMetrics.verticalPadding)
        .padding(.bottom, HeaderBarMetrics.verticalPadding + (tinted ? SeasonalGarland.extraBottom : 0))
        .background(
            Group {
                if tinted {
                    // Theme.primaryGradient (primary→primaryDark) + trang trí dịp lễ, xem HeaderBackground.
                    HeaderBackground()
                }
            }
        )
    }
}

/// Không có ô tìm kiếm — dùng cho tab gốc không cần lọc (Đơn hàng/Ưu đãi/Tài khoản). Ép cùng
/// HeaderBarMetrics.rowHeight với SearchBar để 4 tab gốc không nhảy chiều cao khi chuyển qua lại,
/// khớp cách DayDateBar ép cùng chiều cao DaySearchBar bên AppQuanLyIOS.
struct TitleBar: View {
    let title: String
    /// SF Symbol hiện trước title (vd "cart" cho Giỏ hàng) — trước dùng emoji cosmetic ghép thẳng
    /// vào chuỗi, đổi lại SF Symbol thật (2026-09-13): AppDatHangIOS là app khách public, cần icon
    /// nhất quán trên mọi máy khách hàng thay vì emoji tuỳ hệ điều hành (khác AppQuanLyIOS nội bộ).
    var icon: String? = nil
    /// true: đặt title đúng GIỮA MÀN HÌNH qua .overlay bên dưới — không dùng 2 Spacer 2 bên vì cách
    /// đó chỉ căn giữa KHOẢNG TRỐNG giữa title/trailing, bị lệch khi 2 bên rộng hẹp khác nhau, không
    /// phải giữa màn hình thật. Dùng cho tab gốc (Giỏ hàng/Đơn hàng/Ưu đãi); màn khác (Tài khoản,
    /// màn con có nút back...) giữ mặc định false để không đổi hành vi.
    var centerTitle: Bool = false
    var trailing: AnyView?
    var tinted: Bool = true

    @ViewBuilder
    private var titleView: some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
            }
            Text(title)
        }
        .font(.headline)
        .foregroundColor(tinted ? .white : .primary)
    }

    var body: some View {
        HStack {
            if !centerTitle {
                titleView
            }
            Spacer()
            if let trailing { trailing }
        }
        .overlay {
            if centerTitle {
                titleView
            }
        }
        .frame(height: HeaderBarMetrics.rowHeight)
        .padding(.horizontal)
        .padding(.top, HeaderBarMetrics.verticalPadding)
        .padding(.bottom, HeaderBarMetrics.verticalPadding + (tinted ? SeasonalGarland.extraBottom : 0))
        .background(
            Group {
                if tinted {
                    HeaderBackground()
                }
            }
        )
    }
}

struct SearchFieldRow: View {
    @Binding var text: String
    var placeholder: String = chu("Tìm...")
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(isFocused ? Theme.primary : Theme.textMuted)
                .font(.system(size: 14))
            TextField(placeholder, text: $text)
                .tint(Theme.primary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($isFocused)
                .onSubmit {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(Theme.textMuted)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(isFocused ? Theme.primary : Color(.separator).opacity(0.4), lineWidth: isFocused ? 1.5 : 1)
        )
        .animation(.easeInOut(duration: 0.15), value: isFocused)
    }
}
