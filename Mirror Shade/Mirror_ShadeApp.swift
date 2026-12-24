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
