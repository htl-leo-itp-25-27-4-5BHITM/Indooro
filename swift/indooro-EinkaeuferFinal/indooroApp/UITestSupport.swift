import SwiftUI

/// Appearance fixtures are available only to explicitly launched DEBUG UI tests.
enum UITestSupport {
    static var colorScheme: ColorScheme {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uiTesting"), arguments.contains("-uiTestingDarkAppearance") {
            return .dark
        }
        #endif
        return .light
    }
}
