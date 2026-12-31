import AppKit
import HydrantCore
import SwiftUI

enum Destination: Hashable {
    /// Without a section, every category together.
    case overview, cleanup(CleanupSection?), diskMap, largeFiles, duplicates, history
    case applications, leftovers, backups, cloud, loginItems
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            Sidebar(selection: $model.destination)
                .navigationSplitViewColumnWidth(min: Metrics.sidebar.min, ideal: Metrics.sidebar.ideal, max: Metrics.sidebar.max)
        } detail: {
            detail
                .fillsPane()
                .background(Color.hydrantBackground)
                .toolbarBackground(Color.hydrantBackground, for: .windowToolbar)
        }
        .foregroundStyle(Color.hydrantText)
        .sheet(item: $model.pendingPlan) { CleanupReviewSheet(plan: $0, simulatesFirst: model.simulatesFirst) }
        .alert("Something went wrong", isPresented: $model.isShowingError) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .task { await model.start() }
        // The Trash may have been emptied in the meantime.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in model.refreshVolume() }
    }

    @ViewBuilder private var detail: some View {
        switch model.destination ?? .overview {
        case .overview: OverviewView()
        case .cleanup(let section): CleanupView(section: section)
        case .diskMap: DiskMapView()
        case .largeFiles: LargeFilesView()
        case .duplicates: DuplicatesView()
        case .history: HistoryView()
        case .applications: ApplicationsView()
        case .leftovers: LeftoversView()
        case .backups: DisksView()
        case .cloud: CloudView()
        case .loginItems: LoginItemsView()
        }
    }
}

struct Sidebar: View {
    @Binding var selection: Destination?

    /// Every cleanup section belongs to the same row.
    private var row: Binding<Destination?> {
        Binding(get: { if case .cleanup = selection { .cleanup(nil) } else { selection } }, set: { selection = $0 })
    }

    var body: some View {
        List(selection: row) {
            item("Overview", "drop", .overview)
            Section("Analysis") {
                item("Disk Map", "chart.pie", .diskMap)
                item("Large Files", "doc", .largeFiles)
                item("Duplicates", "doc.on.doc", .duplicates)
            }
            Section("Cleanup") {
                item("Cleanup", "sparkles", .cleanup(nil))
                item("Applications", "square.grid.2x2", .applications)
                item("Leftovers", "archivebox", .leftovers)
            }
            Section("Information") {
                item("Disks and Backups", "externaldrive", .backups)
                item("Cloud", "icloud", .cloud)
                item("Login Items", "power", .loginItems)
            }
            Section("Activity") {
                item("History", "clock.arrow.circlepath", .history)
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Color.hydrantSidebar)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: Spacing.small) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 32, height: 32).accessibilityHidden(true)
                Text("Hydrant").font(.hydrant(15, .semibold))
                Spacer()
            }
            .padding(.horizontal, Spacing.medium)
            .padding(.bottom, Spacing.small)
        }
    }

    private func item(_ title: LocalizedStringKey, _ symbol: String, _ destination: Destination) -> some View {
        Label(title, systemImage: symbol).tag(destination)
    }
}
