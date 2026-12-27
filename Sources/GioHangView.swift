import SwiftUI

/// Tab "Giỏ hàng" — CHỈ còn 1 card hoá đơn (chi tiết món) + nút "Đặt hàng" cố định dưới cùng, bấm mới
/// chuyển qua CheckoutView (địa chỉ + hình thức thanh toán). Tách ra từ file CheckoutView.swift cũ
/// (trước đây gộp cả 3 bước "Hoá đơn/Nhận hàng/Thanh toán" thành 1 timeline dài trong CÙNG tab) theo
/// yêu cầu tham khảo bố cục Shopee — 2 màn rõ ràng: xem giỏ trước, bấm "Đặt hàng" mới sang bước điền
/// địa chỉ/chọn thanh toán.
/// Hàng voucher CHẠM LÀ DÙNG ở Giỏ hàng (chủ quán 24/12/2026: "chọn voucher hơi lằng nhằng" — thay thẻ "Bạn có N voucher
/// dùng được" phải mở bảng rồi mới chọn). Hiện hết voucher dùng được cho giỏ này (vuốt ngang); chạm là áp, chạm lại là bỏ,
/// chạm ô khác là đổi. Voucher % ghi "-10%", KHÔNG đổi ra tiền, nhưng thứ tự vẫn xếp theo tiền giảm thật (chủ quán).
/// "Tất cả" mở VoucherPickerSheet (cả voucher chưa dùng được).
/// Ít voucher dùng được thì nối thêm voucher mồi (CartStore.vouchersMoi, 25/12/2026): nền trắng, hình hộp quà, chạm hiện cách dùng.
/// Một hàng cao 44, không tiêu đề — chủ quán: "bớt chiều cao lại, tiết kiệm không gian để khách xem lại sản phẩm".
private struct VoucherNhanhRow: View {
    @EnvironmentObject private var cart: CartStore
    let ds: [Voucher]
    let moi: [Voucher]
    let moTatCa: () -> Void
    @State private var huongDan: (ten: String, lyDo: String)?

    private static let chuCam = VeVoucherMau.chu
    private static let camChon = Color(red: 0.76, green: 0.25, blue: 0.05)
    private static let camVien = VeVoucherMau.vien
    private static let camNen = VeVoucherMau.nen

    var body: some View {
        HStack(spacing: 8) {
            ScrollViewReader { cuon in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ds) { v in oVoucher(v).id(v.id) }
                        ForEach(moi) { v in oVoucher(v, laMoi: true).id(v.id) }
                    }
                }
                // Voucher đang dùng luôn nằm trong tầm nhìn (chọn từ bảng "Tất cả", hoặc quay lại giỏ).
                .onAppear { if let id = cart.selectedVoucher?.id { cuon.scrollTo(id) } }
                .onChange(of: cart.selectedVoucher?.id) { id in
                    if let id { withAnimation { cuon.scrollTo(id) } }
                }
            }
            Button(action: moTatCa) {
                HStack(spacing: 2) {
                    Text(chu("Tất cả")).font(.system(size: 13, weight: .semibold))
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(Theme.primary)
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .frame(height: 44)
        .popupHost { host in
            host.alert(huongDan?.ten ?? "", isPresented: Binding(get: { huongDan != nil }, set: { if !$0 { huongDan = nil } })) {
                Button(chu("Đã hiểu")) {}
            } message: {
                Text(huongDan?.lyDo ?? "")
            }
        }
    }

    /// Bỏ chữ "Voucher" đầu tên ("Voucher Tích Điểm Tháng") — thừa ở hàng này, ô ngắn lại thì thấy được nhiều ô hơn.
    private func tenGon(_ v: Voucher) -> String {
        let ten = v.tenNgan ?? v.ten
        return ten.hasPrefix("Voucher ") ? String(ten.dropFirst("Voucher ".count)) : ten
    }

    private func oVoucher(_ v: Voucher, laMoi: Bool = false) -> some View {
        let daChon = cart.selectedVoucher?.id == v.id
        return Button {
            if laMoi {
                huongDan = (v.ten, cart.lyDoChuaDuDieuKien(v) ?? "Voucher này chưa áp dụng được cho giỏ hàng hiện tại.")
            } else {
                cart.selectedVoucher = daChon ? nil : v
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: laMoi ? "gift" : daChon ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .semibold))
                VStack(alignment: .leading, spacing: 0) {
                    Text(v.nhanGiamGia).font(.system(size: 14, weight: .heavy))
                    Text(tenGon(v)).font(.system(size: 11, weight: .medium))
                }
                .lineLimit(1)
            }
            .foregroundColor(daChon ? .white : Self.chuCam)
            .padding(.leading, 10).padding(.trailing, 14)
            .frame(height: 44)
            .background(laMoi ? Color.white : daChon ? Self.camChon : Self.camNen)
            .overlay {
                // Vệt sáng nhắc khách (như thẻ cũ) — chỉ khi chưa chọn voucher nào.
                if cart.selectedVoucher == nil && !laMoi {
                    TimelineView(.animation(minimumInterval: 1.0 / 30)) { tl in
                        VetSangQuet(quet: min(tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.4), 1))
                    }
                }
            }
            .clipShape(HinhCuongVe(phan: .kin))
            .overlay {
                if !daChon {
                    ZStack {
                        HinhCuongVe(phan: .canh).stroke(Self.camVien, style: StrokeStyle(lineWidth: 1.2, dash: [4.5, 3]))
                        HinhCuongVe(phan: .khuyet).stroke(Self.camVien, lineWidth: 1.2)
                    }
                    .padding(0.6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Hình cuống vé của ô voucher ở Giỏ hàng (chủ quán chọn mẫu A 24/12/2026: theo cuống đỏ của VoucherTicketCard) — 2 góc trái
/// bo tròn, 2 góc phải khuyết 1/4 vòng tròn. Viền vẽ 2 lượt: cạnh nét đứt, chỗ khuyết nét liền (nét đứt ở cung nhỏ bị lởm chởm).
struct HinhCuongVe: Shape {
    enum Phan { case kin, canh, khuyet }
    let phan: Phan

    func path(in r: CGRect) -> Path {
        let bo: CGFloat = 10
        let k: CGFloat = 7
        let trai: CGFloat = r.minX, phai: CGFloat = r.maxX, tren: CGFloat = r.minY, duoi: CGFloat = r.maxY
        let khuyetTren = (tu: CGPoint(x: phai - k, y: tren), goc: CGPoint(x: phai - k, y: tren + k), den: CGPoint(x: phai, y: tren + k))
        let khuyetDuoi = (tu: CGPoint(x: phai, y: duoi - k), goc: CGPoint(x: phai - k, y: duoi - k), den: CGPoint(x: phai - k, y: duoi))
        var p = Path()
        switch phan {
        case .khuyet:
            p.move(to: khuyetTren.tu)
            p.addArc(tangent1End: khuyetTren.goc, tangent2End: khuyetTren.den, radius: k)
            p.move(to: khuyetDuoi.tu)
            p.addArc(tangent1End: khuyetDuoi.goc, tangent2End: khuyetDuoi.den, radius: k)
        case .canh, .kin:
            // Từ góc khuyết dưới đi ngược về trái, lên trên, sang góc khuyết trên.
            p.move(to: khuyetDuoi.den)
            p.addLine(to: CGPoint(x: trai + bo, y: duoi))
            p.addArc(tangent1End: CGPoint(x: trai, y: duoi), tangent2End: CGPoint(x: trai, y: tren), radius: bo)
            p.addLine(to: CGPoint(x: trai, y: tren + bo))
            p.addArc(tangent1End: CGPoint(x: trai, y: tren), tangent2End: CGPoint(x: phai, y: tren), radius: bo)
            p.addLine(to: khuyetTren.tu)
            if phan == .kin {
                p.addArc(tangent1End: khuyetTren.goc, tangent2End: khuyetTren.den, radius: k)
                p.addLine(to: khuyetDuoi.tu)
                p.addArc(tangent1End: khuyetDuoi.goc, tangent2End: khuyetDuoi.den, radius: k)
                p.closeSubpath()
            } else {
                p.move(to: khuyetTren.den)
                p.addLine(to: khuyetDuoi.tu)
            }
        }
        return p
    }
}

/// Màu ô voucher ở Giỏ hàng — dùng chung với ô giải Rót Chuẩn.
enum VeVoucherMau {
    static let chu = Color(red: 0.70, green: 0.28, blue: 0)
    static let vien = Color(red: 0.91, green: 0.54, blue: 0.29)
    static let nen = Color(red: 1, green: 0.945, blue: 0.906)
}

extension View {
    /// Khung cuống vé voucher (nền cam nhạt, cạnh nét đứt, 2 khía phải) như ô voucher ở Giỏ hàng — ô giải Rót Chuẩn dùng
    /// (chủ quán 27/12/2026: "khung nét đứt của voucher cho đồng bộ"). Đặt padding nội dung TRƯỚC modifier này.
    func khungVeVoucher() -> some View {
        self.background(VeVoucherMau.nen)
            .clipShape(HinhCuongVe(phan: .kin))
            .overlay {
                ZStack {
                    HinhCuongVe(phan: .canh).stroke(VeVoucherMau.vien, style: StrokeStyle(lineWidth: 1.2, dash: [4.5, 3]))
                    HinhCuongVe(phan: .khuyet).stroke(VeVoucherMau.vien, lineWidth: 1.2)
                }
                .padding(0.6)
            }
    }
}

/// Vệt sáng quét ngang (quet 0 → 1) phủ đúng khung cha — dùng chung cho BannerCamNoiBat và ô voucher ở Giỏ hàng. Dịch các
/// điểm dừng của gradient, KHÔNG dùng offset/rotation như bản đầu (11/11/2026: dải gradient thò ra ngoài thẻ làm ScrollView
/// tab Tài khoản vuốt ngang được qua 2 cạnh máy).
private struct VetSangQuet: View {
    let quet: Double
    private static func kep(_ x: Double) -> Double { min(1, max(0, x)) }

    var body: some View {
        LinearGradient(stops: [
            .init(color: .clear, location: Self.kep(quet * 1.4 - 0.35)),
            .init(color: .white.opacity(0.7), location: Self.kep(quet * 1.4 - 0.2)),
            .init(color: .clear, location: Self.kep(quet * 1.4 - 0.05)),
        ], startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
        .opacity(quet > 0 && quet < 1 ? 1 : 0)
        .allowsHitTesting(false)
    }
}

/// Thẻ cam kiểu vé nổi bật: icon lắc, tiêu đề cam đậm (+ nhãn vàng tuỳ chọn), dòng phụ, nút gradient đập nhẹ, vệt sáng quét.
struct BannerCamNoiBat: View {
    let icon: String
    let tieuDe: String
    var nhan: String? = nil
    let phu: String?
    let nut: String
    /// Icon SF Symbol trong nút gradient (trước chữ) — đồng bộ các banner (chủ quán 11/11/2026).
    var iconNut: String? = nil
    /// false = bản phẳng, đứng yên (không lắc/đập/vệt sáng) — nút Thanh toán công nợ (chủ quán 13/11/2026).
    var hieuUng = true
    /// true = thẻ không viền, nhãn nằm trong khung cuống vé nét đứt (thẻ Mời bạn bè — chủ quán 27/12/2026).
    var nhanVe = false

    private static let cam = Color(red: 0.96, green: 0.45, blue: 0.08)
    private static let chuKy = 2.4

    var body: some View {
        if hieuUng {
            TimelineView(.animation(minimumInterval: 1.0 / 60)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.chuKy)
                // Lắc vé 0 → 0,6s đầu chu kỳ, tắt dần.
                let lac = t < 0.6 ? sin(t / 0.6 * .pi * 4) * 14 * (1 - t / 0.6) : 0
                // Nút "Chọn" đập nhẹ liên tục.
                let dap = 1 + 0.05 * sin(t / Self.chuKy * .pi * 4)
                // Vệt sáng quét 0 → 1s.
                let quet = min(t / 1.0, 1)
                the(lac: lac, dap: dap, quet: quet)
            }
        } else {
            the(lac: 0, dap: 1, quet: 0)
        }
    }

    private func the(lac: Double, dap: Double, quet: Double) -> some View {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(Self.cam)
                    .rotationEffect(.degrees(lac))
                VStack(alignment: .leading, spacing: 2) {
                    if nhanVe {
                        // Máy hẹp: thu chữ một nấc, vẫn chật thì ô tiền xuống dòng dưới — không cắt số tiền.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) { tieuDeVe(14); oNhanVe(12) }
                            HStack(spacing: 5) { tieuDeVe(13); oNhanVe(11) }
                            VStack(alignment: .leading, spacing: 5) { tieuDeVe(14); oNhanVe(12) }
                        }
                    } else {
                        HStack(spacing: 6) {
                            Text(tieuDe)
                                .font(.system(size: 14, weight: .bold)).foregroundColor(Self.cam)
                            if let nhan {
                                Text(nhan)
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundColor(Theme.xuTangChu)
                                    .lineLimit(1)
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(Capsule().fill(Theme.xuTangNen))
                            }
                        }
                    }
                    if let phu {
                        Text(phu)
                            .font(.system(size: 12)).foregroundColor(Theme.textMuted)
                    }
                }
                // Kiểu vé: cột chữ tự giãn hết chỗ trống (Spacer bên cạnh sẽ chia đôi chỗ, ViewThatFits tưởng chật).
                .frame(maxWidth: nhanVe ? .infinity : nil, alignment: .leading)
                if !nhanVe { Spacer(minLength: 6) }
                HStack(spacing: 3) {
                    if let iconNut { Image(systemName: iconNut).font(.system(size: 11, weight: .bold)) }
                    Text(nut).font(.system(size: 13, weight: .bold))
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(LinearGradient(colors: [Self.cam, Color(red: 0.93, green: 0.25, blue: 0.12)],
                                                           startPoint: .leading, endPoint: .trailing)))
                .scaleEffect(dap)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Self.cam.opacity(0.10))
            .overlay(VetSangQuet(quet: quet))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay {
                if !nhanVe {
                    RoundedRectangle(cornerRadius: 12).strokeBorder(Self.cam.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, dash: [5, 3]))
                }
            }
    }

    private func tieuDeVe(_ co: CGFloat) -> some View {
        Text(tieuDe)
            .font(.system(size: co, weight: .bold)).foregroundColor(Self.cam)
            .lineLimit(1)
    }

    @ViewBuilder private func oNhanVe(_ co: CGFloat) -> some View {
        if let nhan {
            Text(nhan)
                .font(.system(size: co, weight: .heavy))
                .foregroundColor(VeVoucherMau.chu)
                .lineLimit(1)
                .padding(.leading, 8).padding(.trailing, 11)
                .frame(minHeight: 25)
                .khungVeVoucher()
        }
    }
}

struct GioHangView: View {
    @EnvironmentObject var cart: CartStore
    /// Vẽ lại khi món pha kèm đổi / hết giờ (giá dòng giỏ tính sống theo PhaKemBang).
    @ObservedObject private var phaKem = PhaKemStore.shared
    @Environment(\.scenePhase) private var scenePhase
    @Binding var path: [HomeRoute]
    var notificationBell: AnyView

    /// Catalog nạp riêng cho tab này (không dùng chung state với MenuView) — chỉ để dựng lại SanPham
    /// gốc khi khách bấm sửa 1 dòng trong giỏ (ProductPickerSheet cần đủ danh sách bienThe/topping).
    @State private var sanPhams: [SanPham] = []
    @State private var nhoms: [NhomSanPham] = []
    @State private var toppings: [Topping] = []
    @State private var editingItem: CartItem?
    @State private var showVoucherSheet = false
    /// Giá riêng của khách (key sanPhamBienTheId) — khớp MenuView.giaRiengMap, cần tải riêng ở đây vì
    /// tab này không share state với MenuView. Dùng khi khách ĐỔI SIZE lúc sửa 1 dòng trong giỏ.
    @State private var giaRiengMap: [String: Double] = [:]

    var body: some View {
        VStack(spacing: 0) {
            TitleBar(title: "Giỏ hàng", icon: "cart", centerTitle: true, trailing: notificationBell)

            if cart.items.isEmpty {
                Text(chu("Giỏ hàng trống.")).foregroundColor(Theme.textFaint)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                // 2026-09-26: đổi sang dạng PHẲNG (List(.plain) + đường kẻ mặc định) giống Đơn hàng/
                // Lịch sử Xu/Voucher — bỏ cardBox/cardRow/cardListBackground (Theme.swift) riêng cho
                // màn này, các tab khác vẫn dùng nguyên style card chung đó.
                // 09/11/2026: mỗi món một thẻ TK (đồng bộ tab Tài khoản), nền Theme.bg; ô ghi chú cùng kiểu ô nhập TK.
                List {
                    ForEach(cart.items) { item in
                        itemRow(item)
                            .tkThe(dem: 12)
                            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                    TextField(chu("Ghi chú thêm"), text: $cart.ghiChuDon)
                        .padding(.horizontal, 14).padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(.systemBackground))
                                .shadow(color: .black.opacity(0.05), radius: 8, y: 2)
                        )
                        .tint(Theme.primary)
                        .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 10, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Theme.bg)
                bottomBar
            }
        }
        .task {
            await loadCatalog()
            await cart.loadUuDaiIfNeeded()
        }
        // Để app đứng ở Giỏ hàng rồi vài giờ sau quay lại: voucher có thể đã hết giờ/hết ngày.
        .onChange(of: scenePhase) { phase in if phase == .active { Task { await cart.loadUuDaiIfNeeded() } } }
        .task { await phaKem.chay() }
        .sheet(isPresented: $showVoucherSheet) {
            VoucherPickerSheet(
                vouchers: cart.vouchers, voucherChuaDung: cart.voucherChuaDung, thuTuNhom: cart.thuTuNhomVoucher, thuTuId: cart.thuTuIdVoucher, duDieuKien: cart.voucherDuDieuKien,
                giaTriGiam: { cart.soTienGiam($0) },
                lyDo: { cart.lyDoChuaDuDieuKien($0) },
                selected: $cart.selectedVoucher,
                onClose: { showVoucherSheet = false },
                onRetry: { await cart.reloadVouchers() },
                voucherDaDung: cart.voucherDaDung
            )
        }
        .sheet(item: $editingItem) { item in
            let realSp = sanPham(for: item)
            let sp = realSp ?? fallbackSanPham(for: item)
            let toppingChoices = realSp != nil ? toppings : item.toppings.map { Topping(id: $0.id, ten: $0.ten, gia: $0.gia, ngungBan: false) }
            ProductPickerSheet(
                sanPham: sp,
                toppings: toppingChoices,
                isThuocLa: thuocLaNhomIds.contains(sp.nhomSanPhamId ?? ""),
                khongChoKhongDa: khongChoKhongDaNhomIds.contains(sp.nhomSanPhamId ?? ""),
                showTraNote: caPheNhomIds.contains(sp.nhomSanPhamId ?? ""),
                existing: item,
                giaRiengMap: giaRiengMap,
                giamPhaKem: item.giamPhaKem,
                onConfirm: { bienThe, soLuong, ghiChu, toppings in
                    if soLuong <= 0 {
                        cart.removeItem(item.id)
                    } else {
                        cart.updateItem(item.id, sanPhamBienTheId: bienThe.id, tenBienThe: bienThe.tenBienThe, giaBan: giaRiengMap[bienThe.id] ?? bienThe.giaBan, soLuong: soLuong, ghiChu: ghiChu, toppings: toppings)
                    }
                }
            ) { editingItem = nil }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if Prefs.isLoggedIn {
                uuDaiSection
            } else {
                // Voucher/Xu gắn với tài khoản — khách chưa đăng nhập vẫn thêm món được, đăng nhập ở bước Đặt hàng.
                Button { NotificationCenter.default.post(name: .yeuCauDangNhap, object: nil) } label: {
                    HStack {
                        Image(systemName: "ticket").foregroundColor(Theme.primary)
                        Text(chu("Đăng nhập để dùng voucher và Xu")).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.primary)
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 12)).foregroundColor(Theme.textFaint)
                    }
                    .padding(.horizontal).padding(.vertical, 12)
                }
            }
            Divider()
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(chu("Tạm tính")).font(.system(size: 12)).foregroundColor(Theme.textMuted)
                    // Số tiền tự "đếm chạy" qua từng số trung gian khi áp voucher/đổi Xu (xem
                    // AnimatableTienText — Theme.swift) đã tự nói lên "có giảm giá" qua animation, nên
                    // KHÔNG cần hiện thêm giá gốc gạch ngang bên cạnh nữa (feedback 2026-09-27) — chỉ
                    // còn đúng 1 số duy nhất.
                    AnimatableTienText(value: tongSauGiam)
                        .font(.system(size: 18, weight: .bold))
                        .animation(.easeOut(duration: 0.6), value: tongSauGiam)
                }
                Spacer()
                // Chỉ tài khoản shipper — đặt hộ khách, nhận tại quán, giảm 5% (xem CheckoutView muaHo).
                if Prefs.isLoggedIn && cart.laShipper {
                    Button { path.append(.checkoutMuaHo) } label: {
                        Text(chu("Mua hộ")).fontWeight(.bold).foregroundColor(Theme.primary)
                            .padding(.horizontal, 16).padding(.vertical, 12)
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.primary, lineWidth: 1.5))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    if Prefs.isLoggedIn {
                        path.append(.checkout)
                    } else {
                        NotificationCenter.default.post(name: .yeuCauDangNhap, object: nil)
                    }
                } label: {
                    Text(chu("Đặt hàng")).fontWeight(.bold).frame(minWidth: cart.laShipper ? 90 : 120)
                }
                .buttonStyle(.gradientProminent)
            }
            .padding(.horizontal).padding(.vertical, 8)
        }
        .background(Color.white)
        .overlay(Rectangle().fill(Theme.divider).frame(height: 1), alignment: .top)
    }

    private var voucherGiam: Double { cart.voucherGiam() }

    /// Tổng tiền hàng sau khi trừ voucher — nền cho bước tính trừ Xu bên dưới (chưa gồm phí ship, màn
    /// này không biết ship vì địa chỉ chọn ở bước Thanh toán).
    private var tongSauVoucher: Double { max(cart.totalPrice - voucherGiam, 0) }

    /// Số Xu THỰC SỰ trừ được nếu bật "Dùng Xu" — khớp DatHangService.DatMonAsync/
    /// CheckoutView.soTienDungXu bên backend (trần 50% đã bỏ 2026-09-27, Xu trả tối đa 100% đơn).
    /// Thiếu phí ship (chưa có ở bước Giỏ hàng) nên đây là số ước lượng, Thanh toán mới là số cuối
    /// cùng — nhưng đủ để khách THẤY rõ bật Xu có trừ tiền, đúng phản hồi "bật xu chưa thấy trừ tiền".
    private var xuGiam: Double { cart.dungXu ? min(cart.soDuXu, tongSauVoucher) : 0 }
    private var tongSauGiam: Double { max(tongSauVoucher - xuGiam, 0) }
    /// Hàng voucher chạm là dùng (VoucherNhanhRow, 24/12/2026), tách khỏi dòng "Dùng Xu" bên dưới — Xu luôn hiện, không phụ
    /// thuộc đã chọn voucher hay chưa. Toggle Xu disable khi số dư = 0. Giữ khối này THẤP để chừa chỗ xem lại món.
    @ViewBuilder
    private var uuDaiSection: some View {
        VStack(spacing: 8) {
            if !cart.vouchersChonNhanh.isEmpty || !cart.vouchersMoi.isEmpty {
                VoucherNhanhRow(ds: cart.vouchersChonNhanh, moi: cart.vouchersMoi) { showVoucherSheet = true }
            } else {
                Button { showVoucherSheet = true } label: {
                    HStack {
                        Text(chu("Chưa áp dụng voucher"))
                            .font(.system(size: 14)).foregroundColor(Theme.textMuted)
                        Spacer()
                        HStack(spacing: 2) {
                            Text(chu("Chọn voucher")).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.primary)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundColor(Theme.primary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(Theme.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if cart.coMonKhongApDungVoucher {
                Text(NoiDung.text("voucherKhongApDung"))
                    .font(.system(size: 12)).foregroundColor(Theme.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Dòng Dùng Xu: ĐÚNG 1 DÒNG, KHÔNG nền không khung (chủ quán 24/12/2026, thay thẻ vàng 22/11) — bật rồi thì ghi số
            // Xu còn lại cùng dòng (không ghi đã trừ).
            Toggle(isOn: $cart.dungXu) {
                HStack(spacing: 8) {
                    Theme.xuIcon(22)
                    Text(chu("Dùng \(formatXu(cart.soDuXu))"))
                        .font(.system(size: 14, weight: .bold)).foregroundColor(Theme.xuTangChu)
                        .layoutPriority(1)
                    if cart.dungXu {
                        Text(chu("Còn lại \(formatXu(max(cart.soDuXu - xuGiam, 0)))"))
                            .font(.system(size: 12, weight: .medium)).foregroundColor(Theme.textMuted)
                    }
                }
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            .tint(Theme.xuTangChu)
            .disabled(cart.soDuXu <= 0)
            .frame(height: 32)
        }
        .padding(.horizontal).padding(.vertical, 8)
    }

    @ViewBuilder
    private func itemThumbnail(_ item: CartItem) -> some View {
        // Dòng giỏ có thể không mang hinhAnh (giỏ lưu từ bản cũ, "Đặt lại" từ hoá đơn cũ) — rơi về
        // ảnh trong catalog, khớp với sheet sửa món vốn đã dùng SanPham thật từ catalog.
        let sp = sanPham(for: item)
        AnhMonView(hinhAnh: item.hinhAnh ?? sp?.hinhAnh, hinhAnhCat: sp?.hinhAnhCat, width: 56, height: 56, cornerRadius: 10)
    }

    /// Nhóm chứa thuốc lá/sinh tố/đá xay — cần cho ProductPickerSheet lúc sửa, khớp y hệt logic bên
    /// MenuView.
    private var thuocLaNhomIds: Set<String> {
        Set(nhoms.filter { $0.ten == "Thuốc lá" }.map(\.id))
    }

    private var khongChoKhongDaNhomIds: Set<String> {
        Set(nhoms.filter { $0.ten == "Sinh Tố" || $0.ten == "Đá Xay" }.map(\.id))
    }

    private var caPheNhomIds: Set<String> {
        Set(nhoms.filter { $0.ten == "Cà Phê" }.map(\.id))
    }

    /// Dựng lại SanPham gốc chứa biến thể của 1 dòng trong giỏ — nil nếu món đã bị xoá/ẩn khỏi menu.
    /// Khớp theo id trước, rồi rơi về khớp theo TÊN nếu id không tìm thấy (đơn "Đặt lại" copy id cũ
    /// có thể không còn tồn tại nếu biến thể đã sửa/tạo lại trên Desktop).
    private func sanPham(for item: CartItem) -> SanPham? {
        sanPhams.first { $0.bienThe.contains { $0.id == item.sanPhamBienTheId } }
            ?? sanPhams.first { $0.ten == item.tenSanPham }
    }

    /// Dùng khi không dựng lại được SanPham thật từ catalog — tự tạo 1 SanPham "tối giản" đủ để sheet
    /// sửa mở ra sửa được số lượng/ghi chú/topping đã chọn.
    private func fallbackSanPham(for item: CartItem) -> SanPham {
        SanPham(
            id: item.sanPhamBienTheId, ten: item.tenSanPham, ngungBan: false, nhomSanPhamId: nil,
            hinhAnh: item.hinhAnh,
            bienThe: [SanPhamBienThe(id: item.sanPhamBienTheId, tenBienThe: item.tenBienThe, giaBan: item.giaBan, macDinh: true)],
            timKiem: nil, storeFoodId: nil, khongLenStore: false, noiBat: false
        )
    }

    private func loadCatalog() async {
        async let spTask = APIClient.shared.getSanPhamList()
        async let nhomTask = APIClient.shared.getNhomSanPhamList()
        async let topTask = APIClient.shared.getToppingList()
        async let giaRiengTask = APIClient.shared.getGiaRieng()
        let (sp, nhom, top, giaRieng) = await (spTask, nhomTask, topTask, giaRiengTask)
        sanPhams = sp
        nhoms = nhom
        toppings = top
        if let giaRieng {
            giaRiengMap = giaRieng
            cart.capNhatGia(sanPhams: sp, toppings: top, giaRieng: giaRieng)
        }
    }

    private func openEdit(_ item: CartItem) {
        // KHÔNG chặn theo loadingCatalog nữa — .sheet bên trên đã tự rơi về fallbackSanPham(for:) khi
        // catalog thật chưa có/chưa kịp tải (sanPham(for:) trả nil), đủ để sửa số lượng/ghi chú/topping
        // đã chọn ngay lập tức. Trước đây chặn cứng ở đây khiến bấm "sửa" không phản hồi gì (không mờ,
        // không lỗi, không gì cả) nếu loadCatalog() của CHÍNH tab Giỏ hàng chậm/kẹt — mà theo quan sát
        // thực tế, nó có thể kẹt rất lâu, không chỉ tới khi tab Thực đơn tải menu xong mới tự thông.
        editingItem = item
    }

    /// Sửa size/topping/ghi chú: chạm vào ẢNH hoặc phần TÊN món (mở sheet sửa) — trước đây chỉ vùng
    /// tên bắt được chạm, bấm trúng ảnh không phản hồi gì (feedback 2026-09-27). Sửa NHANH số lượng:
    /// dùng luôn bộ +/- ở góc phải (tham khảo Long Châu) — không cần mở sheet chỉ để đổi số lượng nữa.
    /// Nút +/- cần .contentShape(Rectangle())+.buttonStyle(.plain) để thắng .onTapGesture của view cha
    /// (cùng bài học nút X bản cũ, đã xác nhận qua test thật).
    private func itemRow(_ item: CartItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                itemThumbnail(item)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(item.tenSanPham)\(bienTheSuffix(item.tenBienThe))").font(.system(size: 15, weight: .semibold)).foregroundColor(.primary)
                    if !item.toppings.isEmpty {
                        Text(item.toppings.map { t in
                            let label = t.soLuong > 1 ? "\(t.ten) x\(t.soLuong)" : t.ten
                            return "\(label) +\(formatTienShort(t.gia * Double(t.soLuong)))"
                        }.joined(separator: ", "))
                            .font(.system(size: 12)).foregroundColor(Theme.primary)
                    }
                    if let itemGhiChu = item.ghiChu, !itemGhiChu.trimmingCharacters(in: .whitespaces).isEmpty {
                        Text(itemGhiChu).font(.system(size: 12)).italic().foregroundColor(Theme.warning)
                    }
                    if let nhan = cart.nhanPhaKem(item) {
                        // Pha kèm: giá dòng đã trừ sẵn (CartStore.thanhTien), nhãn cho khách biết vì sao rẻ hơn.
                        Text(nhan)
                            .font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.danger)
                    }
                }
            }
            // KHÔNG làm mờ cả dòng theo loadingCatalog nữa — tên/số lượng/giá của dòng giỏ lấy thẳng
            // từ CartItem (đã có sẵn, không phụ thuộc catalog), chỉ riêng thao tác SỬA (openEdit) mới
            // cần đợi catalog xong. Trước đây mờ cả dòng dù dữ liệu hiển thị đã đủ, gây cảm giác "giỏ
            // hàng bị lỗi/chưa tải" mỗi khi vừa chuyển từ tab Thực đơn sang lúc mạng chậm.
            .contentShape(Rectangle())
            .onTapGesture { openEdit(item) }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 4) {
                    if giaRiengMap[item.sanPhamBienTheId] != nil { giaRiengBadge() }
                    Text(formatTien(cart.thanhTien(item))).font(.system(size: 14, weight: .semibold))
                }
                quantityStepper(item)
            }
        }
    }

    /// Bộ +/- gọn kiểu Long Châu — nút trái đổi hẳn sang icon thùng rác khi số lượng còn 1 (bấm sẽ
    /// xoá cả dòng, khớp hành vi CartStore.setQuantity tự xoá khi về 0) thay vì vẫn hiện dấu "-" rồi
    /// mới xoá ở lượt bấm kế tiếp — rõ ý hơn cho khách.
    private func quantityStepper(_ item: CartItem) -> some View {
        HStack(spacing: 0) {
            Button {
                cart.setQuantity(item.id, soLuong: item.soLuong - 1)
            } label: {
                Image(systemName: item.soLuong <= 1 ? "trash" : "minus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(item.soLuong <= 1 ? Theme.danger : Theme.primary)
                    .frame(width: 28, height: 26)
                    .contentShape(Rectangle())
            }
            Text("\(item.soLuong)")
                .font(.system(size: 13, weight: .bold))
                .frame(minWidth: 22)
            Button {
                cart.setQuantity(item.id, soLuong: item.soLuong + 1)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.primary)
                    .frame(width: 28, height: 26)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .background(Theme.bg)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Theme.divider))
    }
}
