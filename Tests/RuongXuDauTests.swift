import SwiftUI
import XCTest
@testable import AppDatHangIOS

/// Thẻ "Voucher tích luỹ" (24/12/2026, ảnh chủ quán: vé 46.028đ nhưng ô "Đặt qua app" 51.028 — khách vừa đặt đơn 100k rồi
/// mở tab Tài khoản). Tab hiện ví nhớ tạm (BoNhoTam) trước, ví mới tải về SAU khi thẻ đã hiện → bộ đếm trên vé phải nhận SỐ
/// MỚI. Số bộ đếm đã nhận = mốc "đã xem" RuongXuDau ghi vào UserDefaults (RuongXuMoc.khoa()).
final class RuongXuDauTests: XCTestCase {
    private final class Nguon: ObservableObject {
        @Published var xu: Double
        init(_ xu: Double) { self.xu = xu }
    }

    private struct Boc: View {
        @ObservedObject var nguon: Nguon
        var body: some View {
            RuongXuDau(xu: nguon.xu, onInfo: {}) { EmptyView() }
        }
    }

    /// Đúng cảnh trong ảnh: thẻ đã hiện xong (đứng yên ở số cũ), ví tải về số mới (+5.000 điểm từ đơn 100k).
    @MainActor
    func test_viTaiLaiKhiTheDangHien_boDemNhanSoMoi() {
        let khoa = RuongXuMoc.khoa()
        UserDefaults.standard.removeObject(forKey: khoa)
        defer { UserDefaults.standard.removeObject(forKey: khoa) }
        let nguon = Nguon(46_028)
        let cuaSo = hien(Boc(nguon: nguon))
        defer { cuaSo.isHidden = true }
        // Thẻ hiện lần đầu: ghi mốc 46.028 (thấy mốc = thẻ đã hiện thật) rồi chạy hiệu ứng ~3 giây — chờ chạy xong.
        let daHien = choDen(5) { Self.moc(khoa) == 46_028 }
        XCTAssertTrue(daHien, "Thẻ chưa hiện (mốc = \(Self.moc(khoa)))")
        cho(3.5)

        nguon.xu = 51_028
        let daNhan = choDen(2) { Self.moc(khoa) == 51_028 }
        XCTAssertTrue(daNhan, "Bộ đếm trên vé vẫn nhận \(Self.moc(khoa)) — vé kẹt số cũ trong khi 2 ô dưới đã là 51.028")
    }

    /// Ví đổi lần nữa lúc hiệu ứng ĐANG chạy (vd ví tải 2 lần liên tiếp) — chạy xong phải dừng ở số mới nhất.
    @MainActor
    func test_viDoiLucDangChayHieuUng_nhanSoMoiNhat() {
        let khoa = RuongXuMoc.khoa()
        UserDefaults.standard.removeObject(forKey: khoa)
        defer { UserDefaults.standard.removeObject(forKey: khoa) }
        let nguon = Nguon(7_400)
        let cuaSo = hien(Boc(nguon: nguon))
        defer { cuaSo.isHidden = true }
        let daHien = choDen(5) { Self.moc(khoa) == 7_400 }
        XCTAssertTrue(daHien, "Thẻ chưa hiện (mốc = \(Self.moc(khoa)))")
        cho(1)  // hiệu ứng bắt đầu sau 0,4 giây, kéo dài ~2,5 giây

        nguon.xu = 7_950
        let daNhan = choDen(2) { Self.moc(khoa) == 7_950 }
        XCTAssertTrue(daNhan, "Bộ đếm vẫn nhận \(Self.moc(khoa)) — hiệu ứng chạy xong vé dừng ở số cũ")
    }

    // MARK: - Tiện ích

    private static func moc(_ khoa: String) -> Double {
        UserDefaults.standard.double(forKey: khoa)
    }

    /// Gắn view vào một cửa sổ thật (cùng scene của app chủ) để SwiftUI vẽ + chạy onAppear/onChange.
    @MainActor
    private func hien<V: View>(_ view: V) -> UIWindow {
        let cuaSo: UIWindow
        let scenes: [UIWindowScene] = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let scene = scenes.first {
            cuaSo = UIWindow(windowScene: scene)
        } else {
            cuaSo = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        cuaSo.rootViewController = UIHostingController(rootView: view)
        cuaSo.makeKeyAndVisible()
        return cuaSo
    }

    private func cho(_ giay: TimeInterval) {
        RunLoop.main.run(until: Date().addingTimeInterval(giay))
    }

    /// Quay vòng lặp chính tới khi điều kiện đúng hoặc hết giờ.
    private func choDen(_ toiDa: TimeInterval, _ dieuKien: () -> Bool) -> Bool {
        let het = Date().addingTimeInterval(toiDa)
        while Date() < het {
            if dieuKien() { return true }
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        }
        return dieuKien()
    }
}
