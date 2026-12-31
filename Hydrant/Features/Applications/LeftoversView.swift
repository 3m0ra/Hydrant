import HydrantCore
import SwiftUI

struct LeftoversView: View {
    @Environment(AppModel.self) private var model
    @State private var checked = Set<String>()

    var body: some View {
        Group {
            if !model.access.includesHome {
                NeedsHomeView(explanation: "Leftovers are in your home folder, in Library.")
            } else if model.isFindingLeftovers {
                ProgressView("Comparing files with installed apps")
            } else if let leftovers = model.leftovers {
                if leftovers.isEmpty {
                    EmptyState(title: "No leftovers", symbol: "checkmark.circle", message: "Hydrant found no files that certainly belong to a removed app.") {
                        Button("Search Again") { Task { await model.findLeftovers() } }
                    }
                } else { list(leftovers) }
            } else {
                EmptyState(title: "Files of removed apps", symbol: "archivebox", message: "Looks for files named after apps that are no longer on this Mac. Anything recent or uncertain is left out.") {
                    Button("Search for Leftovers") { Task { await model.findLeftovers() } }.buttonStyle(.hydrantPrimaryLarge)
                }
            }
        }
        .navigationTitle("Leftovers")
    }

    private func list(_ leftovers: [Leftover]) -> some View {
        let items = leftovers.flatMap(\.items).filter { checked.contains($0.id) }.compactMap(\.cleanupItem)
        return VStack(spacing: 0) {
            List(leftovers) { leftover in
                Section {
                    ForEach(leftover.items) { item in
                        if item.cleanupItem != nil {
                            Toggle(isOn: Binding(get: { checked.contains(item.id) },
                                                 set: { if $0 { checked.insert(item.id) } else { checked.remove(item.id) } })) {
                                AppDataLabel(item: item)
                            }
                        } else { AppDataLabel(item: item) }
                    }
                } header: {
                    HStack {
                        Image(systemName: "app.dashed").accessibilityHidden(true)
                        Text(leftover.bundleID).textSelection(.enabled)
                        Spacer()
                        ByteText(leftover.bytes)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            SelectionBar(count: items.count, bytes: items.reduce(0) { $0 + $1.estimatedBytes }) {
                Text("If you use one of these apps from an external disk, keep its files.")
            } actions: {
                Button("Search Again") { Task { await model.findLeftovers() } }
                ReviewButtons(items: items)
            }
        }
    }
}
