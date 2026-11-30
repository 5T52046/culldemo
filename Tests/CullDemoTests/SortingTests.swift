import XCTest
@testable import CullDemo

final class SortingTests: XCTestCase {
    private func item(_ name: String, size: Int64 = 1, modified: Date = .distantPast) -> FileItem {
        FileItem(
            url: URL(fileURLWithPath: "/tmp/\(name)"),
            name: name,
            size: size,
            modified: modified,
            kind: .image
        )
    }

    /// Finder 的自然排序：IMG_2 要排在 IMG_10 前面。
    func testNaturalNameOrder() {
        let names = ["IMG_10.png", "IMG_2.png", "IMG_1.png", "a.png"]
        let sorted = Sorter.sorted(names.map { item($0) }, by: .name).map(\.name)
        let img1 = sorted.firstIndex(of: "IMG_1.png")!
        let img2 = sorted.firstIndex(of: "IMG_2.png")!
        let img10 = sorted.firstIndex(of: "IMG_10.png")!
        XCTAssertLessThan(img1, img2)
        XCTAssertLessThan(img2, img10)
    }

    /// 字典序会把 IMG_10 排在 IMG_2 前面，自然序不会。
    func testNumericOrderDiffersFromLexical() {
        let names = ["IMG_10.png", "IMG_2.png"]
        XCTAssertEqual(
            Sorter.sorted(names.map { item($0) }, by: .name).map(\.name),
            ["IMG_2.png", "IMG_10.png"]
        )
        XCTAssertEqual(names.sorted(), ["IMG_10.png", "IMG_2.png"])
    }

    func testSizeAndDateSorts() {
        let a = item("a", size: 10, modified: Date(timeIntervalSince1970: 100))
        let b = item("b", size: 30, modified: Date(timeIntervalSince1970: 300))
        let c = item("c", size: 20, modified: Date(timeIntervalSince1970: 200))

        XCTAssertEqual(Sorter.sorted([a, b, c], by: .sizeDescending).map(\.name), ["b", "c", "a"])
        XCTAssertEqual(Sorter.sorted([a, b, c], by: .sizeAscending).map(\.name), ["a", "c", "b"])
        XCTAssertEqual(Sorter.sorted([a, b, c], by: .modifiedNewest).map(\.name), ["b", "c", "a"])
        XCTAssertEqual(Sorter.sorted([a, b, c], by: .modifiedOldest).map(\.name), ["a", "c", "b"])
    }
}