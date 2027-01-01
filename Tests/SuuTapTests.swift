import SwiftUI
import XCTest
@testable import AppDatHangIOS

/// Bộ sưu tập món (31/12/2026): app giữ đúng thứ tự máy chủ gửi, lọc theo nhóm, "Đặt lại" chọn sẵn như lần gọi trước.
final class SuuTapTests: XCTestCase {
    /// Y dạng GET /dat-hang/suu-tap (SuuTapDto).
    private static let json = """
    {"daUong":2,"tong":4,"tienDo":"2 / 4 món","qua":null,
     "voucherMoc":{"nhan":"VOUCHER","muc":"20%","tieuDe":"Còn 8 món nữa","moTa":"Giảm tối đa 15k","dat":2,"can":10,"daCo":false,"cachMo":"Món mở khoá khi bạn đặt đơn 1 ly."},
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

    /// Máy chủ không gửi tấm nào (quà chưa mở), hoặc máy chủ bản cũ còn gửi khung "voucher" thì vẫn đọc được, chỉ ẩn tấm.
    func test_tamVoucherMoc_coHoacKhong() throws {
        let v = try XCTUnwrap(try duLieu().voucherMoc)
        XCTAssertEqual(v.muc, "20%")
        XCTAssertEqual(v.tieuDe, "Còn 8 món nữa")
        XCTAssertEqual(v.phan, 0.2, accuracy: 0.0001)
        XCTAssertFalse(v.daCo)
        XCTAssertNil(try duLieu().voucherHet)
        for cu in [#"{"daUong":0,"tong":1,"tienDo":"0 / 1 món","qua":null,"nhom":[],"mon":[]}"#,
                   #"{"daUong":0,"tong":1,"tienDo":"0 / 1 món","qua":null,"voucherMoc":null,"voucherHet":null,"nhom":[],"mon":[],"voucher":{"tieuDe":"Còn 9 món nữa","moTa":"x","dat":1,"can":10,"daCo":false}}"#] {
            let d = try JSONDecoder().decode(SuuTap.self, from: Data(cu.utf8))
            XCTAssertNil(d.voucherMoc)
            XCTAssertNil(d.voucherHet)
        }
    }

    private func dau(het: String? = nil, moc: String? = nil) throws -> SuuTap {
        let h: String = het ?? "null"
        let m: String = moc ?? "null"
        let js: String = "{\"daUong\":21,\"tong\":216,\"tienDo\":\"21 / 216 món\",\"qua\":\"Món mở khoá khi bạn đặt đơn 1 ly.\","
            + "\"voucherHet\":\(h),\"voucherMoc\":\(m),\"nhom\":[],\"mon\":[]}"
        return try JSONDecoder().decode(SuuTap.self, from: Data(js.utf8))
    }

    private static func tam(_ muc: String, _ tieuDe: String, _ moTa: String, _ dat: Int, _ can: Int, daCo: Bool = false) -> String {
        "{\"nhan\":\"VOUCHER\",\"muc\":\"\(muc)\",\"tieuDe\":\"\(tieuDe)\",\"moTa\":\"\(moTa)\",\"dat\":\(dat),\"can\":\(can),\"daCo\":\(daCo),"
            + "\"cachMo\":\"Món mở khoá khi bạn đặt đơn 1 ly.\"}"
    }

    /// Thanh tiến độ: mở 0 món thì trống, 1 món cũng thấy một chấm, không vượt quá đầy.
    func test_phanThanhTienDo() throws {
        func phan(_ dat: Int) throws -> Double? { try dau(het: Self.tam("100k", "a", "b", dat, 216)).voucherHet?.phan }
        XCTAssertEqual(try phan(0), 0)
        XCTAssertEqual(try phan(1), 0.04)
        XCTAssertEqual(try XCTUnwrap(try phan(21)), 21.0 / 216.0, accuracy: 0.0001)
        XCTAssertEqual(try phan(216), 1)
        XCTAssertEqual(try phan(300), 1)
    }

    /// Chụp đầu màn ở mọi trạng thái (xem trong kết quả test): màn hẹp, màn rộng, và chữ hệ thống cỡ to.
    @MainActor
    func test_veDauMan_moiTrangThai() throws {
        let het: String = Self.tam("100k", "Mở hết bộ sưu tập", "21 / 216 món", 21, 216)
        let ds: [SuuTap] = [
            try dau(het: het, moc: Self.tam("20%", "Còn 9 món nữa", "Giảm tối đa 15k", 1, 10)),
            try dau(het: het, moc: Self.tam("20%", "Bạn có voucher giảm 20%", "Hạn sử dụng còn 13 ngày", 10, 10, daCo: true)),
            try dau(het: Self.tam("100k", "Bạn có voucher giảm 100k", "Hạn sử dụng còn 30 ngày", 216, 216, daCo: true)),
            try dau(moc: Self.tam("15k", "Còn 9 món nữa", "1 / 10 món", 1, 10)),
            try dau(),
        ]
        let kieu: [(String, CGFloat, DynamicTypeSize)] = [("320", 320, .large), ("414", 414, .large), ("320-chu-to", 320, .accessibility3)]
        for (ten, rong, co) in kieu {
            let v = VStack(spacing: 28) {
                ForEach(0..<ds.count, id: \.self) { i in DauSuuTap(d: ds[i], moVoucher: {}) }
            }
            .padding(.vertical, 20)
            .frame(width: rong)
            .background(Color(red: 0.965, green: 0.96, blue: 1))
            .dynamicTypeSize(co)
            let r = ImageRenderer(content: v)
            r.scale = 2
            let anh = try XCTUnwrap(r.uiImage)
            XCTAssertGreaterThan(anh.size.height, 600)
            let kem = XCTAttachment(image: anh)
            kem.name = "suu-tap-\(ten)"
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
