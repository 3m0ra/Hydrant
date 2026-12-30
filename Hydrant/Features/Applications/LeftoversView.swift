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
                    ContentUnavailableView {
                        Label("No leftovers", systemImage: "checkmark.circle")
                    } description: {
                        Text("Hydrant found no files that certainly belong to a removed app.")
                    } actions: {
                        Button("Search Again") { Task { await model.findLeftovers() } }
                    }
                } else { list(leftovers) }
            } else {
                ContentUnavailableView {
                    Label("Files of removed apps", systemImage: "puzzlepiece.extension")
                } description: {
                    Text("Looks for files named after apps that are no longer on this Mac. Anything recent or uncertain is left out.")
                } actions: {
                    Button("Search for Leftovers") { Task { await model.findLeftovers() } }.buttonStyle(.borderedProminent)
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
                        Text(leftover.bundleID)
                        Spacer()
                        ByteText(leftover.bytes)
                    }
                }
            }
            Divider()
            HStack {
                Text("If you use one of these apps from an external disk, keep its files.").foregroundStyle(.secondary)
                Spacer()
                Button("Search Again") { Task { await model.findLeftovers() } }
                Button("Review…") { model.review(items) }.buttonStyle(.borderedProminent).disabled(items.isEmpty)
            }
            .padding(Spacing.medium)
        }
    }
}
