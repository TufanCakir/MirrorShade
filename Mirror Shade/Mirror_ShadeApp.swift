import SwiftData
import SwiftUI

@main
struct Mirror_ShadeApp: App {

    @AppStorage("hasCompletedOnboarding")
    private var hasCompletedOnboarding = false

    @AppStorage("appLanguage")
    private var appLanguage =
        Locale.current.language.languageCode?
        .identifier ?? "en"

    var body: some Scene {
        WindowGroup {
            Group {
                if hasCompletedOnboarding {
                    ContentView()
                        .transition(.opacity)
                } else {
                    OnboardingView {
                        withAnimation(.smooth) {
                            hasCompletedOnboarding = true
                        }
                    }
                    .transition(.opacity)
                }
            }
            .environment(\.locale, Locale(identifier: appLanguage))
            .tint(MirrorShadeTheme.highlight)
            .preferredColorScheme(.dark)
        }
        .modelContainer(for: DrawingProject.self)
    }
}
