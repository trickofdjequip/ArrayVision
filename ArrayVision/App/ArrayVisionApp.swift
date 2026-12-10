import SwiftUI

@main
struct ArrayVisionApp: App {
    @StateObject private var store = ProjectStore()
    @AppStorage("appearance") private var appearance = AppThemeMode.light.rawValue

    var body: some Scene {
        WindowGroup {
            ProjectListView()
                .environmentObject(store)
                .tint(Theme.accent)
                .preferredColorScheme(AppThemeMode(rawValue: appearance)?.colorScheme)
        }
    }
}
