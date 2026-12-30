import SwiftUI

// Bộ sưu tập món (chủ quán 31/12/2026: "làm tương tự Animal Gifts có bộ sưu tập") — ngăn "Sưu tập" tab Ưu đãi.
// Món đã uống hiện ly màu, chưa uống hiện bóng tối đúng dáng ly. Thứ tự (uống nhiều → bán chạy), số đếm, chữ trên nút, dòng quà
// đều do máy chủ gửi (GET /dat-hang/suu-tap); app chỉ ghép với thực đơn để có ảnh, size, giá. Quà: chủ quán quyết sau — máy chủ
// gửi `qua` là dòng quà tự hiện, không cần ra bản app.

struct SuuTap: Decodable {
    struct Nhom: Decodable, Identifiable {
        let id: String
        let ten: String
        let tienDo: String
        let du: Bool
        let qua: String?
    }
    struct Mon: Decodable, Identifiable {
        let id: String
        let nhomId: String
        let soLy: Int
        let nhanSoLy: String?
        let nut: String
        let lanCuoi: LanCuoi?
        var daUong: Bool { soLy > 0 }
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

    /// "Đặt lại": chọn sẵn size, topping, ghi chú của lần gọi gần nhất (giá lấy theo thực đơn hiện tại). nil = món chưa uống.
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
    @EnvironmentObject private var cart: CartStore

    @State private var d: SuuTap? = BoNhoTam.suuTap
    @State private var thucDon: [String: SanPham] = [:]
    @State private var nhoms: [NhomSanPham] = []
    @State private var toppings: [Topping] = []
    @State private var giaRiengMap: [String: Double] = [:]
    @State private var nhomChon: String?
    @State private var dangTai = true
    @State private var loi: String?
    @State private var dangChon: OSuuTap?

    private let cot = [GridItem(.adaptive(minimum: 100), spacing: 10, alignment: .top)]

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
        let o: [OSuuTap] = OSuuTap.ghep(d, thucDon: thucDon, nhomId: nhomChon)
        return VStack(spacing: 10) {
            dauTrang
            hangNhom
            ScrollView {
                LazyVGrid(columns: cot, spacing: 10) {
                    ForEach(o) { x in
                        OMonSuuTap(o: x) { dangChon = x }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .refreshable { await tai() }
            .id(nhomChon ?? "") // đổi nhóm thì về đầu lưới
        }
        .padding(.top, 10)
    }

    /// Số món đã uống / tổng — nhóm đang chọn thì đếm theo nhóm. Dòng quà chỉ hiện khi máy chủ gửi.
    private var dauTrang: some View {
        let n: SuuTap.Nhom? = d?.nhom.first(where: { $0.id == nhomChon })
        let so: String = n?.tienDo ?? d?.tienDo ?? ""
        let qua: String? = n == nil ? d?.qua : n?.qua
        return VStack(spacing: 4) {
            Text(so)
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundColor(Theme.primary)
            if let qua, !qua.isEmpty {
                Text(qua).font(.system(size: 13)).foregroundColor(Theme.textMuted).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
    }

    private var hangNhom: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                nutNhom(chu("Tất cả"), chon: nhomChon == nil) { nhomChon = nil }
                ForEach(d?.nhom ?? []) { n in
                    // Uống đủ cả nhóm → huy hiệu thay số đếm.
                    nutNhom(n.du ? "🏅 \(n.ten)" : "\(n.ten) \(n.tienDo)", chon: nhomChon == n.id) { nhomChon = n.id }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func nutNhom(_ ten: String, chon: Bool, _ bam: @escaping () -> Void) -> some View {
        Button(action: bam) {
            Text(ten)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(chon ? .white : .primary)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Capsule().fill(chon ? Theme.primary : Color(.systemBackground)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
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

/// Ô một món: ly màu trên nền theme (đã uống) hoặc bóng tối trên nền xám (chưa uống), tên, số ly, nút Đặt lại / Đặt mua.
private struct OMonSuuTap: View {
    let o: OSuuTap
    let bam: () -> Void

    var body: some View {
        Button(action: bam) {
            VStack(spacing: 6) {
                hinh
                    .overlay(alignment: .topTrailing) { nhanSoLy }
                Text(o.sp.ten)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(o.mon.daUong ? .primary : Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                Text(o.mon.nut)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(o.mon.daUong ? .white : Theme.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(o.mon.daUong ? Theme.primary : Theme.primaryTint))
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(.systemBackground)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private static let canh: CGFloat = 84

    @ViewBuilder
    private var hinh: some View {
        if o.mon.daUong {
            AnhMonView(hinhAnh: o.sp.hinhAnh, hinhAnhCat: o.sp.hinhAnhCat, width: Self.canh, height: Self.canh)
        } else if let cat = o.sp.hinhAnhCat, let url = URL(string: cat) {
            CachedAsyncImage(url: url, kichThuoc: Self.canh) { $0.resizable().aspectRatio(contentMode: .fit) } placeholder: { Color.clear }
                .colorMultiply(Color(white: 0.2))
                .padding(5)
                .frame(width: Self.canh, height: Self.canh)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(white: 0.9)))
        } else {
            // Món chỉ có ảnh chụp cả nền (chưa tách ly): không ra bóng ly được → ảnh xám, tối.
            AnhMonView(hinhAnh: o.sp.hinhAnh, hinhAnhCat: nil, width: Self.canh, height: Self.canh)
                .saturation(0)
                .brightness(-0.25)
                .opacity(0.55)
        }
    }

    @ViewBuilder
    private var nhanSoLy: some View {
        if let s = o.mon.nhanSoLy {
            Text(s)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Color.black.opacity(0.55)))
                .padding(4)
        }
    }
}
