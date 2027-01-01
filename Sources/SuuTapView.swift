import SwiftUI

// Bộ sưu tập món (chủ quán 31/12/2026: "làm tương tự Animal Gifts có bộ sưu tập") — ngăn "Sưu tập" tab Ưu đãi.
// Chủ quán xem bản đầu (lưới 216 món, ô nào cũng khung trắng + nút đậm): "nhìn rối quá" → màn chính chỉ còn các ly đã uống + danh
// sách nhóm có thanh tiến độ, bấm nhóm mới ra món. Đã uống = ly màu, chưa uống = bóng ly 1 màu nhạt. "Bỏ button đặt mua, nhấp là mua":
// chạm vào ly là ra bảng chọn món. Thứ tự (uống nhiều → bán chạy), số đếm, dòng quà đều do máy chủ gửi (GET /dat-hang/suu-tap); app
// chỉ ghép với thực đơn để có ảnh, size, giá.

struct SuuTap: Decodable {
    struct Nhom: Decodable, Identifiable {
        let id: String
        let ten: String
        let daUong: Int
        let tong: Int
        let tienDo: String
        let du: Bool
        let qua: String?
    }
    struct Mon: Decodable, Identifiable {
        let id: String
        let nhomId: String
        let soLy: Int
        let nut: String
        let lanCuoi: LanCuoi?
        var daUong: Bool { soLy > 0 }
    }
    /// Khung voucher dưới tiến độ — chữ và số ô do máy chủ gửi.
    struct KhungVoucher: Decodable {
        let tieuDe: String
        let moTa: String
        let dat: Int
        let can: Int
        /// Đang có voucher chưa dùng → chạm vào khung là sang ngăn Voucher.
        let daCo: Bool
    }
    /// Tấm voucher vàng đầu màn: quà mở hết món (chủ quán 01/01/2027: "voucher 100k thể hiện chưa hấp dẫn" → chọn kiểu A).
    /// Mọi chữ do máy chủ gửi.
    struct VoucherHet: Decodable {
        let nhan: String
        let muc: String
        let tieuDe: String
        let moTa: String
        let dat: Int
        let can: Int
        /// Đang giữ voucher này → chạm là sang ngăn Voucher.
        let daCo: Bool
        let cachMo: String

        /// Phần thanh tiến độ được tô: đã mở dù 1 món cũng thấy một chấm.
        var phan: Double {
            guard dat > 0, can > 0 else { return 0 }
            return min(max(Double(dat) / Double(can), 0.04), 1)
        }
    }
    struct LanCuoi: Decodable {
        let bienTheId: String
        let tenBienThe: String
        let ghiChu: String?
        let toppings: [ToppingCu]
    }
    struct ToppingCu: Decodable { let id: String; let soLuong: Int }

    let daUong: Int
    let tong: Int
    let tienDo: String
    let qua: String?
    /// nil = quà chưa mở cho khách này (hoặc máy chủ bản cũ) → không hiện khung.
    let voucher: KhungVoucher?
    /// nil = quà chưa mở, thực đơn đang gọn, hoặc máy chủ bản cũ → vẽ số món + dòng chữ như trước.
    let voucherHet: VoucherHet?
    /// Khung xanh. Đang giữ voucher mở hết món thì tấm vàng đã nói rồi (máy chủ vẫn gửi khung này cho app cũ).
    var khungXanh: KhungVoucher? { voucherHet?.daCo == true ? nil : voucher }
    let nhom: [Nhom]
    let mon: [Mon]
}

/// Một ô trong lưới: món của máy chủ + món thật trong thực đơn.
struct OSuuTap: Identifiable {
    let mon: SuuTap.Mon
    let sp: SanPham
    var id: String { mon.id }

    /// Giữ nguyên thứ tự máy chủ gửi. nhomId nil = tất cả. Món không còn trong thực đơn của máy (vừa ngừng bán) thì bỏ.
    static func ghep(_ d: SuuTap?, thucDon: [String: SanPham], nhomId: String?) -> [OSuuTap] {
        guard let d else { return [] }
        var kq: [OSuuTap] = []
        for m in d.mon {
            if let nhomId, m.nhomId != nhomId { continue }
            guard let sp = thucDon[m.id] else { continue }
            kq.append(OSuuTap(mon: m, sp: sp))
        }
        return kq
    }

    /// Ảnh ly đã tách nền của riêng món này; nil = món chưa tách nền hoặc đang dùng hình ly chung "mac-dinh".
    var lyRieng: String? {
        guard let cat = sp.hinhAnhCat, !cat.contains("/mac-dinh") else { return nil }
        return cat
    }

    /// Dáng ly dùng cho mọi món chưa có ảnh ly riêng: lấy ly của món đầu danh sách có ảnh.
    static func bongChung(_ ds: [OSuuTap]) -> String? {
        for o in ds { if let c = o.lyRieng { return c } }
        return nil
    }

    /// Món đã uống: chọn sẵn size, topping, ghi chú của lần gọi gần nhất (giá lấy theo thực đơn hiện tại). nil = món chưa uống.
    /// Topping đã ngừng bán thì bỏ.
    func chonSan(toppings: [Topping]) -> CartItem? {
        guard let c = mon.lanCuoi else { return nil }
        var tp: [CartTopping] = []
        for t in c.toppings {
            guard let that = toppings.first(where: { $0.id == t.id }) else { continue }
            tp.append(CartTopping(id: that.id, ten: that.ten, gia: that.gia, soLuong: t.soLuong))
        }
        return CartItem(id: UUID(), sanPhamBienTheId: c.bienTheId, tenSanPham: sp.ten, tenBienThe: c.tenBienThe, giaBan: 0,
                        soLuong: 1, ghiChu: c.ghiChu, toppings: tp, hinhAnh: sp.hinhAnh, sanPhamId: sp.id)
    }
}

struct SuuTapView: View {
    /// Màn con mở đè lên màn chính.
    enum ManCon: Equatable {
        case daUong
        case nhom(String)
    }

    @EnvironmentObject private var cart: CartStore

    @State private var d: SuuTap? = BoNhoTam.suuTap
    @State private var thucDon: [String: SanPham] = [:]
    @State private var nhoms: [NhomSanPham] = []
    @State private var toppings: [Topping] = []
    @State private var giaRiengMap: [String: Double] = [:]
    @State private var manCon: ManCon?
    @State private var dangTai = true
    @State private var loi: String?
    @State private var dangChon: OSuuTap?

    /// Màn chính chỉ hiện chừng này ly đã uống, còn lại vào "Xem hết".
    static let soLyManChinh = 8

    private let moVoucher: () -> Void

    init(manCon: ManCon? = nil, moVoucher: @escaping () -> Void = {}) {
        _manCon = State(initialValue: manCon)
        self.moVoucher = moVoucher
    }

    var body: some View {
        Group {
            if d == nil || thucDon.isEmpty {
                if dangTai { fullScreenLoading() } else { chuaTaiDuoc }
            } else {
                noiDung
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
        .task { await tai() }
        .sheet(item: $dangChon) { o in bangChon(o) }
    }

    private var noiDung: some View {
        let tatCa: [OSuuTap] = OSuuTap.ghep(d, thucDon: thucDon, nhomId: nil)
        let bong: String? = OSuuTap.bongChung(tatCa)
        // Màn chính luôn nằm dưới → quay lại vẫn đúng chỗ đang cuộn.
        return ZStack {
            manChinh(tatCa, bong: bong)
                .accessibilityHidden(manCon != nil)
            if let m = manCon {
                manChiTiet(m, tatCa: tatCa, bong: bong)
                    .background(Theme.bg)
                    .transition(.move(edge: .trailing))
            }
        }
        .clipped()
    }

    // MARK: Màn chính

    private func manChinh(_ tatCa: [OSuuTap], bong: String?) -> some View {
        let da: [OSuuTap] = tatCa.filter { $0.mon.daUong }
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DauSuuTap(d: d, moVoucher: moVoucher)
                if !da.isEmpty {
                    HStack {
                        tieuDe(chu("Đã uống"))
                        Spacer()
                        if da.count > Self.soLyManChinh {
                            Button(chu("Xem hết")) { mo(.daUong) }
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(Theme.primary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 18)
                    .padding(.bottom, 10)
                    luoi(Array(da.prefix(Self.soLyManChinh)), bong: bong, rongMin: 78)
                }
                tieuDe(chu("Khám phá thêm"))
                    .padding(.horizontal, 16)
                    .padding(.top, 22)
                    .padding(.bottom, 10)
                danhSachNhom
            }
            .padding(.top, 10)
            .padding(.bottom, 20)
        }
        .refreshable { await tai() }
    }

    private func tieuDe(_ s: String) -> some View {
        Text(s).font(.system(size: 17, weight: .bold)).foregroundColor(Theme.primary)
    }

    private var danhSachNhom: some View {
        let ds: [SuuTap.Nhom] = d?.nhom ?? []
        return VStack(spacing: 0) {
            ForEach(ds) { n in
                DongNhomSuuTap(n: n) { mo(.nhom(n.id)) }
                if n.id != ds.last?.id { Divider().padding(.leading, 14) }
            }
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.systemBackground)))
        .padding(.horizontal, 16)
    }

    // MARK: Màn con — món của một nhóm, hoặc hết các món đã uống

    private func manChiTiet(_ m: ManCon, tatCa: [OSuuTap], bong: String?) -> some View {
        var ten: String = chu("Đã uống")
        var dem: String = ""
        var qua: String?
        var ds: [OSuuTap] = []
        switch m {
        case .daUong:
            ds = tatCa.filter { $0.mon.daUong }
            dem = "\(ds.count)"
        case .nhom(let id):
            ds = tatCa.filter { $0.mon.nhomId == id }
            if let n = d?.nhom.first(where: { $0.id == id }) {
                ten = n.du ? "🏅 \(n.ten)" : n.ten
                dem = n.tienDo
                qua = n.qua
            }
        }
        return VStack(spacing: 6) {
            Button { mo(nil) } label: {
                HStack(spacing: 10) {
                    Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
                    Text(ten).font(.system(size: 20, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Text(dem).font(.system(size: 20, weight: .heavy, design: .rounded))
                }
                .foregroundColor(Theme.primary)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            DongXamSuuTap(chu: qua)
            ScrollView {
                luoi(ds, bong: bong, rongMin: 100)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
            }
            .refreshable { await tai() }
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    private func luoi(_ ds: [OSuuTap], bong: String?, rongMin: CGFloat) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: rongMin), spacing: 8, alignment: .top)], spacing: 18) {
            ForEach(ds) { x in
                OMonSuuTap(o: x, bongChung: bong, mauBong: Theme.primary.opacity(0.22)) { dangChon = x }
            }
        }
        .padding(.horizontal, 12)
    }

    private func mo(_ m: ManCon?) {
        withAnimation(.easeOut(duration: 0.22)) { manCon = m }
    }

    private var chuaTaiDuoc: some View {
        VStack(spacing: 12) {
            Text(loi ?? chu("Không tải được thực đơn, vui lòng thử lại.")).foregroundColor(Theme.danger).multilineTextAlignment(.center)
            Button(chu("Thử lại")) { Task { await tai() } }.buttonStyle(.gradientProminent)
        }
        .padding(24)
    }

    /// Cùng bảng chọn món của tab Thực đơn; món đã uống thì chọn sẵn như lần gọi gần nhất.
    private func bangChon(_ o: OSuuTap) -> some View {
        let sp = o.sp
        let tenNhom: String = nhoms.first(where: { $0.id == sp.nhomSanPhamId })?.ten ?? ""
        return ProductPickerSheet(
            sanPham: sp,
            toppings: toppings,
            isThuocLa: false, // bộ sưu tập không có thuốc lá (máy chủ đã loại)
            khongChoKhongDa: tenNhom == "Sinh Tố" || tenNhom == "Đá Xay",
            showTraNote: tenNhom == "Cà Phê",
            chonSan: o.chonSan(toppings: toppings),
            giaRiengMap: giaRiengMap,
            giamPhaKem: PhaKemBang.giam(sp.id),
            onConfirm: { bienThe, soLuong, ghiChu, toppings in
                cart.addItem(sanPhamBienTheId: bienThe.id, tenSanPham: sp.ten, tenBienThe: bienThe.tenBienThe,
                             giaBan: giaRiengMap[bienThe.id] ?? bienThe.giaBan, soLuong: soLuong, ghiChu: ghiChu,
                             toppings: toppings, hinhAnh: sp.hinhAnh, sanPhamId: sp.id)
            }
        ) { dangChon = nil }
    }

    private func tai() async {
        dangTai = true
        async let stTask = APIClient.shared.getSuuTap()
        async let spTask = APIClient.shared.getSanPhamList()
        async let nhomTask = APIClient.shared.getNhomSanPhamList()
        async let topTask = APIClient.shared.getToppingList()
        async let giaTask = APIClient.shared.getGiaRieng()
        let (st, sp, nhom, top, gia) = await (stTask, spTask, nhomTask, topTask, giaTask)
        // Rớt mạng thì giữ nguyên thứ đang hiện.
        if !sp.isEmpty { thucDon = Dictionary(sp.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
        if !nhom.isEmpty { nhoms = nhom }
        if !top.isEmpty { toppings = top.filter { !$0.ngungBan } }
        if let gia { giaRiengMap = gia }
        if let moi = st.data, st.isSuccess {
            d = moi
            BoNhoTam.suuTap = moi
        } else {
            loi = st.message
        }
        dangTai = false
    }
}

/// Đầu màn: tấm voucher vàng + khung xanh + dòng cách mở khoá. Không có tấm vàng thì như cũ: số món, dòng chữ, khung xanh.
struct DauSuuTap: View {
    let d: SuuTap?
    let moVoucher: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            if let h = d?.voucherHet {
                TamVoucherHet(v: h, bam: moVoucher)
            } else {
                VStack(spacing: 4) {
                    Text(d?.tienDo ?? "")
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundColor(Theme.primary)
                    DongXamSuuTap(chu: d?.qua)
                }
                .frame(maxWidth: .infinity)
            }
            if let v = d?.khungXanh {
                KhungVoucherSuuTap(v: v, bam: moVoucher)
            }
            if let h = d?.voucherHet {
                DongXamSuuTap(chu: h.cachMo).frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 16)
    }
}

private struct DongXamSuuTap: View {
    let chu: String?

    var body: some View {
        if let chu, !chu.isEmpty {
            Text(chu).font(.system(size: 13)).foregroundColor(Theme.textMuted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Tấm vé vàng: cuống bên trái ghi mức giảm thật to, bên phải là tiến độ. Màu cố định, không theo hạng / dịp lễ.
private struct TamVoucherHet: View {
    let v: SuuTap.VoucherHet
    let bam: () -> Void

    private static let rongCuong: CGFloat = 146
    private static let chuDam = Color(red: 0x4A / 255, green: 0x25 / 255, blue: 0)
    private static let xanhDam = Color(red: 0x16 / 255, green: 0x24 / 255, blue: 0x5C / 255)
    private static let nen = LinearGradient(
        colors: [Color(red: 1, green: 0xE3 / 255, blue: 0x8A / 255), Color(red: 1, green: 0xC2 / 255, blue: 0x33 / 255),
                 Color(red: 0xF5 / 255, green: 0xA3 / 255, blue: 0x14 / 255)],
        startPoint: .topLeading, endPoint: .bottomTrailing)

    var body: some View {
        if v.daCo {
            Button(action: bam) { tam }.buttonStyle(.plain)
        } else {
            tam.accessibilityElement(children: .combine)
        }
    }

    private var tam: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                Text(v.nhan).font(.system(size: 12, weight: .bold)).tracking(1.5)
                Text(v.muc).font(.system(size: 50, weight: .black)).tracking(-1.5)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, 10)
            .frame(width: Self.rongCuong)
            VStack(alignment: .leading, spacing: 8) {
                Text(v.tieuDe).font(.system(size: 17, weight: .bold)).fixedSize(horizontal: false, vertical: true)
                thanh
                Text(v.moTa).font(.system(size: 14, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 16)
            .padding(.trailing, v.daCo ? 6 : 16)
            if v.daCo {
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).padding(.trailing, 12)
            }
        }
        .foregroundColor(Self.chuDam)
        .frame(minHeight: 122) // máy hẹp chữ xuống dòng thì tấm cao thêm, không cắt chữ
        .background(
            HinhVeSuuTap(xCat: Self.rongCuong)
                .fill(Self.nen)
                .shadow(color: Color(red: 0xD6 / 255, green: 0x8A / 255, blue: 0).opacity(0.33), radius: 7, y: 4)
        )
        .overlay(alignment: .topLeading) {
            GeometryReader { g in
                Path { p in
                    p.move(to: CGPoint(x: Self.rongCuong, y: 13))
                    p.addLine(to: CGPoint(x: Self.rongCuong, y: g.size.height - 13))
                }
                .stroke(Self.chuDam.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
            .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }

    private var thanh: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Self.chuDam.opacity(0.18))
                Capsule().fill(Self.xanhDam).frame(width: g.size.width * v.phan)
            }
        }
        .frame(height: 9)
        .accessibilityHidden(true)
    }
}

/// Khung bo góc bị khoét 2 nửa vòng tròn ở mép trên và dưới chỗ xé cuống.
private struct HinhVeSuuTap: Shape {
    let xCat: CGFloat

    func path(in r: CGRect) -> Path {
        let bo: CGFloat = 18, khoet: CGFloat = 9
        let x = r.minX + xCat
        var p = Path()
        p.move(to: CGPoint(x: r.minX + bo, y: r.minY))
        p.addLine(to: CGPoint(x: x - khoet, y: r.minY))
        p.addArc(center: CGPoint(x: x, y: r.minY), radius: khoet, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.maxY), radius: bo)
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.maxY), radius: bo)
        p.addLine(to: CGPoint(x: x + khoet, y: r.maxY))
        p.addArc(center: CGPoint(x: x, y: r.maxY), radius: khoet, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.maxY), tangent2End: CGPoint(x: r.minX, y: r.minY), radius: bo)
        p.addArc(tangent1End: CGPoint(x: r.minX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY), radius: bo)
        p.closeSubpath()
        return p
    }
}

/// Khung voucher (chủ quán 31/12: "chưa có khung voucher để khách thấy động lực"): còn mấy món thì được quà + thanh chia ô.
private struct KhungVoucherSuuTap: View {
    let v: SuuTap.KhungVoucher
    let bam: () -> Void

    var body: some View {
        if v.daCo {
            Button(action: bam) { khung }.buttonStyle(.plain)
        } else {
            khung.accessibilityElement(children: .combine)
        }
    }

    private var khung: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(v.tieuDe).font(.system(size: 18, weight: .bold))
                    Text(v.moTa).font(.system(size: 14)).opacity(0.88)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text("🎁").font(.system(size: 30)).accessibilityHidden(true)
                if v.daCo { Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)) }
            }
            HStack(spacing: 5) {
                ForEach(0..<max(v.can, 1), id: \.self) { i in
                    Capsule().fill(i < v.dat ? Self.vang : Color.white.opacity(0.22)).frame(height: 7)
                }
            }
            .accessibilityHidden(true)
        }
        .foregroundColor(.white)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.primaryGradient))
        .contentShape(Rectangle())
    }

    private static let vang = Color(red: 0xFF / 255, green: 0xD2 / 255, blue: 0x5E / 255)
}

/// Một dòng nhóm: tên, thanh tiến độ, số đếm. Uống đủ cả nhóm → huy hiệu trước tên.
private struct DongNhomSuuTap: View {
    let n: SuuTap.Nhom
    let bam: () -> Void

    var body: some View {
        Button(action: bam) {
            HStack(spacing: 10) {
                Text(n.du ? "🏅 \(n.ten)" : n.ten)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(width: 128, alignment: .leading)
                ProgressView(value: Double(min(n.daUong, n.tong)), total: Double(max(n.tong, 1)))
                    .tint(Theme.primary)
                Text(n.tienDo)
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundColor(Theme.textMuted)
                    .lineLimit(1)
                    .frame(width: 42, alignment: .trailing)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textFaint)
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Một ly, không khung, không nút, không số ly (chủ quán 31/12): chạm là ra bảng chọn món. Đã uống = ly màu; chưa uống = bóng ly một màu.
private struct OMonSuuTap: View {
    let o: OSuuTap
    let bongChung: String?
    let mauBong: Color
    let bam: () -> Void

    private static let canh: CGFloat = 80

    var body: some View {
        Button(action: bam) {
            VStack(spacing: 2) {
                hinh
                    .frame(width: Self.canh, height: Self.canh)
                    .padding(.bottom, 4)
                Text(o.sp.ten)
                    .font(.system(size: 13, weight: o.mon.daUong ? .semibold : .medium))
                    .foregroundColor(o.mon.daUong ? .primary : Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(o.mon.nut)
    }

    @ViewBuilder
    private var hinh: some View {
        if o.mon.daUong {
            if let cat = o.sp.hinhAnhCat, let url = URL(string: cat) {
                CachedAsyncImage(url: url, kichThuoc: Self.canh) { $0.resizable().aspectRatio(contentMode: .fit) } placeholder: { Color.clear }
            } else {
                AnhMonView(hinhAnh: o.sp.hinhAnh, hinhAnhCat: nil, width: Self.canh, height: Self.canh)
            }
        } else if let ly = o.lyRieng ?? bongChung, let url = URL(string: ly) {
            CachedAsyncImage(url: url, kichThuoc: Self.canh) {
                $0.renderingMode(.template).resizable().aspectRatio(contentMode: .fit)
            } placeholder: { Color.clear }
                .foregroundColor(mauBong)
        } else {
            Image(systemName: "cup.and.saucer.fill").font(.system(size: 40)).foregroundColor(mauBong)
        }
    }
}
