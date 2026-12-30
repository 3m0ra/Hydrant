import AppKit
import HydrantCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var isConfirmingClear = false

    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            folders.tabItem { Label("Folders", systemImage: "folder") }
            privacy.tabItem { Label("Privacy", systemImage: "hand.raised") }
        }
        .frame(width: 520, height: 380)
    }

    private var general: some View {
        @Bindable var settings = model.settings
        return Form {
            Picker("Appearance", selection: $settings.theme) {
                ForEach(Theme.allCases) { Text($0.title).tag($0) }
            }
            Picker("Large files start at", selection: $settings.largeFileMB) {
                ForEach([100, 500, 1_000, 5_000, 10_000], id: \.self) { Text(Int64($0) * 1_000_000, format: .byteCount(style: .file)).tag($0) }
            }
            Picker("Look for duplicates from", selection: $settings.minimumDuplicateMB) {
                ForEach([1, 10, 100, 1_000], id: \.self) { Text(Int64($0) * 1_000_000, format: .byteCount(style: .file)).tag($0) }
            }
            LabeledContent("Language") {
                Text("Change it in System Settings › General › Language & Region › Applications.")
                    .foregroundStyle(.secondary)
            }
            Button("Restore Default Settings") { model.settings.reset() }
        }
        .formStyle(.grouped)
    }

    private var folders: some View {
        Form {
            Section("Folders Hydrant may analyze") {
                ForEach(model.access.grants) { grant in
                    row(grant.path) { model.access.remove(grant) }
                }
                Button("Add Folder…") { model.access.requestFolder() }
            }
            Section("Folders to leave out") {
                ForEach(model.settings.excludedPaths, id: \.self) { path in
                    row(path) { model.settings.excludedPaths.removeAll { $0 == path } }
                }
                Button("Leave Out a Folder…", action: exclude)
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ path: String, remove: @escaping () -> Void) -> some View {
        HStack {
            Text(path.abbreviatedPath).lineLimit(1).truncationMode(.middle)
            Spacer()
            Button("Remove", systemImage: "minus.circle", action: remove).labelStyle(.iconOnly).buttonStyle(.borderless)
        }
    }

    private var privacy: some View {
        @Bindable var settings = model.settings
        return Form {
            Section {
                Toggle("Private mode", isOn: Binding(
                    get: { settings.privateMode },
                    set: { value in Task { await model.setPrivateMode(value) } }))
            } footer: {
                Text("Forgets granted folders and history when you quit, and erases the history saved so far. Items moved to the Trash can then only be put back from Finder.")
            }
            Section {
                Picker("Keep history for", selection: $settings.historyDays) {
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                    Text("1 year").tag(365)
                    Text("Until I clear it").tag(0)
                }
                .disabled(settings.privateMode)
                Button("Clear History…", role: .destructive) { isConfirmingClear = true }
                    .disabled(model.historyEntries.isEmpty)
            } footer: {
                Text("Hydrant has no network access: macOS blocks every connection it might try to make.")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog("Clear the history?", isPresented: $isConfirmingClear) {
            Button("Clear History", role: .destructive) { Task { await model.clearHistory() } }
        } message: {
            Text("Items already in the Trash stay there, but Hydrant can no longer put them back.")
        }
    }

    private func exclude() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "Leave Out")
        guard panel.runModal() == .OK else { return }
        let paths = panel.urls.compactMap { try? PathTools.canonical($0.path) }
        model.settings.excludedPaths = Array(Set(model.settings.excludedPaths + paths)).sorted()
    }
}
