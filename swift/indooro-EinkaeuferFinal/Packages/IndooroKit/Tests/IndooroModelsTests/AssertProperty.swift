import IndooroPropertyKit
import XCTest

/// Same helper as in `IndooroNavigationTestKit` (the Models tests do not import the TestKit, which depends on Navigation).
func assertProperty(
    _ failure: PropertyFailure?,
    file: StaticString = #filePath, line: UInt = #line
) {
    if let failure {
        XCTFail(failure.description, file: file, line: line)
    }
}
