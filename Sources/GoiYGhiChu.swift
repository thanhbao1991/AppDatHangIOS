import Foundation

/// GET /dat-hang/ghi-chu-goi-y (06/12/2026) — câu ghi chú TỰ GÕ của chính khách lấy từ đơn cũ, server đã xếp thứ tự
/// (GhiChuGoiYService bên Backend): theoMon = câu từng gõ cho món đó (gần nhất trước), hayDung = câu dùng từ 2 đơn,
/// tatCa = mọi câu (chỉ để lọc khi đang gõ).
struct GhiChuGoiY: Decodable {
    var theoMon: [String: [String]] = [:]
    var hayDung: [String] = []
    var tatCa: [String] = []

    init(theoMon: [String: [String]] = [:], hayDung: [String] = [], tatCa: [String] = []) {
        self.theoMon = Dictionary(theoMon.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
        self.hayDung = hayDung
        self.tatCa = tatCa
    }

    private enum CodingKeys: String, CodingKey { case theoMon, hayDung, tatCa }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            theoMon: (try? c.decode([String: [String]].self, forKey: .theoMon)) ?? [:],
            hayDung: (try? c.decode([String].self, forKey: .hayDung)) ?? [],
            tatCa: (try? c.decode([String].self, forKey: .tatCa)) ?? []
        )
    }
}

/// Gợi ý ghi chú tự gõ ở màn chọn món (chủ quán 06/12/2026: chip bấm đã nhanh, chỉ cần đỡ phần chữ tự gõ — khách quen gõ
/// lại đúng câu cũ mỗi ngày, vd "làm cho c vơ c ghé lấy", "nửa bi nửa xay").
/// - Ô ghi chú chưa có chữ tự gõ (trống hoặc chỉ có chip) → hiện sẵn 2 dòng: câu hay ghi cho món đang mở + câu hay ghi chung.
/// - Đang gõ → lọc mọi câu theo chữ đang gõ: không phân biệt dấu/hoa thường, mỗi chữ gõ khớp đầu một chữ trong câu.
/// - Bấm câu → thay đoạn đang gõ dở (chip giữ nguyên).
/// Chip + chữ tự gõ nằm chung 1 chuỗi nối ", " (toggleNote ở MenuView) — khách hay gõ tiếp liền sau chip không phẩy
/// ("Ít ngọt nửa bi"), nên tách chip ở đầu mảnh như GhiChuGoiYService.ChuTuGo.
enum GoiYGhiChu {
    /// Chủ quán 06/12: "2 dòng thôi" — dòng 1 câu hay ghi cho món đang mở, dòng 2 câu hay ghi chung mọi món.
    static let soHien = 2

    /// Khớp quickNoteGroups (ProductPickerSheet) và GhiChuGoiYService.Chip (backend).
    static let chip: [String] = [
        "Không đường", "Ít ngọt", "Ngọt", "Nhiều ngọt", "Đường riêng",
        "Không đá", "Ít đá", "Vừa đá", "Nhiều đá", "Đá riêng",
        "Không trà", "Trà nóng", "Trà đá",
    ]
    private static let chipDaiTruoc = chip.sorted { $0.count > $1.count }
    private static let dauCat = CharacterSet(charactersIn: " .,;:-–—+").union(.whitespacesAndNewlines)

    /// Câu hiện dưới chip, tối đa soHien.
    static func danhSach(_ g: GhiChuGoiY, sanPhamId: String, ghiChu: String) -> [String] {
        let manh = tach(ghiChu)
        let daGo = tuKhoa(manh.map { catChipDau($0).conLai }.joined(separator: " "))
        let theoMon = g.theoMon[sanPhamId.lowercased()] ?? []
        let ungVien: [String]
        var loc: [String] = []
        if daGo.isEmpty {
            ungVien = Array(theoMon.prefix(1)) + g.hayDung
        } else if let dangGo = doanDangGo(manh) {
            loc = tuKhoa(dangGo)
            if loc.isEmpty { return [] }
            ungVien = theoMon + g.hayDung + g.tatCa
        } else {
            return []
        }
        var daThay = Set<String>()
        var kq: [String] = []
        for cau in ungVien {
            let tu = tuKhoa(cau)
            guard !tu.isEmpty, daThay.insert(tu.joined(separator: " ")).inserted else { continue }
            if chua(daGo, tu) { continue }   // câu đã có trong ô ghi chú
            if !loc.allSatisfy({ q in tu.contains { $0.hasPrefix(q) } }) { continue }
            kq.append(cau)
            if kq.count == soHien { break }
        }
        return kq
    }

    /// Ghi chú mới sau khi bấm câu gợi ý: mảnh cuối đang gõ dở thì thay (giữ chip đứng đầu mảnh), không thì nối thêm.
    static func chen(_ cau: String, vao ghiChu: String) -> String {
        var manh = tach(ghiChu)
        if let cuoi = manh.last {
            let (chips, conLai) = catChipDau(cuoi)
            if !conLai.isEmpty {
                manh.removeLast()
                manh += chips
            }
        }
        manh.append(cau)
        return manh.joined(separator: ", ")
    }

    static func tach(_ ghiChu: String) -> [String] {
        ghiChu.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// Đoạn khách đang gõ dở = mảnh cuối bỏ chip ở đầu; nil nếu mảnh cuối chỉ là chip.
    private static func doanDangGo(_ manh: [String]) -> String? {
        guard let cuoi = manh.last else { return nil }
        let conLai = catChipDau(cuoi).conLai
        return conLai.isEmpty ? nil : conLai
    }

    /// Tách các chip đứng đầu một mảnh: "Ít ngọt nửa bi" → (["Ít ngọt"], "nửa bi"); "ít đá" → (["Ít đá"], "").
    static func catChipDau(_ manh: String) -> (chips: [String], conLai: String) {
        var chips: [String] = []
        var t = manh.trimmingCharacters(in: dauCat)
        while !t.isEmpty {
            if let c = chip.first(where: { $0.compare(t, options: .caseInsensitive) == .orderedSame }) {
                chips.append(c)
                return (chips, "")
            }
            guard let c = chipDaiTruoc.first(where: { c in
                guard t.count > c.count, t.hasPrefix(c) else { return false }
                let sau = t[t.index(t.startIndex, offsetBy: c.count)]
                return !(sau.isLetter || sau.isNumber)
            }) else { break }
            chips.append(c)
            t = String(t.dropFirst(c.count)).trimmingCharacters(in: dauCat)
        }
        return (chips, t)
    }

    /// Chữ thường, bỏ dấu (đ → d), tách theo ký tự không phải chữ/số.
    static func tuKhoa(_ s: String) -> [String] {
        s.replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "Đ", with: "d")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func chua(_ ngoai: [String], _ trong: [String]) -> Bool {
        guard !ngoai.isEmpty, !trong.isEmpty else { return false }
        return (" " + ngoai.joined(separator: " ") + " ").contains(" " + trong.joined(separator: " ") + " ")
    }
}
