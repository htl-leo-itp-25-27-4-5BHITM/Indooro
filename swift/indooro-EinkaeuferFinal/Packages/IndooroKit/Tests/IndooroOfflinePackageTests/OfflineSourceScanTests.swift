import XCTest

/// The target must stay portable: no Apple-only framework in any source file.
final class OfflineSourceScanTests: XCTestCase {
    func testNoForbiddenImport() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/IndooroOfflinePackage")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThanOrEqual(files.count, 6, "scan must not pass on an empty list")
        let forbidden = ["CryptoKit", "Security", "os", "UIKit", "SwiftUI"]
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for line in text.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("import ") || trimmed.hasPrefix("@testable import ") else { continue }
                let module = trimmed.replacingOccurrences(of: "@testable ", with: "")
                    .dropFirst("import ".count).split(separator: ".").first.map(String.init) ?? ""
                XCTAssertFalse(forbidden.contains(module), "\(file.lastPathComponent) imports \(module)")
            }
        }
    }
}
