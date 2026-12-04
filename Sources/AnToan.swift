import Foundation

/// Biến dùng chung toàn app được đọc/ghi từ NHIỀU LUỒNG (04/12/2026). Log server cho thấy ~9% lần mở app iOS là mở lại
/// trong vòng 2 phút (app văng). Nhiều `static var` (BoNhoTam, NoiDung, ChucMungHang…) bị ghi từ luồng nền (async
/// không gắn MainActor, MetricKit…) trong lúc giao diện đang đọc — tranh chấp dữ liệu kiểu này làm hỏng bộ nhớ, văng
/// ngẫu nhiên. Mọi lần đọc/ghi qua 1 khoá.
final class BienAnToan<T>: @unchecked Sendable {
    private var giaTri: T
    private let khoa = NSLock()

    init(_ giaTri: T) { self.giaTri = giaTri }

    var value: T {
        get { khoa.lock(); defer { khoa.unlock() }; return giaTri }
        set { khoa.lock(); defer { khoa.unlock() }; giaTri = newValue }
    }

    /// Đọc-sửa trong 1 lần khoá (vd thêm phần tử vào Set) — 2 luồng không cùng đọc giá trị cũ rồi ghi đè nhau.
    @discardableResult
    func sua<R>(_ thayDoi: (inout T) -> R) -> R {
        khoa.lock(); defer { khoa.unlock() }
        return thayDoi(&giaTri)
    }
}
