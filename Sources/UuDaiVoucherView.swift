import SwiftUI

/// Tab "Ưu đãi" gộp Ưu đãi (điểm danh, hộp quà, Xu) + Trò chơi + Voucher của tôi — trước là 2 tab riêng, tab bar 6
/// nút quá chật (feedback so sánh với Katinat/The Coffee House, 5 tab). Một thanh tiêu đề chung,
/// bên dưới là bộ chọn ngăn, thứ tự do máy chủ gửi (NoiDung "uuDaiThuTu").
struct UuDaiVoucherView: View {
    var notificationBell: AnyView

    enum Ngan: String, CaseIterable, Identifiable {
        case uuDai = "Ưu đãi"
        case voucher = "Voucher"
        case troChoi = "Trò chơi"
        case suuTap = "Sưu tập"
        var id: String { rawValue }

        /// Chữ trên bộ chọn — qua chu() để máy chủ đổi được (NoiDungApp.DoiChu). Trò chơi hiện là "Mini game" (chủ quán 27/12/2026).
        var nhan: String {
            switch self {
            case .uuDai: return chu("Ưu đãi")
            case .voucher: return chu("Voucher")
            case .troChoi: return chu("Mini game")
            case .suuTap: return chu("Sưu tập")
            }
        }

        /// Mã ngăn máy chủ dùng trong "uuDaiThuTu".
        private var ma: String {
            switch self {
            case .uuDai: return "uuDai"
            case .voucher: return "voucher"
            case .troChoi: return "troChoi"
            case .suuTap: return "suuTap"
            }
        }

        /// Ngăn "Trò chơi" (Rót Chuẩn): thử ở bản dev 27/12/2026, chủ quán duyệt "triển khai thật" cùng ngày.
        /// Đứng thứ 2 theo chủ quán 27/12/2026; máy chủ đổi được thứ tự.
        static var hienThi: [Ngan] { theoThuTu(NoiDung.text("uuDaiThuTu")) }

        /// "uuDai,troChoi,voucher" → thứ tự ngăn. Mã lạ / trùng bỏ qua, ngăn thiếu thêm vào cuối (không bao giờ mất ngăn)
        /// — riêng Sưu tập (31/12/2026): máy chủ không gửi mã "suuTap" là ẩn hẳn.
        static func theoThuTu(_ s: String) -> [Ngan] {
            var kq: [Ngan] = []
            for ma in s.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
                if let n = allCases.first(where: { $0.ma == ma }), !kq.contains(n) { kq.append(n) }
            }
            return kq + allCases.filter { $0 != .suuTap && !kq.contains($0) }
        }
    }

    @State private var ngan: Ngan = .uuDai
    @ObservedObject private var rc = RCKho.shared

    /// Số lượt Rót Chuẩn còn hôm nay — chấm đỏ trên ngăn "Trò chơi" như số thông báo (chủ quán 27/12/2026).
    private var luotCon: Int { rc.tt?.bat == true ? rc.luotConLai : 0 }

    var body: some View {
        VStack(spacing: 0) {
            TitleBar(title: chu("Ưu đãi"), icon: "gift", centerTitle: true, trailing: notificationBell)

            Picker("", selection: $ngan) {
                ForEach(Ngan.hienThi) { Text($0.nhan).tag($0) }
            }
            .pickerStyle(.segmented)
            .overlay {
                // Picker segmented không có chỗ gắn badge → đặt đè lên góc phải chữ của ngăn Trò chơi.
                if luotCon > 0, let i = Ngan.hienThi.firstIndex(of: .troChoi) {
                    GeometryReader { geo in
                        let o = geo.size.width / CGFloat(Ngan.hienThi.count)
                        Text("\(luotCon)")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .frame(minWidth: 18, minHeight: 18)
                            .background(Capsule().fill(Color.red))
                            .overlay(Capsule().stroke(Color.white, lineWidth: 1.2))
                            // 4 ngăn thì mỗi ô hẹp hơn → số không tràn sang ô bên cạnh.
                            .position(x: o * (CGFloat(i) + 0.5) + min(48, o / 2 - 8), y: 3)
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
            case .suuTap: SuuTapView(moVoucher: { ngan = .voucher })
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
