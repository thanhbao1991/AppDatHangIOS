import SwiftUI
import CoreLocation

/// Bước 2 = trang "Thanh toán" sau khi khách bấm "Đặt hàng" ở tab Giỏ hàng (GioHangView) — trình bày
/// theo bố cục Shopee: header tự vẽ (ẩn navbar hệ thống), thanh địa chỉ gọn có thể bung ra sửa, card
/// "Dùng Xu", card "Hình thức thanh toán" (ẩn nếu Xu trả đủ), card "Chi tiết thanh toán" (tổng tiền
/// hàng/phí ship/giảm giá Xu/tổng thanh toán), card Ghi chú, cuối cùng là thanh Tổng cộng + nút Đặt
/// hàng cố định dưới cùng.
struct CheckoutView: View {
    @EnvironmentObject var cart: CartStore
    /// Vẽ lại khi món pha kèm đổi / hết giờ (giá dòng giỏ tính sống theo PhaKemBang).
    @ObservedObject private var phaKem = PhaKemStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @Binding var path: [HomeRoute]
    @Binding var selectedTab: AppTab
    /// Shipper đặt "Mua hộ" (nút ở Giỏ hàng) — khoá Nhận tại quán, giảm 5% hoặc voucher nếu lớn hơn
    /// (khớp DatHangService.DatMonAsync). Server tự kiểm tra lại tài khoản shipper.
    var muaHo = false

    @State private var diaChi = ""
    /// Cảnh báo từ server khi voucher đã chọn KHÔNG áp dụng được (đơn vẫn tạo thành công, chỉ không
    /// giảm giá) — vd voucher hiện trong danh sách lúc CHƯA có đơn nên không kiểm được chính xác giỏ
    /// hàng (UpsizeMonMoi cần biết dòng hàng cụ thể). Phải xem xong mới điều hướng đi tiếp, tránh
    /// khách không biết vì sao không được giảm giá.
    @State private var voucherWarning: String?
    /// Giỏ bớt món sau khi chọn voucher làm phần dư mất nhiều hơn lúc khách đồng ý → hỏi lại trước khi đặt.
    @State private var hoiDu: Voucher?
    @State private var showXacNhan = false
    @State private var pendingNavigationAfterOrder: (() -> Void)?
    @State private var savedDiaChi: [DiaChiKhachHang] = []
    @State private var loading = false
    @State private var error = ""
    @State private var clientOrderId: String?

    @State private var coord: CLLocationCoordinate2D?
    @State private var locError = ""
    @State private var ship: UocTinhShip?
    /// true trong lúc gọi API ước tính ship — riêng, vì applyCoord còn được gọi từ
    /// nhiều chỗ khác (chọn địa chỉ đã lưu, kéo ghim bản đồ, đổi giỏ hàng, tự xin định vị lúc vào
    /// trang) cũng cần feedback đang tải.
    @State private var estimatingShip = false
    /// Địa chỉ khách tự gõ tay trước đây KHÔNG có toạ độ nên bị tính ship = miễn phí bất kể xa gần —
    /// geocode thử khi rời focus ô nhập, xem geocodeTypedAddressIfNeeded().
    @State private var geocodingTyped = false
    /// true = tra toạ độ từ chữ KHÔNG ra chỗ cụ thể (17/12/2026: bản đồ từng trả "tâm thị trấn" làm ghim sai
    /// 3 km) → nhắc khách chạm bản đồ chọn chỗ; chưa chọn thì đơn không kèm toạ độ.
    @State private var chuaTimThay = false
    /// Không ra số nhà → bản đồ vẫn mở ở đường đó (đầu hẻm / giữa đường), không ghim (chủ quán 18/12/2026).
    @State private var tamNhin: CLLocationCoordinate2D?
    /// Đầu hẻm ("Hẻm 105 Lê Duẩn" ≈ số 105) → ghim mờ 50%, khách vẫn phải chạm chọn nhà (19/12/2026).
    @State private var dauHem: CLLocationCoordinate2D?
    @State private var hienChonDiem = false

    /// true = "Nhận tại quán" (bỏ qua địa chỉ/GPS/phí ship), false = "Giao tận nơi" (mặc định).
    @State private var nhanTaiQuan = false
    /// Dòng địa chỉ đang chọn: id địa chỉ đã lưu / "custom" (nhập tay). dangSua = đang sửa chữ ngay trên dòng đó.
    @State private var chonKey = ""
    @State private var dangSua = false

    /// true = khách tự đặt ghim (kéo ghim hoặc bấm "Dùng vị trí hiện tại") cho địa chỉ đang chọn — chỉ
    /// khi đó backend mới cập nhật toạ độ của địa chỉ đã lưu. Đổi/chọn địa chỉ khác thì reset về false.
    @State private var ghimDoKhach = false

    /// Hình thức thanh toán khách chọn — KHÔNG có schema riêng ở backend, chỉ gắn tiền tố vào GhiChu
    /// cho nhân viên biết trước (xem datHang()). Mặc định COD nếu chưa từng đặt lần nào, còn lại nhớ
    /// đúng lựa chọn lần đặt gần nhất (Prefs.hinhThucThanhToan).
    @State private var hinhThucThanhToan: HinhThucThanhToan = HinhThucThanhToan(rawValue: Prefs.hinhThucThanhToan ?? "") ?? .codTraKhiNhanHang

    @State private var gioMoBan: GioMoBanDto?

    @State private var tenDuongs: [TenDuong] = []
    @FocusState private var diaChiFocused: Bool

    // Voucher + Xu: 2026-09-27 chuyển lựa chọn hẳn LÊN CartStore, chọn NGAY tại tab Giỏ hàng (tham
    // khảo Long Châu) — trang Thanh toán KHÔNG còn cho sửa nữa, chỉ đọc lại state đó để tính tổng tiền
    // và hiện dòng tóm tắt "Giảm giá voucher"/"Dùng Xu" trong chiTietThanhToanCardContent (muốn đổi
    // voucher/Xu phải quay lại tab Giỏ hàng).
    private var soDu: Double { cart.soDuXu }
    private var tongTienHang: Double { cart.totalPrice }
    private var phiShip: Double { nhanTaiQuan ? 0 : (ship?.phiShip ?? 0) }
    private var voucherGiamChon: Double { cart.voucherGiam() }
    private var giam5MuaHo: Double { muaHo ? cart.giamMuaHo(tongTienHang: tongTienHang) : 0 }
    /// Mua hộ: voucher chỉ dùng khi giảm NHIỀU hơn 5% (bằng nhau lấy 5%, voucher để dành) — cùng luật server.
    private var dungVoucher: Bool { voucherGiamChon > 0 && voucherGiamChon > giam5MuaHo }
    private var voucherGiam: Double { dungVoucher ? voucherGiamChon : 0 }
    private var muaHoGiam: Double { dungVoucher ? 0 : giam5MuaHo }
    private var tongCanTra: Double { tongTienHang - voucherGiam - muaHoGiam + phiShip }

    private var xacNhanRows: [(icon: String, label: String, value: String)] {
        var rows: [(String, String, String)] = [("🧋", chu("Số lượng"), "\(cart.totalCount) ly")]
        if muaHo {
            rows.append(("🛍️", chu("Loại đơn"), chu("Mua hộ — nhận tại quán")))
            if muaHoGiam > 0 { rows.append(("🏷️", chu("Giảm Mua hộ 5%"), "-" + formatTien(muaHoGiam))) }
            if voucherGiam > 0 { rows.append(("🎟️", chu("Giảm voucher"), "-" + formatTien(voucherGiam))) }
        } else if nhanTaiQuan {
            rows.append(("🏪", chu("Nhận hàng"), chu("Nhận tại quán")))
        } else {
            rows.append(("📍", chu("Giao đến"), diaChi.trimmingCharacters(in: .whitespaces)))
            rows.append(("🛵", chu("Phí ship"), phiShip <= 0 ? chu("Miễn phí") : formatTien(phiShip)))
        }
        if soTienDungXu > 0 { rows.append(("🪙", chu("Dùng Xu"), "-" + formatTien(soTienDungXu))) }
        if traDu && soTienDungXu <= 0 {
            if !muaHo { rows.append(("🎟️", chu("Giảm voucher"), "-" + formatTien(voucherGiam))) }
        } else {
            let httt: String = traDu ? chu("Đã trả bằng Xu") : (hinhThucThanhToan == .codTraKhiNhanHang ? chu("Khi nhận hàng") : chu("Chuyển khoản QR"))
            rows.append(("💳", chu("Thanh toán"), httt))
        }
        rows.append(("💰", chu("Cần trả"), formatTien(conLaiPhaiTra)))
        return rows
    }

    private var xacNhanSheet: some View {
        VStack(spacing: 0) {
            Text(muaHo ? chu("Xác nhận Mua hộ") : chu("Xác nhận đặt hàng"))
                .font(.headline)
                .padding(.top, 24)
                .padding(.bottom, 16)
            VStack(spacing: 14) {
                ForEach(Array(xacNhanRows.enumerated()), id: \.offset) { _, r in
                    HStack(alignment: .top, spacing: 8) {
                        Text(r.icon)
                        Text(r.label).foregroundStyle(.secondary)
                        Spacer(minLength: 12)
                        Text(r.value)
                            .fontWeight(r.label == chu("Cần trả") ? .bold : .medium)
                            .multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                }
            }
            .padding(.horizontal, 24)
            Spacer(minLength: 20)
            HStack(spacing: 12) {
                Button { showXacNhan = false } label: {
                    Text(chu("Kiểm tra lại")).fontWeight(.semibold).frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 12))
                Button {
                    showXacNhan = false
                    Task { await datHang() }
                } label: {
                    Text(nutDatText).fontWeight(.bold).frame(maxWidth: .infinity)
                }
                .buttonStyle(.gradientProminent)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
        }
        .presentationDetents([.height(CGFloat(190 + xacNhanRows.count * 36))])
        .presentationDragIndicator(.visible)
    }

    /// Trần 50% (thêm 2026-09-23, chặn farm "đơn thành công +1 lượt quay" bằng Xu trả đủ 100%) đã BỎ
    /// theo yêu cầu 2026-09-27 — khớp DatHangService.DatMonAsync bên backend, Xu giờ trả được tối đa
    /// 100% đơn.
    private var soTienDungXu: Double { cart.dungXu ? min(soDu, tongCanTra) : 0 }
    private var conLaiPhaiTra: Double { tongCanTra - soTienDungXu }
    /// Xu và/hoặc voucher trả đủ 100% đơn (29/12/2026: trước chỉ xét Xu → voucher trả hết vẫn mở màn quét mã 0đ) — ẩn hẳn card Hình thức thanh toán (không còn gì phải chọn COD/QR nữa) và
    /// điều hướng sau khi đặt giống COD (không có QR để quét vì không còn tiền phải chuyển khoản).
    private var traDu: Bool { tongTienHang > 0 && conLaiPhaiTra <= 0 }

    var body: some View {
        VStack(spacing: 0) {
            header
            List {
                cardRow(topExtra: 6) { diaChiSection }
                if !traDu {
                    cardRow { cardBox { thanhToanCardContent } }
                }
                cardRow { cardBox { donHangCardContent } }
                cardRow { cardBox { chiTietThanhToanCardContent } }
            }
            .cardListBackground()
            bottomBar
        }
        .toolbar(.hidden, for: .navigationBar)
        .popupHost { host in
            host
                .alert(chu("Lưu ý về voucher"), isPresented: Binding(get: { voucherWarning != nil }, set: { if !$0 { voucherWarning = nil } })) {
                    Button(chu("Đã hiểu")) {
                        voucherWarning = nil
                        pendingNavigationAfterOrder?()
                        pendingNavigationAfterOrder = nil
                    }
                } message: {
                    Text(voucherWarning ?? "")
                }
                .sheet(isPresented: $showXacNhan) { xacNhanSheet }
        }
        .popupHost { host in
            host.hoiVoucherDu($hoiDu, tienDu: cart.tienDuVoucher, deDanh: { v in
                guard v.canhBaoDu?.hanCuoi == true else { cart.chonVoucher(nil); return }
                if !path.isEmpty { path.removeLast() }
            }, vanDung: { v in
                cart.chonVoucher(v)
                // Chờ hộp hỏi đóng xong mới mở bảng xác nhận (2 cửa sổ chồng nhau lúc đang đóng thì bảng sau không lên).
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showXacNhan = true }
            })
        }
        .task { await phaKem.chay() }
        // Khách rời app (tìm địa chỉ, chuyển khoản…) rồi quay lại đặt tiếp: kiểm lại voucher đang chọn còn dùng được không.
        .onChange(of: scenePhase) { phase in if phase == .active { Task { await cart.loadUuDaiIfNeeded() } } }
        .task {
            // Shipper mặc định "Nhận tại quán" (26/10) — địa chỉ mặc định của shipper là nhãn "App Shipping"
            // vô nghĩa, trước đây shipper để nguyên mà bấm đặt giao tận nơi. Vẫn đổi sang giao được.
            if muaHo || cart.laShipper { nhanTaiQuan = true }
            async let gioMoBanTask: GioMoBanDto? = APIClient.shared.getGioMoBan()
            await loadDiaChi()
            await loadTenDuong()
            // Voucher thường vừa tải ở tab Giỏ hàng (loadUuDaiIfNeeded bỏ qua nếu mới trong 60 giây); đứng lâu ở giỏ rồi mới
            // sang đây thì tải lại để không áp voucher đã hết.
            await cart.loadUuDaiIfNeeded()
            gioMoBan = await gioMoBanTask
            // Địa chỉ là bắt buộc (chọn địa chỉ đã lưu hoặc nhập tay) — vào trang tự chọn địa chỉ mặc
            // đã lưu nếu có; vị trí hiện tại chỉ dùng khi khách bấm nút.
            if !nhanTaiQuan {
                await tinhShip()
                await apDungDiaChiMacDinh()
            }
        }
    }

    // MARK: - Header tự vẽ (thay navbar hệ thống — khớp bố cục Shopee: nền trắng, back bên trái, tiêu
    // đề giữa màu đen thay vì thanh xanh brand như các trang khác).

    private var header: some View {
        ZStack {
            Text(muaHo ? chu("Mua hộ") : chu("Thanh toán")).font(.system(size: 17, weight: .bold)).foregroundColor(.primary)
            HStack {
                Button {
                    if !path.isEmpty { path.removeLast() }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(Theme.primary)
                        .frame(width: 44, height: 44, alignment: .center)
                }
                Spacer()
            }
        }
        // Icon căn .center trong ô 44x44 (trước .leading khiến icon dính sát mép trái, cộng padding
        // ngang 4 quá mỏng — feedback 2026-09-27 "nút back lệch sát mép") + tăng padding ngang lên 8.
        .padding(.horizontal, 8)
        .frame(height: 44)
        .background(Color.white)
        .overlay(Rectangle().fill(Theme.divider).frame(height: 1), alignment: .bottom)
    }

    // MARK: - Thẻ địa chỉ — toggle Giao tận nơi/Nhận tại quán, luôn mở sẵn để khách thấy ghim bản đồ

    private var diaChiSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if muaHo {
                // Mua hộ luôn nhận tại quán — không cho chọn giao tận nơi.
                HStack(spacing: 8) {
                    Image(systemName: "bag.fill").foregroundColor(Theme.primary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(chu("Mua hộ — nhận tại quán")).font(.system(size: 15, weight: .bold)).foregroundColor(.primary)
                        Text(NoiDung.text("muaHoGiam"))
                            .font(.system(size: 12)).foregroundColor(Theme.textMuted)
                    }
                }
            } else {
                Picker("", selection: $nhanTaiQuan) {
                    Text(chu("Giao tận nơi")).tag(false)
                    Text(chu("Nhận tại quán")).tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: nhanTaiQuan) { nhan in
                    if !nhan { Task { await tinhShip() } }
                }

                if nhanTaiQuan { pickupContent } else { addressContent }
            }
        }
        // Nội dung Mua hộ ngắn hơn segmented picker — kéo full width cho bằng các card bên dưới.
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        // 09/11/2026: cùng kiểu thẻ TK (bo 18, bóng nhẹ, không viền) như các thẻ khác.
        .background(
            RoundedRectangle(cornerRadius: TK.bo, style: .continuous)
                .fill(Color.white)
                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
        )
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    /// Chọn "Nhận tại quán": không cần địa chỉ/GPS/phí ship — KHÔNG mở quà Xu ngay ở đây nữa (trước
    /// đây bấm mở luôn lúc đặt, nay chỉ báo trước để khách biết, quà thật sự mở sau khi đơn hoàn
    /// thành — tránh khách "ăn quà" xong huỷ đơn/không tới lấy).
    private var pickupContent: some View {
        HStack(spacing: 6) {
            Image(systemName: "mappin.and.ellipse").font(.system(size: 13)).foregroundColor(Theme.primary)
            Text(NoiDung.text("tangLuotQuaKhiHoanThanh"))
                .font(.system(size: 13)).foregroundColor(Theme.textMuted)
        }
    }

    private func diaChiRow(icon: String, text: String, chon: Bool, loading: Bool = false,
                            editing: Bool = false, coTheSua: Bool = false,
                            batDauSua: @escaping () -> Void = {}, action: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 13))
            if editing {
                TextField(chu("Nhập địa chỉ giao hàng..."), text: $diaChi, axis: .vertical)
                    .font(.system(size: 13))
                    .tint(Theme.primary)
                    .focused($diaChiFocused)
                    .onAppear { diaChiFocused = true }
                    .onSubmit { diaChiFocused = false }
                    .onChange(of: diaChi) { _ in
                        // Đang gõ → toạ độ cũ không còn khớp chữ, bỏ để geocode lại khi xong.
                        guard diaChiFocused else { return }
                        coord = nil; tamNhin = nil; dauHem = nil
                        chuaTimThay = false
                        ghimDoKhach = false
                    }
            } else {
                Text(text).font(.system(size: 13)).lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if editing {
                Button { luuDiaChi() } label: {
                    Text(chu("Lưu")).font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Theme.primary).foregroundColor(.white)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            } else if loading {
                ProgressView().scaleEffect(0.8)
            } else if chon && coTheSua && !editing {
                Button(action: batDauSua) {
                    Image(systemName: "pencil").font(.system(size: 14))
                        .padding(.horizontal, 6).padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                Image(systemName: "checkmark.circle.fill").font(.system(size: 14))
            } else if chon {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 14))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        // 09/11/2026: cùng kiểu ô địa chỉ ở tab Tài khoản — nền xám nhạt, đang chọn tô màu + viền nhạt.
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(chon ? Theme.primaryTint : Theme.bg))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(chon ? Theme.primary.opacity(0.5) : Color.clear))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { if !editing { action() } }
        .foregroundColor(chon ? Theme.primary : Theme.textMuted)
    }

    /// Bấm Lưu: dùng cho đơn này + ghi vào sổ địa chỉ (sửa dòng đã lưu, hoặc thêm mới nếu là GPS/nhập tay).
    private func luuDiaChi() {
        Task { await luuDiaChiAsync() }
    }

    private func luuDiaChiAsync() async {
        let text = diaChi.trimmingCharacters(in: .whitespaces)
        dangSua = false
        diaChiFocused = false
        guard !text.isEmpty else { return }
        await geocodeTypedAddressIfNeeded()
        if let cu = savedDiaChi.first(where: { $0.id == chonKey }) {
            _ = await APIClient.shared.suaDiaChi(cu.id, diaChi: text)
            await loadDiaChi()
            chonKey = cu.id
        } else {
            let r = await APIClient.shared.themDiaChi(text)
            await loadDiaChi()
            if r.success, let moi = savedDiaChi.first(where: { $0.diaChi == text }) { chonKey = moi.id }
        }
        diaChi = text
    }

    /// Chữ địa chỉ đang gõ khác bản đã lưu (thêm mới / sửa dở chưa bấm Lưu).
    private var diaChiChuaLuu: Bool {
        let text = diaChi.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return false }
        if let cu = savedDiaChi.first(where: { $0.id == chonKey }) { return cu.diaChi != text }
        return chonKey == "custom"
    }

    /// Chạm bản đồ: đang thêm/sửa địa chỉ mà chưa bấm Lưu thì tự lưu trước (chủ quán 17/12/2026), rồi mở
    /// màn chọn điểm tại địa chỉ đang chọn.
    private func moChonDiem() {
        Task {
            if dangSua || diaChiChuaLuu { await luuDiaChiAsync() }
            hienChonDiem = true
        }
    }

    private func ketThucSua() {
        guard dangSua else { return }
        dangSua = false
        Task { await geocodeTypedAddressIfNeeded() }
    }

    /// Gợi ý tên đường — hiện NGAY dưới dòng địa chỉ đang gõ.
    @ViewBuilder private var diaChiSuggestionsBox: some View {
        if dangSua && !diaChiSuggestions.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(diaChiSuggestions, id: \.self) { ten in
                    Button { selectTenDuong(ten) } label: {
                        Text(ten)
                            .font(.system(size: 13))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 10).padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    if ten != diaChiSuggestions.last { Divider() }
                }
            }
            .background(Theme.primaryTint.opacity(0.5))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var addressContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 6) {
                ForEach(savedDiaChi.sorted { $0.isDefault && !$1.isDefault }) { d in
                    let chon = chonKey == d.id
                    diaChiRow(icon: d.isDefault ? "star.fill" : "mappin",
                              text: chon ? diaChi : d.diaChi, chon: chon,
                              editing: dangSua && chon, coTheSua: true,
                              batDauSua: { dangSua = true }) {
                        Task { await chonDiaChiLuu(d) }
                    }
                    if dangSua && chon { diaChiSuggestionsBox }
                }
                diaChiRow(icon: "square.and.pencil",
                          text: chonKey == "custom" && !diaChi.isEmpty ? diaChi : (savedDiaChi.isEmpty ? chu("Nhập địa chỉ") : chu("Nhập địa chỉ khác")),
                          chon: chonKey == "custom",
                          editing: dangSua && chonKey == "custom", coTheSua: true,
                          batDauSua: { dangSua = true }) {
                    chonKey = "custom"
                    coord = nil; tamNhin = nil; dauHem = nil
                    chuaTimThay = false
                    ghimDoKhach = false
                    diaChi = ""; dangSua = true
                }
                if dangSua && chonKey == "custom" { diaChiSuggestionsBox }
                // Bản đồ CỦA QUÁN (17/12/2026, thay Apple Maps kéo ghim khó): ô xem trước, chạm → màn chọn điểm.
                // Ẩn tới khi khách chọn địa chỉ đã lưu / bấm "Nhập địa chỉ khác" (chủ quán 17/12). Nút "Dùng vị trí hiện
                // tại" ở đây đã bỏ (17/12): mở màn chọn điểm là tự lấy vị trí hiện tại.
                if !chonKey.isEmpty || coord != nil {
                // Nhãn "Chạm để chọn chỗ giao" giữa bản đồ đã bỏ (chủ quán 18/12/2026) — dòng chữ bên dưới là đủ.
                BanDoQuanMapView(ghim: coord, tam: tamNhin, ghimMo: dauHem, tuongTac: false, tenGhim: tenDuongDuoiGhim(diaChi))
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
                .onTapGesture { moChonDiem() }
                .task { await BanDoQuanDuLieu.shared.napNeuCan() }
                .fullScreenCover(isPresented: $hienChonDiem) {
                    ChonDiemGiaoView(batDau: coord, tam: tamNhin, ghimMo: dauHem) { c in
                        ghimDoKhach = true
                        Task { await applyCoord(c) }
                    }
                }
                Text(coord != nil
                     ? chu("Chạm bản đồ để chọn lại chỗ giao hàng")
                     : (chuaTimThay
                        // Không ra số nhà nhưng biết đường → nói rõ bản đồ đang ở đường nào (chủ quán 18/12/2026:
                        // đường sát quán trông như "lệch quán").
                        ? (tamNhin != nil ? tenDuongKhuVuc(diaChi) : nil).map { chu("Bản đồ đang ở đường \($0) — chạm để chọn đúng chỗ giao") }
                            ?? chu("Chưa tìm thấy địa chỉ trên bản đồ — chạm bản đồ để chọn chỗ giao")
                        : chu("Chạm bản đồ để chọn đúng chỗ giao hàng")))
                    .font(.system(size: 11, weight: coord == nil && chuaTimThay ? .semibold : .regular))
                    .foregroundColor(coord == nil && chuaTimThay ? Theme.danger : Theme.textMuted)
                    .padding(.horizontal, 10)
                }
            }
            .onChange(of: diaChiFocused) { focused in
                if !focused { ketThucSua() }
            }

            if !locError.isEmpty { Text(locError).font(.system(size: 12)).foregroundColor(Theme.danger) }
        }
        .onChange(of: cart.totalCount) { _ in
            Task { await tinhShip() }
        }
    }

    // MARK: - Card: Chi tiết đơn hàng (xem lại, KHÔNG sửa được ở đây — icon khoá nhắc rõ, muốn sửa
    // món phải quay lại tab Giỏ hàng, tránh nhầm 2 nơi cùng sửa được 1 giỏ hàng).

    private var donHangCardContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            TKTieuDe(icon: "cup.and.saucer.fill", mau: .brown, tieuDe: chu("Chi tiết đơn hàng")) {
                Image(systemName: "lock.fill").font(.system(size: 11)).foregroundColor(Theme.textFaint)
                Text(chu("\(cart.totalCount) ly"))
                    .font(.system(size: 12, weight: .bold)).foregroundColor(Theme.primary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Theme.primaryTint).clipShape(Capsule())
            }
            Divider()
            ForEach(Array(cart.items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider() }
                HStack(alignment: .top, spacing: 8) {
                    Text(chu("\(item.soLuong)x")).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.textMuted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(item.tenSanPham)\(bienTheSuffix(item.tenBienThe))").font(.system(size: 14)).foregroundColor(.primary)
                        if !item.toppings.isEmpty {
                            Text(item.toppings.map { $0.soLuong > 1 ? "\($0.ten) x\($0.soLuong)" : $0.ten }.joined(separator: ", "))
                                .font(.system(size: 12)).foregroundColor(Theme.primary)
                        }
                        if let ghiChu = item.ghiChu, !ghiChu.trimmingCharacters(in: .whitespaces).isEmpty {
                            Text(ghiChu).font(.system(size: 12)).italic().foregroundColor(Theme.warning)
                        }
                        if let nhan = cart.nhanPhaKem(item) {
                            // Pha kèm: giá dòng đã trừ sẵn (CartStore.thanhTien), nhãn cho khách biết vì sao rẻ hơn.
                            Text(nhan)
                                .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.danger)
                        }
                    }
                    Spacer()
                    Text(formatTien(cart.thanhTien(item))).font(.system(size: 13, weight: .semibold))
                }
            }
        }
    }

    // MARK: - Card: Hình thức thanh toán

    private var thanhToanCardContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            TKTieuDe(icon: "creditcard.fill", mau: .green, tieuDe: chu("Hình thức thanh toán")).padding(.bottom, 4)
            paymentOptionRow(.codTraKhiNhanHang, icon: "banknote", label: chu("Thanh toán khi nhận hàng"))
            Divider()
            paymentOptionRow(.chuyenKhoanQR, icon: "qrcode", label: chu("Chuyển khoản qua mã QR"))
        }
    }

    private func paymentOptionRow(_ method: HinhThucThanhToan, icon: String, label: String) -> some View {
        Button {
            hinhThucThanhToan = method
            Prefs.hinhThucThanhToan = method.rawValue
        } label: {
            HStack {
                Image(systemName: icon).foregroundColor(Theme.primary).frame(width: 24)
                Text(label).foregroundColor(.primary)
                Spacer()
                Image(systemName: hinhThucThanhToan == method ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(hinhThucThanhToan == method ? Theme.primary : Theme.divider)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Card: Chi tiết thanh toán

    private var chiTietThanhToanCardContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            TKTieuDe(icon: "doc.text.fill", mau: .orange, tieuDe: chu("Chi tiết thanh toán"))
            chiTietRow(chu("Tổng tiền hàng"), formatTien(tongTienHang))
            if muaHoGiam > 0 {
                chiTietRow(chu("Giảm Mua hộ 5%"), "-" + formatTien(muaHoGiam), color: Theme.danger)
            }
            if muaHo && voucherGiamChon > 0 && !dungVoucher {
                Text(NoiDung.text("muaHoGiuVoucher"))
                    .font(.system(size: 11)).foregroundColor(Theme.textMuted)
            }
            if voucherGiam > 0 {
                chiTietRow(chu("Giảm giá voucher"), "-" + formatTien(voucherGiam), color: Theme.danger)
            }
            if !nhanTaiQuan {
                HStack {
                    Text(chu("Phí vận chuyển")).font(.system(size: 13)).foregroundColor(Theme.textMuted)
                    Spacer()
                    HStack(spacing: 6) {
                        // phiShipGoc = phí nếu KHÔNG có ưu đãi miễn phí ly/hạng — chỉ hiện gạch ngang
                        // khi thật sự có giảm (goc > thật), tránh gạch 1 số trùng chính nó.
                        if let goc = ship?.phiShipGoc, goc > phiShip {
                            Text(formatTien(goc)).font(.system(size: 13)).foregroundColor(Theme.textMuted)
                                .strikethrough(color: Theme.textMuted)
                        }
                        if phiShip <= 0 {
                            Text(chu("Miễn phí")).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.success)
                        } else {
                            Text(formatTien(phiShip)).font(.system(size: 13)).foregroundColor(.primary)
                        }
                    }
                }
                Text(NoiDung.text("shipMienPhiGhiChu"))
                    .font(.system(size: 11)).foregroundColor(phiShip > 0 ? Theme.danger : Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if soTienDungXu > 0 {
                chiTietRow(chu("Dùng Xu"), "-" + formatTien(soTienDungXu), color: Theme.danger)
            }
            // 17/11/2026: bỏ "Tổng thanh toán" — trùng "Tổng cộng" ở thanh dưới.
        }
    }

    private func chiTietRow(_ label: String, _ value: String, bold: Bool = false, color: Color = .primary) -> some View {
        HStack {
            Text(label).font(.system(size: 13)).foregroundColor(bold ? .primary : Theme.textMuted)
            Spacer()
            Text(value).font(.system(size: bold ? 15 : 13, weight: bold ? .bold : .regular)).foregroundColor(color)
        }
    }

    // MARK: - Thanh dưới cùng: tổng tiền + nút Đặt hàng

    /// Chỉ chặn UI khi ĐÃ tải được giờ mở bán VÀ xác định là đóng cửa — chưa tải xong (gioMoBan ==
    /// nil, vd mất mạng) thì KHÔNG khoá nhầm, để server (DatMonAsync) là nơi chặn thật cuối cùng.
    private var dangDongCua: Bool { gioMoBan?.dangMoCua == false }

    private var nutDatText: String { muaHo ? chu("Mua hộ") : chu("Đặt hàng") }

    /// Lý do nút Đặt hàng bị khoá — hiện ngay dưới nút để khách biết phải làm gì.
    private var lyDoKhongDatDuoc: String? {
        if dangDongCua, let gioMoBan {
            return gioMoBan.cauDongCua
        }
        if !nhanTaiQuan && diaChi.trimmingCharacters(in: .whitespaces).isEmpty {
            return chu("Vui lòng nhập hoặc chọn địa chỉ giao hàng để đặt hàng.")
        }
        return nil
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if !error.isEmpty { Text(error).font(.system(size: 13)).foregroundColor(Theme.danger) }
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chu("Tổng cộng")).font(.system(size: 12)).foregroundColor(Theme.textMuted)
                    Text(formatTien(conLaiPhaiTra)).font(.system(size: 18, weight: .bold))
                }
                Spacer()
                // 17/11/2026: chủ quán GIỮ bảng "Xác nhận đặt hàng" — khách xem lại trước khi đặt.
                Button {
                    if dungVoucher, let v = cart.voucherCanHoiDu { hoiDu = v } else { showXacNhan = true }
                } label: {
                    if loading { ProgressView().tint(.white) } else { Text(nutDatText).fontWeight(.bold) }
                }
                .buttonStyle(.gradientProminent)
                .frame(minWidth: 140)
                .disabled(loading || lyDoKhongDatDuoc != nil)
            }
            if let lyDo = lyDoKhongDatDuoc {
                Text(lyDo)
                    .font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.danger)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(.horizontal).padding(.vertical, 12)
        .background(Color.white)
        .overlay(Rectangle().fill(Theme.divider).frame(height: 1), alignment: .top)
    }

    // MARK: - Data loading / logic

    private func loadDiaChi() async {
        savedDiaChi = await APIClient.shared.getDiaChiList()
    }

    private func apDungDiaChiMacDinh() async {
        guard let macDinh = savedDiaChi.first(where: \.isDefault) else { return }
        await chonDiaChiLuu(macDinh)
    }

    /// Địa chỉ đã lưu: có lat/long thì dùng; thiếu thì BỎ toạ độ cũ (tránh tính ship theo chỗ trước đó)
    /// rồi geocode từ chữ — không ra thì để trống, nút Đặt hàng bị khoá + báo khách chọn lại.
    private func chonDiaChiLuu(_ d: DiaChiKhachHang) async {
        dangSua = false
        chonKey = d.id
        diaChi = d.diaChi
        ghimDoKhach = false
        if let lat = d.lat, let long = d.long {
            await applyCoord(CLLocationCoordinate2D(latitude: lat, longitude: long))
        } else {
            coord = nil; tamNhin = nil; dauHem = nil
            chuaTimThay = false
            await geocodeTypedAddressIfNeeded()
        }
    }


    private func loadTenDuong() async {
        tenDuongs = await APIClient.shared.getTenDuongList()
    }

    // Logic gợi ý tên đường (tách số nhà, so khớp fragment) dùng chung qua DiaChiSuggestion.swift —
    // SettingsView (Thêm/Sửa địa chỉ tab Tài khoản) cũng dùng lại đúng hàm này.
    private var diaChiSuggestions: [String] {
        guard diaChiFocused else { return [] }
        return DiaChiSuggestion.matches(for: diaChi, in: tenDuongs)
    }

    private func selectTenDuong(_ ten: String) {
        diaChi = DiaChiSuggestion.apply(ten, to: diaChi)
    }

    private func applyCoord(_ c: CLLocationCoordinate2D) async {
        coord = c
        chuaTimThay = false
        locError = ""
        await tinhShip()
    }

    /// Phí ship cố định (xem backend ShippingFeeHelper) — toạ độ chỉ để shipper tìm đường, không ảnh hưởng phí.
    private func tinhShip() async {
        guard !nhanTaiQuan else { return }
        estimatingShip = true
        defer { estimatingShip = false }
        let result = await APIClient.shared.uocTinhShip(lat: coord?.latitude ?? 0, long: coord?.longitude ?? 0, tongTienDon: cart.totalPrice, soLuong: cart.totalCount)
        if result.isSuccess {
            ship = result.data
        } else {
            locError = result.message ?? chu("Không tính được phí ship lúc này, vui lòng thử lại.")
        }
    }

    private func geocodeTypedAddressIfNeeded() async {
        let trimmed = diaChi.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, coord == nil, !geocodingTyped else { return }
        geocodingTyped = true
        defer { geocodingTyped = false }
        chuaTimThay = false
        tamNhin = nil; dauHem = nil
        if let known = await APIClient.shared.traToaDoDiaChi(trimmed) {
            await applyCoord(CLLocationCoordinate2D(latitude: known.lat, longitude: known.long))
            return
        }
        // 17/12/2026 bỏ geocode Apple: Apple đặt sai đường ở Phước An (vd "16 Nguyễn Viết Xuân" rơi ở chợ).
        // Backend tra theo bản đồ quán; không ra thì để khách chạm bản đồ chọn chỗ giao — bản đồ mở sẵn ở đường đó.
        if let kv = await APIClient.shared.traKhuVucDiaChi(trimmed) {
            tamNhin = CLLocationCoordinate2D(latitude: kv.lat, longitude: kv.long)
            if kv.dauHem == true { dauHem = tamNhin }
        }
        chuaTimThay = true
    }

    /// Đặt hàng — hình thức thanh toán KHÔNG có field trạng thái riêng ở backend: server tự gắn tiền tố
    /// vào GhiChu từ dungVi/hinhThucThanhToan cho nhân viên biết trước, đồng thời tự trừ ví
    /// (best-effort) và biết PhuongThucThanhToanId nào khi ghi dòng trừ ví. Điều hướng sau khi đặt:
    /// Xu trả đủ hoặc chọn COD → về thẳng tab Đơn hàng; chọn QR (còn tiền phải chuyển khoản) → sang
    /// trang quét mã (ThanhToanView) NGAY — quay lại đổi 2026-09-28 sau khi thử bỏ hẳn bước này
    /// (feedback: "tôi nhầm, bấm thanh toán vẫn phải hiện mã QR"). Trang quét mã xong bấm "Xong" tự
    /// điều hướng về tab Đơn hàng qua onDone (xem MainTabView) — KHÔNG phải trang chi tiết đơn hàng.
    private func datHang() async {
        guard !cart.items.isEmpty, nhanTaiQuan || !diaChi.trimmingCharacters(in: .whitespaces).isEmpty else {
            error = chu("Vui lòng nhập địa chỉ giao hàng.")
            return
        }
        loading = true; error = ""
        defer { loading = false }
        if clientOrderId == nil { clientOrderId = UUID().uuidString }
        let items = cart.items.map { DatMonItem(sanPhamBienTheId: $0.sanPhamBienTheId, soLuong: $0.soLuong, ghiChu: $0.ghiChu, toppings: $0.toppings.map { DatMonToppingItem(toppingId: $0.id, soLuong: $0.soLuong) }, giamPhaKem: cart.lyPhaKem($0) > 0 ? $0.giamPhaKem : nil) }
        // Chỉ gửi ghi chú thật của khách — tiền tố hình thức thanh toán server tự gắn từ hinhThucThanhToan/
        // dungVi (02/11/2026, xem GhiChuThanhToanApp bên Backend), API trả về vẫn kèm emoji như cũ nên
        // DonHangKhach.hinhThucThanhToanPrefixes không đổi.
        let ghiChuKhach = cart.ghiChuDon.trimmingCharacters(in: .whitespaces)
        // Mua hộ mà 5% đã lớn hơn voucher thì không gửi voucher — để dành, khỏi bị server cảnh báo.
        let voucherId = muaHo && !dungVoucher ? nil : cart.selectedVoucher?.id
        // Chốt TRƯỚC khi gửi đơn: traDu tính sống từ giỏ + ví, đơn xong giỏ bị dọn là thành false → khách trả đủ bằng Xu vẫn
        // bị đưa sang màn "Quét mã QR để thanh toán" nguyên số tiền đơn (10–22/12/2026: 8 đơn của 1 khách). Android đã đúng.
        let canQuetMa = !traDu && hinhThucThanhToan == .chuyenKhoanQR
        let result = await APIClient.shared.datMon(
            items: items, diaChiText: nhanTaiQuan ? "" : diaChi.trimmingCharacters(in: .whitespaces), ghiChu: ghiChuKhach,
            soDienThoaiText: nil, deliveryLat: nhanTaiQuan ? nil : coord?.latitude, deliveryLong: nhanTaiQuan ? nil : coord?.longitude, ghimDoKhachChinh: !nhanTaiQuan && ghimDoKhach,
            clientOrderId: clientOrderId, nhanTaiQuan: nhanTaiQuan,
            dungVi: cart.dungXu, hinhThucThanhToan: hinhThucThanhToan.rawValue,
            voucherId: voucherId, laDatLai: cart.laDatLai, muaHo: muaHo
        )
        if result.isSuccess, let data = result.data {
            clientOrderId = nil
            cart.datDonXong(voucherDaGui: voucherId)
            // Ghi chú vừa gõ trong đơn này thành gợi ý cho lần sau (GoiYGhiChu) — bỏ bản cũ, lần mở món tới tự tải lại.
            BoNhoTam.ghiChuGoiY = nil
            QuyenThongBao.xinSauKhiDatDon()
            let navigate: () -> Void = {
                if canQuetMa {
                    path.append(.thanhToan(hoaDonId: data.id))
                } else {
                    selectedTab = .donHang
                    path = []
                }
            }
            if let warnings = result.warnings, !warnings.isEmpty {
                pendingNavigationAfterOrder = navigate
                voucherWarning = warnings.joined(separator: "\n")
            } else {
                navigate()
            }
        } else if let msg = result.message, msg.hasPrefix(PhaKemStore.tienToHetGio) {
            // Món đang pha vừa hết giờ giảm: tải lại để giá trong giỏ về giá thường, khách xem rồi bấm đặt lại.
            await PhaKemStore.shared.taiLai(batBuoc: true)
            error = String(msg.dropFirst(PhaKemStore.tienToHetGio.count))
        } else {
            error = result.message ?? chu("Đặt hàng thất bại.")
        }
    }
}

enum HinhThucThanhToan: String {
    case codTraKhiNhanHang = "COD"
    case chuyenKhoanQR = "QR"
}
