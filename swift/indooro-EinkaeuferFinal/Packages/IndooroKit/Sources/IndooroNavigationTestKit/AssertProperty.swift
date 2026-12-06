import IndooroPropertyKit
import XCTest

/// Fails the test with `<property> case <i> seed <s>: <detail>` when `failure` is set. The seed can be replayed with
/// `INDOORO_PROPERTY_SEED=<s> swift test --filter <Test>`.
public func assertProperty(
    _ failure: PropertyFailure?,
    file: StaticString = #filePath, line: UInt = #line
) {
    if let failure {
        XCTFail(failure.description, file: file, line: line)
    }
}
