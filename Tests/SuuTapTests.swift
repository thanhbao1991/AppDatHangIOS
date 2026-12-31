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
