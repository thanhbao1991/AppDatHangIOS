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

        /// Ngăn "Trò chơi" (Rót Chuẩn, 27/12/2026) đang chơi thử: chỉ bản dev (TestFlight 9.9.0) mới thấy, bản store không có.
        static var hienThi: [Ngan] {
            #if DEV_LOGIN
            return [.uuDai, .voucher, .troChoi]
            #else
            return [.uuDai, .voucher]
            #endif
        }
    }

    @State private var ngan: Ngan = .uuDai

    var body: some View {
        VStack(spacing: 0) {
            TitleBar(title: "Ưu đãi", icon: "gift", centerTitle: true, trailing: notificationBell)

            Picker("", selection: $ngan) {
                ForEach(Ngan.hienThi) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            switch ngan {
            case .uuDai: UuDaiView(notificationBell: notificationBell, showHeader: false)
            case .voucher: VoucherCuaToiView(notificationBell: notificationBell, showHeader: false)
            case .troChoi: RotChuanView()
            }
        }
        .background(Color(.systemBackground))
        #if DEV_LOGIN
        // Lệnh thử điểm danh / mở quà từ menu ⚡ → về ngăn Ưu đãi để thấy hiệu ứng.
        .onReceive(DevXemThu.shared.$hieuUngDiemDanh) { if $0 != nil { ngan = .uuDai } }
        .onReceive(DevXemThu.shared.$moQua) { if $0 { ngan = .uuDai } }
        #endif
    }
}
