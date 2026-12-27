import SwiftUI

/// Tab "Ưu đãi" gộp Ưu đãi (điểm danh, hộp quà, Xu) + Voucher của tôi — trước là 2 tab riêng, tab bar 6
/// nút quá chật (feedback so sánh với Katinat/The Coffee House, 5 tab). Một thanh tiêu đề chung,
/// bên dưới là bộ chọn 2 ngăn.
struct UuDaiVoucherView: View {
    var notificationBell: AnyView

    private enum Ngan: String, CaseIterable, Identifiable {
        case uuDai = "Ưu đãi"
        case voucher = "Voucher"
        case troChoi = "Trò chơi"
        var id: String { rawValue }

        /// Ngăn "Trò chơi" (Rót Chuẩn): thử ở bản dev 27/12/2026, chủ quán duyệt "triển khai thật" cùng ngày.
        static var hienThi: [Ngan] { [.uuDai, .voucher, .troChoi] }
    }

    @State private var ngan: Ngan = .uuDai
    @ObservedObject private var rc = RCKho.shared

    /// Số lượt Rót Chuẩn còn hôm nay — chấm đỏ trên ngăn "Trò chơi" như số thông báo (chủ quán 27/12/2026).
    private var luotCon: Int { rc.tt?.bat == true ? rc.luotConLai : 0 }

    var body: some View {
        VStack(spacing: 0) {
            TitleBar(title: "Ưu đãi", icon: "gift", centerTitle: true, trailing: notificationBell)

            Picker("", selection: $ngan) {
                ForEach(Ngan.hienThi) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .overlay {
                // Picker segmented không có chỗ gắn badge → đặt đè lên góc phải chữ của ngăn cuối.
                if luotCon > 0, let i = Ngan.hienThi.firstIndex(of: .troChoi) {
                    GeometryReader { geo in
                        let o = geo.size.width / CGFloat(Ngan.hienThi.count)
                        Text("\(luotCon)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Capsule().fill(Color.red))
                            .overlay(Capsule().stroke(Color.white, lineWidth: 1.2))
                            .position(x: o * (CGFloat(i) + 0.5) + 44, y: 3)
                    }
                    .allowsHitTesting(false)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)

            switch ngan {
            case .uuDai: UuDaiView(notificationBell: notificationBell, showHeader: false)
            case .voucher: VoucherCuaToiView(notificationBell: notificationBell, showHeader: false)
            case .troChoi: RotChuanView()
            }
        }
        .background(Color(.systemBackground))
        // Tải trạng thái trò chơi mỗi lần mở tab để có số lượt (và ly/ảnh sẵn khi khách vào ngăn Trò chơi).
        .task { await RCKho.shared.taiMoi() }
        #if DEV_LOGIN
        // Lệnh thử điểm danh / mở quà từ menu ⚡ → về ngăn Ưu đãi để thấy hiệu ứng.
        .onReceive(DevXemThu.shared.$hieuUngDiemDanh) { if $0 != nil { ngan = .uuDai } }
        .onReceive(DevXemThu.shared.$moQua) { if $0 { ngan = .uuDai } }
        #endif
    }
}
