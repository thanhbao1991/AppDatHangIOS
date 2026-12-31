import SwiftUI
import XCTest
@testable import AppDatHangIOS

/// 01/01/2027 (ảnh chủ quán: mở Bảng xếp hạng lần 2 trở đi thì avatar trên bục bị mờ). Bảng nhớ tạm hiện ngay từ lần vẽ đầu,
/// lúc khung còn nhỏ hơn cỡ thật → ảnh thu nhỏ theo cỡ đó; khung nở ra mà ảnh không tải lại theo cỡ mới → phóng to, nhoè.
/// Cách đo: ảnh thử là sọc hồng/xanh lá thuần. Nét thì gần như mọi điểm trong hình tròn là hồng hoặc xanh thuần; nhoè thì hai
/// màu trộn vào nhau thành xám.
final class AnhTheoCoTests: XCTestCase {
    private var url: URL!

    override func setUp() {
        super.setUp()
        // Tên mới mỗi bài — không dính ảnh bài trước trong RAM/đĩa.
        url = URL(string: Prefs.apiBase)!.appendingPathComponent("anh-thu-\(UUID().uuidString).png")
        let png = Self.anhSoc()
        URLProtocol.registerClass(MockURLProtocol.self)
        // Chỉ trả ảnh; API khác coi như rớt mạng → màn giữ nguyên bảng nhớ tạm.
        MockURLProtocol.handler = { $0.url?.pathExtension == "png" ? (200, png) : (-1, Data()) }
    }

    override func tearDown() {
        URLProtocol.unregisterClass(MockURLProtocol.self)
        MockURLProtocol.handler = nil
        BoNhoTam.bangXepHang = nil
        super.tearDown()
    }

    /// Đúng cảnh chủ quán gặp: đã có bảng nhớ tạm, mở màn Bảng xếp hạng dạng tấm trượt.
    @MainActor
    func test_moBangXepHangLan2_avatarTrenBucVanNet() async throws {
        BoNhoTam.bangXepHang = try JSONDecoder().decode(BangXepHang.self, from: Data("""
        {"tieuDe":"Bảng xếp hạng","moTa":"","viTriCuaBan":null,"soDonCuaBan":0,"xuCuaBan":null,"conLaiDeVuot":0,"lyDo":null,
         "dong":[{"viTri":1,"ten":"Khách T***","soDon":1,"xu":625,"thuongXu":50000,"laBan":false,"avatarUrl":"\(url.absoluteString)"}]}
        """.utf8))
        let nguon = Nguon()
        let cuaSo = hien(BocTam(nguon: nguon))
        defer { cuaSo.isHidden = true }
        try await cho(0.5)
        nguon.mo = true

        // Mặt tròn huy chương vàng: 278 / 2220 bề ngang ảnh bục, bục cách 2 mép 16.
        let duongKinh = (cuaSo.bounds.width - 32) * 278 / 2220
        let net = try await doNet(cuaSo, dienTich: .pi / 4 * duongKinh * duongKinh)
        XCTAssertGreaterThan(net, 0.6, "Avatar trên bục bị nhoè")
    }

    /// Cùng một ảnh, khung nở từ nhỏ ra to thì phải lấy lại ảnh theo cỡ mới.
    @MainActor
    func test_khungNoRa_anhTaiLaiTheoCoMoi() async throws {
        let nguon = Nguon()
        let cuaSo = hien(BocAnh(nguon: nguon, url: url))
        defer { cuaSo.isHidden = true }
        let nho = Int((8 * UIScreen.main.scale).rounded(.up))
        for _ in 0..<100 where ImageCache.shared.memoryImage(for: url, px: nho) == nil { try await cho(0.05) }
        XCTAssertNotNil(ImageCache.shared.memoryImage(for: url, px: nho), "Ảnh cỡ nhỏ chưa tải xong")
        nguon.co = 120
        let net = try await doNet(cuaSo, dienTich: 120 * 120)
        XCTAssertGreaterThan(net, 0.6, "Khung đã to ra mà ảnh vẫn là bản thu nhỏ")
    }

    // MARK: - Tiện ích

    private final class Nguon: ObservableObject {
        @Published var mo = false
        @Published var co: CGFloat = 8
    }

    private struct BocTam: View {
        @ObservedObject var nguon: Nguon
        var body: some View { Color.white.sheet(isPresented: $nguon.mo) { BangXepHangView() } }
    }

    private struct BocAnh: View {
        @ObservedObject var nguon: Nguon
        let url: URL
        var body: some View {
            CachedAsyncImage(url: url, kichThuoc: nguon.co) { $0.resizable() } placeholder: { Color.white }
                .frame(width: nguon.co, height: nguon.co)
        }
    }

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

    private func cho(_ giay: Double) async throws {
        try await Task.sleep(nanoseconds: UInt64(giay * 1_000_000_000))
    }

    /// Phần diện tích ảnh còn đúng màu hồng/xanh thuần — chờ tối đa 6 giây cho tấm trượt đứng yên + ảnh tải xong.
    @MainActor
    private func doNet(_ cuaSo: UIWindow, dienTich: CGFloat) async throws -> Double {
        var net = 0.0
        var anh = UIImage()
        for _ in 0..<12 {
            try await cho(0.5)
            anh = UIGraphicsImageRenderer(bounds: cuaSo.bounds).image { _ in
                cuaSo.drawHierarchy(in: cuaSo.bounds, afterScreenUpdates: true)
            }
            net = Double(Self.demThuan(anh)) / Double(dienTich * anh.scale * anh.scale)
            if net > 0.6 { break }
        }
        let kem = XCTAttachment(image: anh)
        kem.lifetime = .keepAlways
        add(kem)
        print("DO NET: \(net)")
        return net
    }

    private static let hong = UIColor(red: 1, green: 0, blue: 1, alpha: 1), xanh = UIColor(red: 0, green: 1, blue: 0, alpha: 1)

    /// Ảnh dọc 3:4 như ảnh khách tải lên, 12 sọc đứng.
    private static func anhSoc() -> Data {
        let dang = UIGraphicsImageRendererFormat()
        dang.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800), format: dang).pngData { c in
            for i in 0..<12 {
                (i % 2 == 0 ? hong : xanh).setFill()
                c.fill(CGRect(x: i * 50, y: 0, width: 50, height: 800))
            }
        }
    }

    /// Số điểm ảnh gần đúng hồng thuần hoặc xanh thuần.
    private static func demThuan(_ anh: UIImage) -> Int {
        guard let cg = anh.cgImage else { return 0 }
        let w = cg.width, h = cg.height
        var diem = [UInt8](repeating: 0, count: w * h * 4)
        let veDuoc = diem.withUnsafeMutableBytes { bo -> Bool in
            guard let ve = CGContext(data: bo.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ve.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard veDuoc else { return 0 }
        var dem = 0
        for i in stride(from: 0, to: diem.count, by: 4) {
            let r = diem[i], g = diem[i + 1], b = diem[i + 2]
            if (r > 215 && g < 40 && b > 215) || (r < 40 && g > 215 && b < 40) { dem += 1 }
        }
        return dem
    }
}
