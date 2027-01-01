import SwiftUI
import XCTest
@testable import AppDatHangIOS

/// Bộ sưu tập món (31/12/2026): app giữ đúng thứ tự máy chủ gửi, lọc theo nhóm, "Đặt lại" chọn sẵn như lần gọi trước.
final class SuuTapTests: XCTestCase {
    /// Y dạng GET /dat-hang/suu-tap (SuuTapDto).
    private static let json = """
    {"daUong":2,"tong":4,"tienDo":"2 / 4 món","qua":null,
     "voucher":{"tieuDe":"Còn 8 món nữa","moTa":"nhận voucher giảm 20%, tối đa 15k","dat":2,"can":10,"daCo":false},
     "nhom":[{"id":"n1","ten":"Bạc Xỉu","daUong":2,"tong":2,"tienDo":"2/2","du":true,"qua":null},
             {"id":"n2","ten":"Latte","daUong":0,"tong":2,"tienDo":"0/2","du":false,"qua":null}],
     "mon":[{"id":"m2","nhomId":"n1","soLy":3,"nhanSoLy":"3 ly","nut":"Đặt lại",
             "lanCuoi":{"bienTheId":"bt-m2-L","tenBienThe":"Size L","ghiChu":"Ít ngọt","toppings":[{"id":"t1","soLuong":2},{"id":"t-ngung","soLuong":1}]}},
            {"id":"m1","nhomId":"n1","soLy":1,"nhanSoLy":"1 ly","nut":"Đặt lại","lanCuoi":{"bienTheId":"bt-m1","tenBienThe":"Size Chuẩn","ghiChu":null,"toppings":[]}},
            {"id":"m4","nhomId":"n2","soLy":0,"nhanSoLy":null,"nut":"Đặt mua","lanCuoi":null},
            {"id":"m3","nhomId":"n2","soLy":0,"nhanSoLy":null,"nut":"Đặt mua","lanCuoi":null}]}
    """

    private func duLieu() throws -> SuuTap {
        try JSONDecoder().decode(SuuTap.self, from: Data(Self.json.utf8))
    }

    private func mon(_ id: String, _ nhom: String, cat: String? = nil) -> SanPham {
        SanPham(id: id, ten: "Món \(id)", ngungBan: false, nhomSanPhamId: nhom, hinhAnh: nil,
                bienThe: [SanPhamBienThe(id: "bt-\(id)", tenBienThe: "Size Chuẩn", giaBan: 25_000, macDinh: true)],
                timKiem: nil, storeFoodId: 1, khongLenStore: false, noiBat: false, hinhAnhCat: cat)
    }

    private var thucDon: [String: SanPham] {
        ["m1": mon("m1", "n1"), "m2": mon("m2", "n1"), "m3": mon("m3", "n2"), "m4": mon("m4", "n2")]
    }

    func test_giuThuTuMayChu_vaLocTheoNhom() throws {
        let d = try duLieu()
        XCTAssertEqual(OSuuTap.ghep(d, thucDon: thucDon, nhomId: nil).map(\.id), ["m2", "m1", "m4", "m3"])
        XCTAssertEqual(OSuuTap.ghep(d, thucDon: thucDon, nhomId: "n2").map(\.id), ["m4", "m3"])
        // Món vừa ngừng bán (không còn trong thực đơn của máy) thì bỏ, không văng.
        var thieu = thucDon
        thieu["m1"] = nil
        XCTAssertEqual(OSuuTap.ghep(d, thucDon: thieu, nhomId: "n1").map(\.id), ["m2"])
        XCTAssertTrue(OSuuTap.ghep(nil, thucDon: thucDon, nhomId: nil).isEmpty)
    }

    /// Món chưa có ảnh ly riêng (chưa tách nền, hoặc đang dùng hình chung mac-dinh) thì mượn dáng ly của món đầu danh sách có ảnh.
    func test_bongLyChung() throws {
        let ly = "https://x/menu-images-cat/nho/ca-phe.webp?v=1"
        var td = thucDon
        td["m2"] = mon("m2", "n1", cat: "https://x/menu-images-cat/nho/mac-dinh.webp?v=1")
        td["m4"] = mon("m4", "n2", cat: ly)
        let o = OSuuTap.ghep(try duLieu(), thucDon: td, nhomId: nil)
        XCTAssertEqual(o.map(\.lyRieng), [nil, nil, ly, nil])
        XCTAssertEqual(OSuuTap.bongChung(o), ly)
        XCTAssertNil(OSuuTap.bongChung([]))
    }

    /// Máy chủ chưa gửi khung voucher (quà chưa mở) thì vẫn đọc được, chỉ ẩn khung.
    func test_khungVoucher_coHoacKhong() throws {
        let v = try XCTUnwrap(try duLieu().voucher)
        XCTAssertEqual(v.tieuDe, "Còn 8 món nữa")
        XCTAssertEqual(v.dat, 2)
        XCTAssertEqual(v.can, 10)
        XCTAssertFalse(v.daCo)
        let cu = #"{"daUong":0,"tong":1,"tienDo":"0 / 1 món","qua":null,"nhom":[],"mon":[]}"#
        XCTAssertNil(try JSONDecoder().decode(SuuTap.self, from: Data(cu.utf8)).voucher)
    }

    private func dau(_ het: String?, voucher: String = "null") throws -> SuuTap {
        let h: String = het.map { ",\"voucherHet\":\($0)" } ?? ""
        let js: String = "{\"daUong\":21,\"tong\":216,\"tienDo\":\"21 / 216 món\",\"qua\":\"Món mở khoá khi bạn đặt đơn 1 ly. Mở hết 216 món tặng voucher 100k.\","
            + "\"voucher\":\(voucher)\(h),\"nhom\":[],\"mon\":[]}"
        return try JSONDecoder().decode(SuuTap.self, from: Data(js.utf8))
    }

    private static let xanh = #"{"tieuDe":"Còn 9 món nữa","moTa":"nhận voucher giảm 20%, tối đa 15k","dat":1,"can":10,"daCo":false}"#

    private static func vang(_ tieuDe: String, _ moTa: String, _ dat: Int, daCo: Bool = false) -> String {
        "{\"nhan\":\"VOUCHER\",\"muc\":\"100k\",\"tieuDe\":\"\(tieuDe)\",\"moTa\":\"\(moTa)\",\"dat\":\(dat),\"can\":216,\"daCo\":\(daCo),"
            + "\"cachMo\":\"Món mở khoá khi bạn đặt đơn 1 ly.\"}"
    }

    /// Tấm voucher vàng "100k" (01/01/2027): máy chủ cũ không gửi thì vẽ như trước; đang giữ voucher thì bỏ khung xanh nói trùng.
    func test_tamVoucherHet() throws {
        XCTAssertNil(try duLieu().voucherHet)
        XCTAssertNotNil(try duLieu().khungXanh)
        let dangChoi = try dau(Self.vang("Mở hết bộ sưu tập", "21 / 216 món", 21), voucher: Self.xanh)
        let h = try XCTUnwrap(dangChoi.voucherHet)
        XCTAssertEqual(h.muc, "100k")
        XCTAssertEqual(h.phan, 21.0 / 216.0, accuracy: 0.0001)
        XCTAssertNotNil(dangChoi.khungXanh)
        let dangGiu = try dau(Self.vang("Bạn có voucher giảm 100k", "Hạn sử dụng còn 30 ngày", 216, daCo: true), voucher: Self.xanh)
        XCTAssertNil(dangGiu.khungXanh)
        XCTAssertEqual(dangGiu.voucherHet?.phan, 1)
        XCTAssertEqual(try dau(Self.vang("a", "b", 0)).voucherHet?.phan, 0)
        XCTAssertEqual(try dau(Self.vang("a", "b", 1)).voucherHet?.phan, 0.04)
    }

    /// Chụp đầu màn ở mọi trạng thái (xem trong kết quả test), bề ngang iPhone nhỏ nhất và lớn.
    @MainActor
    func test_veDauMan_moiTrangThai() throws {
        let ds: [SuuTap] = [
            try dau(Self.vang("Mở hết bộ sưu tập", "21 / 216 món", 21), voucher: Self.xanh),
            try dau(Self.vang("Mở hết bộ sưu tập", "Vòng 2: 0 / 216 món", 0), voucher: Self.xanh),
            try dau(Self.vang("Bạn có voucher giảm 100k", "Hạn sử dụng còn 30 ngày", 216, daCo: true), voucher: Self.xanh),
            try dau(nil, voucher: Self.xanh),
            try dau(nil),
        ]
        for rong: CGFloat in [320, 414] {
            let v = VStack(spacing: 28) {
                ForEach(0..<ds.count, id: \.self) { i in DauSuuTap(d: ds[i], moVoucher: {}) }
            }
            .padding(.vertical, 20)
            .frame(width: rong)
            .background(Color(red: 0.965, green: 0.96, blue: 1))
            let r = ImageRenderer(content: v)
            r.scale = 2
            let anh = try XCTUnwrap(r.uiImage)
            XCTAssertGreaterThan(anh.size.height, 600)
            let kem = XCTAttachment(image: anh)
            kem.name = "suu-tap-\(Int(rong))"
            kem.lifetime = .keepAlways
            add(kem)
        }
    }

    func test_tienDoNhom() throws {
        let n = try duLieu().nhom
        XCTAssertEqual(n.map(\.daUong), [2, 0])
        XCTAssertEqual(n.map(\.tong), [2, 2])
    }

    func test_datLai_chonSanNhuLanTruoc_boToppingNgungBan() throws {
        let o = OSuuTap.ghep(try duLieu(), thucDon: thucDon, nhomId: nil)
        let con = [Topping(id: "t1", ten: "Trân Châu", gia: 5_000, ngungBan: false)]
        let c = try XCTUnwrap(o[0].chonSan(toppings: con))
        XCTAssertEqual(c.sanPhamBienTheId, "bt-m2-L")
        XCTAssertEqual(c.tenBienThe, "Size L")
        XCTAssertEqual(c.ghiChu, "Ít ngọt")
        XCTAssertEqual(c.soLuong, 1)
        XCTAssertEqual(c.toppings.map(\.id), ["t1"])
        XCTAssertEqual(c.toppings.first?.soLuong, 2)
        // Chưa uống: không chọn sẵn gì.
        XCTAssertNil(o[2].chonSan(toppings: con))
    }
}
