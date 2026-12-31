import HydrantCore
import ServiceManagement
import SwiftUI

/// For information only: changes happen in System Settings.
struct LoginItemsView: View {
    @Environment(AppModel.self) private var model
    @State private var items: [BackgroundItem]?

    var body: some View {
        VStack(spacing: 0) {
            if let items {
                if items.isEmpty {
                    EmptyState(title: "No background items found", symbol: "power", message: "System Settings shows apps that open at login.")
                } else { list(items) }
            } else { ProgressView().frame(maxHeight: .infinity) }
            SelectionBar(count: 0, bytes: 0) {
                Text("macOS does not tell apps what opens at login or what you turned off. System Settings has the complete list.")
            } actions: {
                Button("Open Login Items Settings") { SMAppService.openSystemSettingsLoginItems() }.buttonStyle(.hydrantPrimary)
            }
        }
        .navigationTitle("Login Items")
        .task(id: model.access.paths) {
            let folders = model.backgroundFolders
            items = await Task.detached { BackgroundItems.find(in: folders) }.value
        }
    }

    private func list(_ items: [BackgroundItem]) -> some View {
        List {
            ForEach(BackgroundItem.Scope.allCases, id: \.self) { scope in
                let group = items.filter { $0.scope == scope }
                if !group.isEmpty {
                    Section(scope.title) {
                        ForEach(group) { item in
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.label)
                                    if let program = item.program { PathText(program) }
                                    if item.programIsMissing {
                                        Label("Its program is no longer on this Mac.", systemImage: "questionmark.circle").font(.caption)
                                    }
                                }
                                Spacer()
                                Text(item.startsAutomatically ? "Starts by itself" : "Starts when needed").foregroundStyle(Color.hydrantTextSecondary)
                                Button("Show in Finder", systemImage: "magnifyingglass.circle") { Finder.reveal(item.path) }
                                    .labelStyle(.iconOnly).buttonStyle(.borderless).help("Show in Finder")
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }
}

private extension BackgroundItem.Scope {
    var title: LocalizedStringKey {
        switch self {
        case .user: "Only for you"
        case .everyone: "For every user of this Mac"
        case .system: "System services installed by apps"
        }
    }
}
