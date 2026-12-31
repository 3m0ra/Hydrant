import HydrantCore
import SwiftUI

@main
struct HydrantApp: App {
    @State private var model = AppModel()
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    /// macOS repeats the current value. Storing it again would redraw the scene, which makes macOS repeat it, forever.
    private var showsMenuBar: Binding<Bool> {
        Binding(get: { model.settings.showMenuBar }, set: { if $0 != model.settings.showMenuBar { model.settings.showMenuBar = $0 } })
    }

    var body: some Scene {
        Window("Hydrant", id: "main") {
            RootView()
                .environment(model)
                .preferredColorScheme(model.settings.theme.colorScheme)
                .tint(.hydrantAccent)
                .frame(minWidth: Metrics.minimumWindow.width, minHeight: Metrics.minimumWindow.height)
                // Rebuilds every size when the unit changes.
                .id(model.settings.binaryUnits)
        }
        .defaultSize(Metrics.window)
        .commands {
            CommandGroup(after: .newItem) {
                Button(model.hasScanned ? "Scan Again" : "Scan") { model.destination = .overview; model.analyze() }
                    .keyboardShortcut("r")
                    .disabled(model.isBusy)
                Button("Add Folder…") { model.access.requestFolder(); model.refreshVolume() }
                    .keyboardShortcut("o")
            }
        }

        MenuBarExtra(isInserted: showsMenuBar) {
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
