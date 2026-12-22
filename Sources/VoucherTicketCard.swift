import SwiftUI

/// Card kiểu vé xé dùng chung cho MỌI nơi hiện voucher (tab Voucher + sheet "Chọn voucher" ở
/// Thanh toán) — tách khỏi VoucherCuaToiView (nơi sinh ra thiết kế này đầu tiên) để 2 màn không lệch
/// nhau khi 1 bên sửa quên bên kia. Nhận thẳng giá trị hiển thị thay vì model cụ thể (VoucherCuaToi
/// hay Voucher là 2 struct khác nhau, không có protocol chung).
struct VoucherTicketCard: View {
    let ten: String
    let moTa: String?
    let ma: String
    let nhanGiam: String
    let nhanGiamToiDa: String?
    var donToiThieu: Double? = nil
    /// Card đã dùng/không còn dùng được — làm mờ + đổi khối trái sang xám, kèm nhãn "Đã sử dụng".
    var daSuDung: Bool = false
    /// Đang được chọn (sheet "Chọn voucher") — dấu tick tròn góc phải.
    var daChon: Bool = false
    /// "Dùng được tối đa 2 lần/tài khoản"/"Đã dùng 1/2 lần" — nil với voucher không cho dùng lại
    /// (mặc định). Xem VoucherCuaToi.nhanSoLan.
    var nhanSoLan: String? = nil
    /// "Từ 23/09" — voucher CHƯA tới ngày, đang cho khách xem trước để biết mà quay lại đúng dịp.
    /// Chưa dùng được (server từ chối áp dụng) nên card làm mờ giống daSuDung, nhưng nhãn khác hẳn:
    /// "Đã dùng" là hết lượt, cái này là chưa tới lượt. Xem VoucherCuaToi.nhanSapDienRa.
    var nhanSapDienRa: String? = nil
    /// Cho phép tắt hẳn hiệu ứng mờ dù daSuDung/nhanSapDienRa có giá trị — dùng ở tab "ĐANG CÓ"/"SẮP
    /// CÓ" (VoucherCuaToiView) nơi CẢ danh sách đã đồng nhất 1 trạng thái sẵn (toàn khả dụng hoặc
    /// toàn chưa khả dụng), mờ lúc này chỉ dư thừa. Chỉ tab "TẤT CẢ" (trộn cả 2 loại) mới cần mờ để
    /// phân biệt, giữ mặc định true cho mọi nơi khác (sheet "Chọn voucher"...) không đổi hành vi cũ.
    var applyDim: Bool = true
    /// Ép mờ dù daSuDung/nhanSapDienRa đều nil — dùng cho voucher "sắp có" loại "chưa đủ điều kiện"
    /// (không có mốc ngày cụ thể để hiện nhãn). Đi qua CHUNG biến `mo` với 2 cờ trên (2026-09-27 fix)
    /// thay vì overlay .opacity() riêng từ bên ngoài như trước — overlay riêng chỉ NHÂN thêm opacity
    /// lên khối trái vẫn đang tô primaryGradient (màu đậm), mờ trông ĐẬM HƠN hẳn card mờ kiểu
    /// textFaint (màu nhạt sẵn) dù cùng hệ số 0.55, gây cảm giác "2 độ mờ khác nhau" dù không phải bug
    /// chồng opacity. Gộp vào `mo` để left block cũng đổi màu xám textFaint đồng bộ với các card mờ khác.
    var forceMo: Bool = false
    /// "Bạc" — voucher chỉ dùng được khi khách đạt hạng này (TÍNH THEO THÁNG TRƯỚC) trở lên. Hiện LUÔN
    /// (kể cả card đã khả dụng) để nhấn mạnh giá trị của hạng — mục đích chính của HangToiThieu là làm
    /// hạng bớt "thuần trang trí", che đi nhãn này thì card không khác gì trước. Xem VoucherCuaToi.hangToiThieu.
    /// Đặt CUỐI danh sách tham số (không chen giữa) — Swift bắt buộc thứ tự argument tại nơi gọi khớp
    /// đúng thứ tự khai báo dù có default value, chen giữa đã gây lỗi biên dịch thật ở 1 nơi gọi cũ.
    var hangYeuCau: String? = nil
    /// Hướng dẫn để dùng được voucher (sheet "Chọn voucher": "Thêm 55.000đ nữa là dùng được.", "Dùng được từ 20/11."…) —
    /// vẽ TRONG thẻ, 1 dòng chữ dưới mã voucher (chủ quán 2026-11-17: để ngoài thẻ dễ nhầm sang thẻ dưới, rối mắt). Đặt cuối
    /// danh sách tham số (xem ghi chú hangYeuCau).
    var huongDan: String? = nil
    /// false = ẩn dòng mã voucher + "Đơn từ X" (sheet "Chọn voucher", chủ quán 2026-11-17: bỏ cho gọn — khách không cần gõ mã).
    var hienMa: Bool = true
    /// false = ẩn mô tả (sheet "Chọn voucher", chủ quán 2026-11-17: "nội dung lặp lại rất nhiều" — tên + khối giảm bên trái
    /// đã đủ ý, mô tả chỉ nhắc lại).
    var hienMoTa: Bool = true

    /// Card không bấm/dùng được lúc này — gộp 3 trạng thái để phần hiển thị mờ dùng chung 1 chỗ.
    private var mo: Bool { applyDim && (daSuDung || nhanSapDienRa != nil || forceMo) }

    private let leftWidth: CGFloat = 96
    private let notchSize: CGFloat = 18

    var body: some View {
        ZStack {
            HStack(spacing: 0) {
                leftBlock
                dashedDivider
                rightBlock
            }
            Circle().fill(Theme.bg).frame(width: notchSize, height: notchSize)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .offset(x: leftWidth - notchSize / 2, y: -notchSize / 2)
            Circle().fill(Theme.bg).frame(width: notchSize, height: notchSize)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .offset(x: leftWidth - notchSize / 2, y: notchSize / 2)
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.divider, lineWidth: 1))
        .opacity(mo ? 0.55 : 1)
    }

    private var leftBlock: some View {
        VStack(spacing: 4) {
            Spacer(minLength: 0)
            Text(nhanGiam)
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
            if let nhanGiamToiDa {
                Text(nhanGiamToiDa)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
        }
        .frame(width: leftWidth)
        .padding(.vertical, 16)
        .background(mo ? AnyShapeStyle(Theme.textFaint) : AnyShapeStyle(Theme.primaryGradient))
    }

    private var dashedDivider: some View {
        GeometryReader { geo in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: 0, y: geo.size.height))
            }
            .stroke(Theme.divider, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
        }
        .frame(width: 1)
    }

    private var rightBlock: some View { noiDungPhai }

    private var noiDungPhai: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                Text(ten)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                if daSuDung {
                    Text(chu("Đã sử dụng"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.textFaint)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.divider))
                } else if let nhanSapDienRa {
                    Text(nhanSapDienRa)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.primary))
                } else if daChon {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundColor(Theme.primary)
                }
            }
            if hienMoTa, let moTa, !moTa.isEmpty {
                Text(moTa)
                    .font(.system(size: 12))
                    .foregroundColor(Theme.textMuted)
                    .lineLimit(2)
            }
            if let nhanSoLan {
                Text("🔁 \(nhanSoLan)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Theme.primary)
            }
            if let hangYeuCau {
                Text(chu("🏅 Yêu cầu hạng \(hangYeuCau) trở lên"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Theme.primary)
            }
            if hienMa { Spacer(minLength: 4) }
            if hienMa {
                HStack(spacing: 6) {
                    Image(systemName: "tag.fill").font(.system(size: 10)).foregroundColor(Theme.primary)
                    Text(ma)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(Theme.primary)
                    Spacer()
                    if let donToiThieu, donToiThieu > 0 {
                        Text(chu("Đơn từ \(formatTien(donToiThieu))"))
                            .font(.system(size: 10))
                            .foregroundColor(Theme.textFaint)
                    }
                }
            }
            // 17/11/2026: hướng dẫn nằm trong thẻ, chỉ 1 dòng chữ (bản dải nền màu bị chê "xấu lắm").
            if let huongDan, !huongDan.isEmpty {
                Text(huongDan)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(Theme.xuTangChu)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }
        .padding(12)
        // Không dòng mã (sheet "Chọn voucher"): gom nội dung vào giữa, thẻ thấp hơn — 17/11/2026 chủ quán: "hơi trống".
        .frame(maxWidth: .infinity, minHeight: hienMa ? 88 : 76, alignment: hienMa ? .topLeading : .leading)
    }
}

/// Biểu tượng vé voucher nhỏ (giống khối trái VoucherTicketCard: nền chủ đạo, mép phải răng cưa + 2 khía tròn), số tiền
/// nằm bên trong — thẻ "Điểm tích luỹ" thay ảnh rương (chủ quán 22/12/2026: điểm đầu tháng sau thành voucher).
struct VeVoucherIcon: View {
    let nhan: String
    var cao: CGFloat = 66

    var body: some View {
        let khia: CGFloat = 18
        Text(nhan)
            .font(.system(size: 22, weight: .heavy, design: .rounded)).monospacedDigit()
            .foregroundColor(.white)
            .lineLimit(1).minimumScaleFactor(0.45)
            .padding(.leading, 8).padding(.trailing, 10)
            .frame(maxWidth: .infinity).frame(height: cao)
            .background(Theme.primaryGradient)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(alignment: .trailing) {
                Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 0, y: cao - khia)) }
                    .stroke(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .frame(width: 1.5, height: cao - khia)
            }
            .overlay {
                ZStack {
                    Circle().frame(width: khia, height: khia)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .offset(x: khia / 2, y: -khia / 2)
                    Circle().frame(width: khia, height: khia)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .offset(x: khia / 2, y: khia / 2)
                }
                .blendMode(.destinationOut)
            }
            .compositingGroup()
    }
}

/// Ảnh vàng (ví Xu) có số chữ vàng ánh kim nằm trong khung trắng — cùng kiểu vé voucher thẻ tích luỹ (chủ quán
/// 22/12/2026 "cho đồng bộ"). tamY/rong/cao: vị trí khung trắng theo tỉ lệ ảnh.
struct SoTrenAnhVang: View {
    let anh: String
    let tiLe: CGFloat
    let chu: String
    var tamY: CGFloat = 0.5
    var rong: CGFloat = 0.38
    var cao: CGFloat = 0.34
    /// Màu chữ (trên → dưới). Mặc định vàng; vé bạc/đồng ở bục Bảng xếp hạng truyền màu riêng.
    var mau: [Color] = SoTrenAnhVang.vang

    static let vang = [Color(red: 0.83, green: 0.65, blue: 0.17), Color(red: 0.66, green: 0.47, blue: 0.10), Color(red: 0.43, green: 0.29, blue: 0.05)]
    static let bac = [Color(red: 0.56, green: 0.58, blue: 0.62), Color(red: 0.38, green: 0.40, blue: 0.44), Color(red: 0.22, green: 0.23, blue: 0.26)]
    static let dong = [Color(red: 0.76, green: 0.47, blue: 0.25), Color(red: 0.58, green: 0.33, blue: 0.15), Color(red: 0.38, green: 0.20, blue: 0.08)]

    var body: some View {
        Image(anh)
            .resizable().aspectRatio(contentMode: .fit)
            .frame(maxWidth: 300)
            .aspectRatio(tiLe, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    Text(chu)
                        .font(.system(size: geo.size.height * cao * 0.62, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundStyle(LinearGradient(colors: mau, startPoint: .top, endPoint: .bottom))
                        .shadow(color: .white.opacity(0.9), radius: 0, y: 1)
                        .shadow(color: (mau.last ?? .black).opacity(0.35), radius: 1.5, y: 1)
                        .lineLimit(1).minimumScaleFactor(0.4)
                        .frame(width: geo.size.width * rong, height: geo.size.height * cao)
                        .position(x: geo.size.width / 2, y: geo.size.height * tamY)
                }
            }
            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }
}
