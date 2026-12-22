import IndooroModels
import XCTest
@testable import MCindooroApp

@MainActor
final class SearchCategoryTests: XCTestCase {
    func testCategoriesComeFromNamedShelvesAndMergeSameNames() throws {
        let elements = try JSONDecoder.indooro.decode([LayoutElement].self, from: Data("""
        [{"id":1,"type":"entrance","x":0,"y":0,"label":"Eingang"},
         {"id":2,"type":"shelf","x":1,"y":0,"label":"Obst","category":"310/2"},
         {"id":3,"type":"shelf","x":2,"y":0,"label":"Obst","category":"310/1"},
         {"id":4,"type":"shelf","x":3,"y":0,"label":"Milch","category":"520/1"},
         {"id":5,"type":"shelf","x":4,"y":0,"category":"530/1"},
         {"id":6,"type":"shelf","x":5,"y":0,"label":"Ohne Kategorie"}]
        """.utf8))

        XCTAssertEqual(SearchCategory.inStore(elements), [
            SearchCategory(name: "Milch", layoutCodes: ["520/1"]),
            SearchCategory(name: "Obst", layoutCodes: ["310/1", "310/2"]),
        ])
    }

    func testLabelFilterReadsTheProductName() {
        let names = ["Bio Joghurt", "Joghurt Natur", "DEMETER Milch"]
        XCTAssertEqual(names.filter(ProductLabel.all.matches), names)
        XCTAssertEqual(names.filter(ProductLabel.bio.matches), ["Bio Joghurt"])
        XCTAssertEqual(names.filter(ProductLabel.demeter.matches), ["DEMETER Milch"])
    }
}
