//
//  Mirror_ShadeApp.swift
//  Mirror Shade
//
//  Created by Tufan Cakir on 11.11.26.
//

import SwiftData
import SwiftUI

@main
struct Mirror_ShadeApp: App {

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(for: DrawingProject.self)
    }
}
