import HydrantCore
import SwiftUI

@main
struct HydrantApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Hydrant", id: "main") {
            RootView()
                .environment(model)
                .preferredColorScheme(model.settings.theme.colorScheme)
                .frame(minWidth: 860, minHeight: 560)
        }
        .defaultSize(width: 1080, height: 720)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Analyze My Mac") { model.analyze() }
                    .keyboardShortcut("r")
                    .disabled(model.scan.isRunning)
                Button("Add Folder…") { model.access.requestFolder() }
                    .keyboardShortcut("o")
            }
        }

        Settings {
            SettingsView()
                .environment(model)
                .preferredColorScheme(model.settings.theme.colorScheme)
        }
    }
}
