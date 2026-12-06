import XCTest
@testable import AppDatHangIOS

// Câu mẫu từ ghi chú thật của khách app (06/12/2026).
final class GoiYGhiChuTests: XCTestCase {
    private let caPhe = "3FD92679-BF97-4E5F-8621-B2C26066D931"
    private var g: GhiChuGoiY {
        GhiChuGoiY(
            theoMon: [caPhe.lowercased(): ["7 xay 3 bi, rất ít ngọt nhé", "nửa bi nửa xay"]],
            hayDung: ["nửa bi nửa xay", "làm cho c vơ c ghé lấy", "đá xay đá bi"],
            tatCa: ["7 xay 3 bi, rất ít ngọt nhé", "đá xay đá bi", "nửa bi nửa xay", "làm cho c vơ c ghé lấy", "thêm mãng cầu"]
        )
    }

    // Ô trống / chỉ có chip → câu của món đang mở trước, rồi câu hay dùng; không trùng; tối đa 3.
    func test_chuaGo_hienCauMonTruoc() {
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: caPhe, ghiChu: ""),
                       ["7 xay 3 bi, rất ít ngọt nhé", "nửa bi nửa xay", "làm cho c vơ c ghé lấy"])
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: caPhe, ghiChu: "Ít ngọt, Vừa đá").count, 3)
        // Món khác: chỉ câu hay dùng.
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: "khac", ghiChu: "").first, "nửa bi nửa xay")
    }

    // Đang gõ: không dấu, mỗi chữ gõ khớp đầu 1 chữ trong câu; lọc cả câu chỉ dùng 1 lần (tatCa).
    func test_dangGo_locKhongDau() {
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: "khac", ghiChu: "lam"), ["làm cho c vơ c ghé lấy"])
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: "khac", ghiChu: "Ít ngọt, ghe"), ["làm cho c vơ c ghé lấy"])
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: "khac", ghiChu: "them m"), ["thêm mãng cầu"])
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: "khac", ghiChu: "da x"), ["đá xay đá bi"])
        // Gõ liền sau chip không phẩy (thói quen thật: "Ít ngọt nửa bi…").
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: "khac", ghiChu: "Ít ngọt nửa"), ["nửa bi nửa xay"])
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: "khac", ghiChu: "xyz"), [])
    }

    // Câu đã có trong ô (vd "Đặt lại" chép ghi chú cũ) thì không gợi ý lại; có chữ tự gõ mà mảnh cuối là chip → ẩn.
    func test_daCoTrongO_khongGoiYLai() {
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: caPhe, ghiChu: "7 xay 3 bi, Ít ngọt rất ít ngọt nhé"), [])
        XCTAssertEqual(GoiYGhiChu.danhSach(g, sanPhamId: caPhe, ghiChu: "nửa bi nửa xay, Ít ngọt"), [])
    }

    func test_chen_thayDoanDangGo_giuChip() {
        XCTAssertEqual(GoiYGhiChu.chen("nửa bi nửa xay", vao: ""), "nửa bi nửa xay")
        XCTAssertEqual(GoiYGhiChu.chen("nửa bi nửa xay", vao: "Ít ngọt, Vừa đá"), "Ít ngọt, Vừa đá, nửa bi nửa xay")
        XCTAssertEqual(GoiYGhiChu.chen("nửa bi nửa xay", vao: "Ít ngọt, nua b"), "Ít ngọt, nửa bi nửa xay")
        XCTAssertEqual(GoiYGhiChu.chen("nửa bi nửa xay", vao: "Ít ngọt nửa"), "Ít ngọt, nửa bi nửa xay")
    }

    func test_giaiMa_khoaMonKhongPhanBietHoaThuong() throws {
        let json = #"{"theoMon":{"\#(caPhe)":["a"]},"hayDung":["b"]}"#.data(using: .utf8)!
        let d = try JSONDecoder().decode(GhiChuGoiY.self, from: json)
        XCTAssertEqual(d.theoMon[caPhe.lowercased()], ["a"])
        XCTAssertEqual(d.tatCa, [])
    }
}
