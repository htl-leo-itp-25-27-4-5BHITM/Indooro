//
//  indooroAppApp.swift
//  indooroApp
//
//  Created by Erik Bergmair on 07.01.26.
//

import SwiftUI

@main
struct indooroAppApp: App {
    @State private var model = AppModel(dependencies: .live)

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
    }
}
