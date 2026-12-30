import HydrantCore
import SwiftUI

@main
struct HydrantApp: App {
    @State private var model = AppModel()
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        Window("Hydrant", id: "main") {
            RootView()
                .environment(model)
                .preferredColorScheme(model.settings.theme.colorScheme)
                .frame(minWidth: 860, minHeight: 560)
                // Rebuilds every size when the unit changes.
                .id(model.settings.binaryUnits)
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

        MenuBarExtra(isInserted: Binding(get: { model.settings.showMenuBar }, set: { model.settings.showMenuBar = $0 })) {
            MenuBarContent().environment(model)
        } label: {
            MenuBarLabel().environment(model)
        }

        Settings {
            SettingsView()
                .environment(model)
                .preferredColorScheme(model.settings.theme.colorScheme)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Nothing stays in the background unless the menu bar item is on.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !AppSettings.keepsRunning }
}
