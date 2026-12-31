import AppKit
import HydrantCore
import SwiftUI

struct SettingsView: View {
    enum Tab: String, CaseIterable { case general, menuBar, folders, privacy }

    @Environment(AppModel.self) private var model
    @State private var isConfirmingClear = false
    @State var tab = Tab.general

    var body: some View {
        TabView(selection: $tab) {
            general.tabItem { Label("General", systemImage: "gearshape") }.tag(Tab.general)
            menuBar.tabItem { Label("Menu Bar", systemImage: "menubar.rectangle") }.tag(Tab.menuBar)
            folders.tabItem { Label("Folders", systemImage: "folder") }.tag(Tab.folders)
            privacy.tabItem { Label("Privacy", systemImage: "hand.raised") }.tag(Tab.privacy)
        }
        .frame(width: 540, height: 430)
    }

    private var general: some View {
        @Bindable var settings = model.settings
        return Form {
            Picker("Appearance", selection: $settings.theme) {
                ForEach(Theme.allCases) { Text($0.title).tag($0) }
            }
            SizeThresholdPicker(title: "Large files start at", megabytes: $settings.largeFileMB)
            Picker("Look for duplicates from", selection: $settings.minimumDuplicateMB) {
                ForEach([1, 10, 100, 1_000], id: \.self) { Text((Int64($0) * 1_000_000).sizeText).tag($0) }
            }
            Picker("Units", selection: $settings.binaryUnits) {
                Text("Decimal, like Finder (1 GB = 1,000 MB)").tag(false)
                Text("Binary (1 GB = 1,024 MB)").tag(true)
            }
            Toggle("Always scan gently, to spare energy", isOn: $settings.alwaysGentle)
            LabeledContent("Language") {
                Text("Change it in System Settings › General › Language & Region › Applications.")
                    .foregroundStyle(Color.hydrantTextSecondary)
            }
            Button("Restore Default Settings") { model.settings.reset() }
        }
        .formStyle(.grouped)
    }

    private var menuBar: some View {
        @Bindable var settings = model.settings
        return Form {
            Section {
                Toggle("Show free space in the menu bar", isOn: $settings.showMenuBar)
            } footer: {
                Text("With this on, Hydrant stays open after you close its window. It is off by default and never opens at login by itself.").frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            }
            Section {
                Toggle("Notify me when free space is low", isOn: Binding(get: { settings.warnLowSpace }, set: { value in
                    if value { Task { await model.enableLowSpaceWarning() } } else { settings.warnLowSpace = false }
                }))
                Picker("Below", selection: $settings.lowSpaceGB) {
                    ForEach([5, 10, 20, 50, 100], id: \.self) { Text((Int64($0) * 1_000_000_000).sizeText).tag($0) }
                }
                .disabled(!settings.warnLowSpace)
            } footer: {
                Text("Notifications are created on this Mac. macOS asks for your permission the first time.").frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
            }
            .disabled(!settings.showMenuBar)
        }
        .formStyle(.grouped)
    }

    private var folders: some View {
        Form {
            Section("Folders Hydrant may scan") {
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
            if !model.settings.excludedApps.isEmpty {
                Section("Apps whose files are never suggested") {
                    ForEach(model.settings.excludedApps, id: \.self) { id in
                        row(Finder.appName(bundleID: id) ?? id) { model.settings.excludedApps.removeAll { $0 == id } }
                    }
                }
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
                Text("Forgets granted folders and history when you quit, and erases the history saved so far. Items moved to the Trash can then only be put back from Finder.").frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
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
                Text("Hydrant has no network access: macOS blocks every connection it might try to make.").frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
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
