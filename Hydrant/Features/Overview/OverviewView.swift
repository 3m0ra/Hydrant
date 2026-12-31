import HydrantCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showsOverviewDetails") private var showsDetails = false

    var body: some View {
        OverviewContent(state: OverviewState(model: model), send: handle)
            .fillsPane()
            .navigationTitle("Overview")
            .toolbarBackground(.hidden, for: .windowToolbar)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Details", systemImage: "sidebar.trailing") { showsDetails.toggle() }
                        .keyboardShortcut("i", modifiers: [.command, .option])
                        .help("Details and folder access")
                }
            }
            .inspector(isPresented: $showsDetails) {
                OverviewDetails()
                    .fillsPane()
                    .inspectorColumnWidth(min: Metrics.inspector.min, ideal: Metrics.inspector.ideal, max: Metrics.inspector.max)
            }
            // Space changes without Hydrant too. Only while the overview is open and the app in use.
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30), tolerance: .seconds(10))
                    if NSApplication.shared.isActive { model.refreshVolume() }
                }
            }
    }

    private func handle(_ request: OverviewContent.Request) {
        switch request {
        case .perform(let action):
            switch action {
            case .chooseFolders: model.access.requestFolder(); model.refreshVolume()
            case .scan, .scanAgain: model.analyze()
            case .stop: model.cancel()
            case .review: model.destination = .cleanup(nil)
            case .none: break
            }
        case .pause: model.togglePause()
        case .open(let kind): model.destination = kind.destination
        case .details: showsDetails.toggle()
        case .showDisk(let id): model.show(volume: id)
        }
    }
}

/// The facts behind the water, as ordinary text and controls.
struct OverviewDetails: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.large) {
                if model.hasScanned { found; moved }
                if let volume = model.shownVolume {
                    block("Disk") {
                        Text(volume.name).fontWeight(.medium)
                        CapacityBar(fraction: volume.usedFraction, height: 6)
                        VolumeNote(volume: volume).foregroundStyle(Color.hydrantTextSecondary)
                    }
                }
                if model.hasScanned { categories }
                folders
            }
            .font(.callout)
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.hydrantBackgroundAlternate)
    }

    private func block(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text(title).font(.hydrant(13, .semibold)).foregroundStyle(Color.hydrantText).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var found: some View {
        block("Found in the scanned folders") {
            if model.residue.groups.isEmpty { Text("Nothing to remove.").foregroundStyle(Color.hydrantTextSecondary) }
            ForEach(model.residue.groups) { group in
                Button { model.destination = group.id.kind.destination } label: {
                    HStack(spacing: Spacing.small) {
                        Image(systemName: group.id.kind.symbol).frame(width: 18).foregroundStyle(Color.hydrantAccent)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(group.id.kind.title)
                            Text(group.id.needsDecision ? "To evaluate" : "Recognized").font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                        }
                        Spacer()
                        ByteText(group.bytes).foregroundStyle(Color.hydrantTextSecondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private var moved: some View {
        block("Moved to the Trash so far") {
            ByteText(model.historyEntries.reduce(Int64(0)) { $0 + $1.movedBytes })
            Text(model.historyEntries.first.map {
                "Last cleanup: \($0.date.formatted(.relative(presentation: .named))). Space is freed when you empty the Trash."
            } ?? "Space is freed when you empty the Trash.")
                .font(.caption).foregroundStyle(Color.hydrantTextSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// One hue with direct labels: the length of the bar carries the information.
    private var categories: some View {
        let rows = model.categoryTotals.filter { $0.value > 0 }.sorted { $0.value > $1.value }
        let measured = rows.reduce(Int64(0)) { $0 + $1.value }
        let rest = max(0, model.volumes.reduce(Int64(0)) { $0 + $1.used } - measured)
        let largest = Double(max(rows.first?.value ?? 1, 1))
        return block("What takes up space") {
            ForEach(rows, id: \.key) { category, bytes in
                VStack(spacing: 3) {
                    HStack { Text(category.title); Spacer(); ByteText(bytes).foregroundStyle(Color.hydrantTextSecondary) }
                    CapacityBar(fraction: Double(bytes) / largest, height: 4)
                }
                .accessibilityElement(children: .combine)
            }
            if rest > 0 {
                HStack { Text("System and folders not scanned"); Spacer(); ByteText(rest) }.foregroundStyle(Color.hydrantTextSecondary)
                    .accessibilityElement(children: .combine)
            }
            Text("Categories are an estimate based on location and file type.").font(.caption).foregroundStyle(Color.hydrantTextSecondary)
        }
    }

    private var folders: some View {
        block("Folder access") {
            if model.access.grants.isEmpty {
                Text("Hydrant sees nothing until you choose a folder.").foregroundStyle(Color.hydrantTextSecondary)
            }
            ForEach(model.access.grants) { grant in
                VStack(alignment: .leading, spacing: 2) {
                    PathText(grant.path)
                    if model.missingFolders.contains(grant.path) {
                        Label("Hydrant can no longer access this folder.", systemImage: "exclamationmark.triangle").font(.caption)
                    }
                }
            }
            if model.access.unresolved > 0 {
                Label("Some folders were moved or disconnected. Add them again to scan them.", systemImage: "exclamationmark.triangle").font(.caption)
            }
            let unreadable = model.trees.reduce(0) { $0 + $1.summary.inaccessible }
            if unreadable > 0 {
                Text("\(unreadable) items could not be read").font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                    .help("macOS did not allow it. They are not included in the sizes.")
            }
            if !model.access.grants.isEmpty, !model.access.includesHome {
                Text("Cleanup suggestions need access to your home folder.").font(.caption).foregroundStyle(Color.hydrantTextSecondary)
            }
            Button("Add Folder…") { model.access.requestFolder(); model.refreshVolume() }.disabled(model.isBusy)
        }
    }
}

extension StorageCategory {
    var title: LocalizedStringKey {
        switch self {
        case .applications: "Applications"
        case .documents: "Documents"
        case .images: "Images"
        case .video: "Video"
        case .audio: "Audio"
        case .caches: "Caches and logs"
        case .backups: "Backups"
        case .development: "Development"
        case .aiModels: "AI Models"
        case .other: "Other files"
        }
    }
}
