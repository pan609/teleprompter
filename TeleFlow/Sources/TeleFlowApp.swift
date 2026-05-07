import SwiftUI
import SwiftData

@main
struct TeleFlowApp: App {
    var body: some Scene {
        WindowGroup {
            ScriptListView()
        }
        .modelContainer(for: Script.self)
    }
}
