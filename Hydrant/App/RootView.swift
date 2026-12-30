import HydrantCore
import SwiftUI

enum Destination: Hashable {
    case overview, cleanup(CleanupSection), diskMap, largeFiles, duplicates, history
    case applications, leftovers, backups, cloud, loginItems
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(selection: $model.destination) {
                Label("Overview", systemImage: "gauge.with.dots.needle.33percent").tag(Destination.overview)
                Section("Cleanup") {
                    Label("System", systemImage: "macwindow").tag(Destination.cleanup(.system))
                    Label("Developer", systemImage: "hammer").tag(Destination.cleanup(.developer))
                    Label("AI Models", systemImage: "cpu").tag(Destination.cleanup(.ai))
                    Label("Media", systemImage: "film").tag(Destination.cleanup(.media))
                }
                Section("Applications") {
                    Label("Installed Apps", systemImage: "square.grid.2x2").tag(Destination.applications)
                    Label("Leftovers", systemImage: "puzzlepiece.extension").tag(Destination.leftovers)
                }
                Section("Storage") {
                    Label("Disk Map", systemImage: "square.grid.3x3.square").tag(Destination.diskMap)
                    Label("Large Files", systemImage: "doc.badge.arrow.up").tag(Destination.largeFiles)
                    Label("Duplicates", systemImage: "plus.square.on.square").tag(Destination.duplicates)
                    Label("Disks and Backups", systemImage: "externaldrive").tag(Destination.backups)
                    Label("Cloud", systemImage: "icloud").tag(Destination.cloud)
                }
                Section("Activity") {
                    Label("Login Items", systemImage: "power").tag(Destination.loginItems)
                    Label("History", systemImage: "clock.arrow.circlepath").tag(Destination.history)
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 210, max: 280)
        } detail: {
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(item: $model.pendingPlan) { CleanupReviewSheet(plan: $0) }
        .alert("Something went wrong", isPresented: $model.isShowingError) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .task { await model.start() }
    }

    @ViewBuilder private var detail: some View {
        switch model.destination ?? .overview {
        case .overview: DashboardView()
        case .cleanup(let section): CleanupView(section: section).id(section)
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
