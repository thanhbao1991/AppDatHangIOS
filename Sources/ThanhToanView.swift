import SwiftUI
import UIKit
import Photos

/// Thay hẳn WebView nhúng trang HTML backend (lag, xem incident cũ) — tự vẽ QR native bằng
/// SwiftUI, giống cách AppQuanLyIOS làm: chỉ xin ẢNH PNG đã vẽ sẵn qua /api/HoaDon/bill-qr (cùng
/// BankQrConfig, không tự build VietQR payload ở Swift). Amount/addInfo/STK/tên TK LUÔN lấy từ
/// ThanhToanInfoDto mỗi lần mở màn hình — đổi STK ở backend là app tự cập nhật, không cần build
/// lại app. Bỏ nút "Chuyển khoản qua X" (deep link dl.vietqr.io) — độ tin cậy phụ thuộc app ngân
/// hàng có support hay không, ngoài tầm kiểm soát của mình (xem thảo luận session). Thay bằng nút
/// tải ảnh QR về máy — khách tự mở app ngân hàng bất kỳ rồi quét từ Ảnh, luôn hoạt động vì QR tự
/// chứa đủ thông tin (không phụ thuộc integration riêng như Zalo Pay).
/// Dòng nhắc NGAY DƯỚI mọi mã QR chuyển khoản (thanh toán đơn, chi tiết đơn, nạp Xu) — cùng câu với
/// BankQrConfig.NhacGiuNoiDungCk bên backend/Desktop. SePay tự thu/tự cộng Xu nhờ mã trong nội dung CK.
struct NhacGiuNoiDungCk: View {
    var body: some View {
        Text(NoiDung.text("qrNhacNoiDung"))
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(Theme.danger)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 300)
    }
}

struct ThanhToanView: View {
    let hoaDonId: String
    /// Chế độ trả công nợ (13/11/2026, mở từ màn Công nợ hiện tại): truyền tổng nợ đang hiện cho khách.
    /// hoaDonId là đơn nợ mới nhất — backend tự cộng mọi khoản nợ khác vào số tiền + nội dung QR
    /// (GetThanhToanInfoAsync), SePay tự gạch nợ toàn bộ khi khách chuyển đúng tổng (OtherCleared).
    var tongNo: Double? = nil
    let onDone: () -> Void

    private var laTraNo: Bool { tongNo != nil }

    @State private var info: ThanhToanInfoDto?
    @State private var qrImage: UIImage?
    @State private var qrFailed = false
    @State private var errorMessage: String?
    @State private var saveMessage: String?
    @State private var dangDoiTienMat = false
    @State private var tieuDeThongBao = "Lưu ảnh"

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let info {
                    content(for: info)
                } else if let errorMessage {
                    VStack(spacing: 12) {
                        Text(errorMessage)
                            .foregroundColor(Theme.danger)
                            .multilineTextAlignment(.center)
                        Button(chu("Thử lại")) { Task { await load() } }
                            .buttonStyle(.gradientProminent)
                    }
                    .padding(.top, 60)
                } else {
                    VStack(spacing: 12) {
                        ProgressView().scaleEffect(1.3)
                        Text(chu("Đang tải thông tin thanh toán..."))
                            .font(.system(size: 13)).foregroundColor(Theme.textMuted)
                    }
                    .padding(.top, 100)
                }
            }
            .padding(.vertical, 20).padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            // 09/11/2026: nội dung trong thẻ TK trên nền xám (đồng bộ toàn app).
            .tkThe(dem: 0)
            .tkManHinh()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .navigationTitle(laTraNo ? "Thanh toán công nợ" : "Thanh toán")
        .navigationBarTitleDisplayMode(.inline)
        // Bỏ nút back hệ thống (feedback 2026-09-28) — back sẽ pop về CheckoutView (giỏ đã clear(),
        // hiện trống, trải nghiệm tệ). Chỉ còn đúng 1 lối ra: nút "Xong, xem đơn hàng" gọi onDone()
        // để về đúng tab Đơn hàng. Chế độ trả nợ thì giữ back (về lại màn Công nợ là đúng).
        .navigationBarBackButtonHidden(!laTraNo)
        .task { await load() }
        .popupHost { host in
            host.alert(tieuDeThongBao, isPresented: Binding(get: { saveMessage != nil }, set: { if !$0 { saveMessage = nil } })) {
                Button(chu("OK")) { saveMessage = nil }
            } message: {
                Text(saveMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private func content(for info: ThanhToanInfoDto) -> some View {
        // 17/11/2026 (chủ quán: app gọn gàng): bỏ 2 dòng cảm ơn, chỉ còn 1 câu mời quét.
        // Đổi bố cục (feedback 2026-09-28): thêm câu mời NGAY TRÊN mã QR, số tiền chuyển XUỐNG DƯỚI
        // mã QR (trước đây số tiền nằm trên, ngay dưới lời cảm ơn).
        Text(chu("Quét mã QR để thanh toán")).font(.system(size: 15, weight: .medium)).foregroundColor(Theme.textMuted)

        Group {
            if let qrImage {
                Image(uiImage: qrImage)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 240, height: 240)
                    .padding(12)
                    .background(Color.white)
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.divider))
            } else if qrFailed {
                VStack(spacing: 10) {
                    Text(chu("Không tải được ảnh QR, mạng có thể đang chậm."))
                        .font(.system(size: 13)).foregroundColor(Theme.textMuted).multilineTextAlignment(.center)
                    Button(chu("Thử tải lại")) { Task { await loadQr(for: info) } }
                        .buttonStyle(.gradientProminent)
                }
                .frame(width: 240, height: 240)
                .padding(12)
                .background(Theme.bg)
                .cornerRadius(12)
            } else {
                ProgressView().frame(width: 240, height: 240)
            }
        }
        NhacGiuNoiDungCk()

        Text(formatVnd(info.amount)).font(.system(size: 32, weight: .bold))

        // Số QR có thể lớn hơn tổng nợ: backend gộp cả đơn đang giao chưa trả (TongDonKhacDangGiao).
        if let tongNo, info.amount > tongNo + 0.5 {
            Text(chu("Đã gồm \(formatVnd(info.amount - tongNo)) của đơn đang giao"))
                .font(.system(size: 13)).foregroundColor(Theme.textMuted)
                .multilineTextAlignment(.center).frame(maxWidth: 300)
        }

        Button(chu("⬇️ Tải mã QR về máy")) { saveQrToPhotos() }
            .buttonStyle(.gradientProminent)
            .frame(maxWidth: 320)
            .disabled(qrImage == nil)

        if laTraNo {
            Text(chu("Công nợ tự gạch sau vài giây."))
                .font(.system(size: 13)).foregroundColor(Theme.textMuted)
                .multilineTextAlignment(.center).frame(maxWidth: 300)
        }

        // "onDone" từng bị KHAI BÁO nhưng KHÔNG NƠI NÀO GỌI (bug thật, phát hiện 2026-09-28) — khách
        // xem/lưu QR xong chỉ có nút back hệ thống, pop về đúng route TRƯỚC route .thanhToan trên
        // stack (CheckoutView nếu vừa đặt hàng xong, cart đã clear() nên hiện trống — trải nghiệm tệ).
        // Bấm "Xong" gọi onDone() thật để về tab Đơn hàng (xem MainTabView: onDone luôn set
        // selectedTab=.donHang + path=[], KHÔNG bao giờ tới trang chi tiết đơn hàng).
        Button(laTraNo ? "Xong" : "Xong, xem đơn hàng") { onDone() }
            .buttonStyle(.bordered)
            .tint(Theme.primary)
            .frame(maxWidth: 320)

        // 18/12/2026: app bỏ chọn hình thức (luôn QR) — khách muốn trả tiền mặt bấm đây, đơn đổi sang
        // "Thanh toán khi nhận hàng" rồi về tab Đơn hàng.
        if !laTraNo {
            Button {
                Task { await doiSangTienMat() }
            } label: {
                HStack(spacing: 6) {
                    if dangDoiTienMat { ProgressView().scaleEffect(0.8) } else { Image(systemName: "banknote") }
                    Text(chu("Thanh toán sau"))
                }
            }
            .buttonStyle(.bordered)
            .tint(Theme.success)
            .frame(maxWidth: 320)
            .disabled(dangDoiTienMat)
        }
    }

    private func doiSangTienMat() async {
        dangDoiTienMat = true
        defer { dangDoiTienMat = false }
        let r = await APIClient.shared.doiSangTienMat(hoaDonId: hoaDonId)
        if r.success { onDone() } else {
            tieuDeThongBao = "Thanh toán sau"
            saveMessage = r.message ?? "Không đổi được, vui lòng thử lại."
        }
    }

    private func formatVnd(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "."
        formatter.maximumFractionDigits = 0
        return (formatter.string(from: NSNumber(value: amount)) ?? "\(Int(amount))") + " đ"
    }

    private func load() async {
        errorMessage = nil
        let env = await APIClient.shared.getThanhToanInfo(hoaDonId: hoaDonId)
        guard env.isSuccess, let data = env.data else {
            errorMessage = env.message ?? "Không tải được thông tin thanh toán."
            return
        }
        info = data
        await loadQr(for: data)
    }

    private func loadQr(for info: ThanhToanInfoDto) async {
        qrFailed = false
        qrImage = nil
        let data = await APIClient.shared.getBillQrImage(amount: info.amount, addInfo: info.billAddInfo)
        qrImage = data.flatMap { UIImage(data: $0) }
        qrFailed = qrImage == nil
    }

    private func saveQrToPhotos() {
        guard let qrImage else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async {
                    tieuDeThongBao = "Lưu ảnh"; saveMessage = "Chưa có quyền lưu ảnh — vào Cài đặt > Đenn Coffee > Ảnh để cấp quyền."
                }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: qrImage)
            }) { success, _ in
                DispatchQueue.main.async {
                    tieuDeThongBao = "Lưu ảnh"; saveMessage = success ? "Đã lưu mã QR vào Ảnh." : "Lưu ảnh thất bại, vui lòng thử lại."
                }
            }
        }
    }
}
