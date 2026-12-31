import HydrantCore
import SwiftUI

struct ApplicationsView: View {
    enum Filter: Hashable { case all, intelOnly, appStore }

    @Environment(AppModel.self) private var model
    @State private var selection: InstalledApp.ID?
    @State private var filter = Filter.all
    @State private var search = ""
    @State private var order = [KeyPathComparator(\InstalledApp.bytes, order: .reverse)]

    private func visible(_ apps: [InstalledApp]) -> [InstalledApp] {
        apps.filter { app in
            switch filter {
            case .all: true
            case .intelOnly: !app.runsNatively && !app.architectures.isEmpty
            case .appStore: app.isFromAppStore
            }
        }
        .filter { search.isEmpty || $0.name.localizedStandardContains(search) || ($0.bundleID ?? "").localizedStandardContains(search) }
        .sorted(using: order)
    }

    var body: some View {
        Group {
            if let apps = model.apps { content(visible(apps)) } else {
                ProgressView("Reading installed apps").task { await model.loadApps() }
            }
        }
        .navigationTitle("Applications")
        .toolbar {
            Picker("Show", selection: $filter) {
                Text("All apps").tag(Filter.all)
                Text("Intel only").tag(Filter.intelOnly)
                Text("From the App Store").tag(Filter.appStore)
            }
            Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.loadApps() } }.disabled(model.isLoadingApps)
        }
        .searchable(text: $search, prompt: "Name or identifier")
    }

    private func content(_ apps: [InstalledApp]) -> some View {
        VSplitView {
            Table(apps, selection: $selection, sortOrder: $order) {
                TableColumn("Name", value: \.name) { app in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 20, height: 20)
                            .accessibilityHidden(true)
                        Text(app.name).lineLimit(1)
                        if app.isSystem { Image(systemName: "lock.fill").foregroundStyle(Color.hydrantTextSecondary).help("Part of macOS.") }
                    }
                }
                TableColumn("Version") { Text($0.version ?? "–").foregroundStyle(Color.hydrantTextSecondary).lineLimit(1) }.width(min: 70, ideal: 90, max: 140)
                TableColumn("Processor") { Text($0.processorTitle).foregroundStyle(Color.hydrantTextSecondary) }.width(min: 90, ideal: 120, max: 160)
                TableColumn("On disk", value: \.bytes) { ByteText($0.bytes) }.width(min: 80, ideal: 90, max: 120)
            }
            .contextMenu(forSelectionType: InstalledApp.ID.self) { ids in
                Button("Show in Finder") { ids.forEach(Finder.reveal) }
                if let app = apps.first(where: { ids.contains($0.id) }), let id = app.bundleID, !model.settings.excludedApps.contains(id) {
                    Button("Never Suggest Files of This App") { model.settings.excludedApps.append(id) }
                }
            }
            .scrollContentBackground(.hidden).alternatingRowBackgrounds(.disabled)
            .frame(maxWidth: .infinity, minHeight: 180)
            Group {
                if let app = apps.first(where: { $0.id == selection }) {
                    AppDetailView(app: app).id(app.id)
                } else {
                    EmptyState(title: "No app selected", symbol: "square.grid.2x2", message: "Select an app to see its files and remove it.")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 220, idealHeight: 280, maxHeight: .infinity)
        }
    }
}

struct AppDetailView: View {
    @Environment(AppModel.self) private var model
    let app: InstalledApp
    @State private var data: [AppDataItem]?
    @State private var removesApp = true
    @State private var checked = Set<String>()

    private struct Query: Equatable { let grants: [String]; let history: Int }

    private var needsAccess: Bool { !model.access.covers(app.path) }
    private var items: [CleanupItem] {
        (removesApp ? [app.cleanupItem].compactMap { $0 } : []) + (data ?? []).filter { checked.contains($0.id) }.compactMap(\.cleanupItem)
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    if app.cleanupItem != nil, !app.hasSystemExtension {
                        Toggle(isOn: $removesApp) { label("The app", app.path, app.bytes) }
                    } else {
                        label("The app", app.path, app.bytes)
                    }
                    if let data {
                        ForEach(data) { item in row(item) }
                    } else if model.access.includesHome {
                        ProgressView().controlSize(.small)
                    }
                    if !model.access.includesHome {
                        Text("Allow access to your home folder to see settings and data of this app.").foregroundStyle(Color.hydrantTextSecondary)
                    }
                } header: {
                    HStack(spacing: Spacing.compact) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path)).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).font(.headline).foregroundStyle(Color.hydrantText)
                            Text(app.bundleID ?? String(localized: "No identifier")).font(.caption).textSelection(.enabled)
                        }
                        Spacer()
                        if let data {
                            Text("With its files: \((app.bytes + data.reduce(Int64(0)) { $0 + $1.bytes }).sizeText)").font(.callout).monospacedDigit()
                        }
                    }
                    .padding(.vertical, Spacing.tiny)
                }
                notes
            }
            .scrollContentBackground(.hidden)
            footer
        }
        .task(id: Query(grants: model.access.paths, history: model.historyEntries.count)) {
            let found = await model.data(of: app)
            guard !Task.isCancelled else { return }
            data = found
            // Only what macOS and the app recreate. Settings and data are the user's choice.
            checked = Set(found.filter { $0.cleanupItem?.risk == .low }.map(\.id))
        }
    }

    @ViewBuilder private func row(_ item: AppDataItem) -> some View {
        if item.cleanupItem != nil {
            Toggle(isOn: Binding(get: { checked.contains(item.id) }, set: { if $0 { checked.insert(item.id) } else { checked.remove(item.id) } })) {
                AppDataLabel(item: item)
            }
        } else {
            AppDataLabel(item: item)
        }
    }

    private func label(_ title: LocalizedStringKey, _ path: String, _ bytes: Int64) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) { Text(title); PathText(path) }
            Spacer()
            ByteText(bytes).foregroundStyle(Color.hydrantTextSecondary)
        }
    }

    @ViewBuilder private var notes: some View {
        if app.isSystem {
            Label("This app is part of macOS. Hydrant never removes it.", systemImage: "lock")
        } else if !app.belongsToUser {
            Label("macOS owns this app, as with the App Store and installer packages. Remove it from Finder, then look for its files in Leftovers.", systemImage: "info.circle")
        } else if app.hasSystemExtension {
            Label("This app installs a system extension. Remove it from the app itself or with the developer's uninstaller, or part of it would stay active.", systemImage: "exclamationmark.triangle")
        } else if app.hasPrivilegedHelper {
            Label("This app may have installed helpers with administrator rights. If the developer offers an uninstaller, prefer it.", systemImage: "info.circle")
        }
        if let uninstaller = app.uninstallerPath {
            HStack {
                Label("The developer provides an uninstaller for this app.", systemImage: "info.circle")
                Spacer()
                Button("Show in Finder") { Finder.reveal(uninstaller) }.controlSize(.small)
            }
        }
    }

    private var footer: some View {
        SelectionBar(count: items.count, bytes: items.reduce(0) { $0 + $1.estimatedBytes }) {
            if needsAccess, app.cleanupItem != nil {
                Text("Removing apps needs access to their folder.")
                Button("Allow…") { model.access.requestFolder((app.path as NSString).deletingLastPathComponent) }
            }
        } actions: {
            ReviewButtons(items: items, isBlocked: (needsAccess && removesApp) || app.hasSystemExtension || !app.belongsToUser)
        }
    }
}

/// One file or folder linked to an app, and whether Hydrant may remove it.
struct AppDataLabel: View {
    let item: AppDataItem
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title)
                PathText(item.path)
                if let denial = item.denial { Label(denial.message, systemImage: "hand.raised").font(.caption) }
            }
            Spacer()
            ByteText(item.bytes).foregroundStyle(Color.hydrantTextSecondary)
            if item.cleanupItem == nil {
                Button("Show in Finder", systemImage: "magnifyingglass.circle") { Finder.reveal(item.path) }
                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Show in Finder")
            }
        }
    }
}

extension AppDataItem {
    var title: LocalizedStringKey {
        switch link {
        case .exclusive(.cache): "Cache"
        case .exclusive(.logs): "Logs"
        case .exclusive(.state): "Window and web state"
        case .exclusive(.settings): "Settings"
        case .exclusive(.data): "App data"
        case .shared: "Shared with other apps of the same developer"
        case .uncertain: "Similar name, link not certain"
        }
    }
}

extension InstalledApp {
    var processorTitle: LocalizedStringKey {
        if architectures.contains(.arm64) { return architectures.contains(.intel64) ? "Universal" : "Apple silicon" }
        return architectures.isEmpty ? "Unknown" : "Intel"
    }
}
