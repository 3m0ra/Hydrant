import HydrantCore
import SwiftUI

/// Files kept in sync by cloud services. For information only.
struct CloudView: View {
    @Environment(AppModel.self) private var model
    @State private var folders: [CloudFolder]?

    var body: some View {
        Group {
            if !model.access.includesHome {
                NeedsHomeView(explanation: "Cloud folders are inside your home folder.")
            } else if let folders {
                if folders.isEmpty {
                    EmptyState(title: "No cloud folders", symbol: "icloud", message: "Hydrant found no iCloud Drive, Dropbox, Google Drive or OneDrive folder.")
                } else { content(folders) }
            } else { ProgressView("Measuring cloud folders") }
        }
        .navigationTitle("Cloud")
        .task(id: model.access.paths) {
            guard model.access.includesHome else { return }
            do { folders = try await StorageLocations.cloudFolders(policy: model.policy) } catch is CancellationError {} catch { model.show(error: error) }
        }
    }

    private func content(_ folders: [CloudFolder]) -> some View {
        let total = max(1, folders.reduce(Int64(0)) { $0 + $1.localBytes + $1.onlineBytes })
        return PanelPage {
            SectionHeader(title: "Synced folders", note: "For information only. Hydrant never removes synced files.", symbol: "icloud")
            ForEach(folders) { folder in
                Panel {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(folder.name).font(.headline)
                            if folder.isReadable {
                                CapacityBar(fraction: Double(folder.localBytes) / Double(total), height: 4).frame(maxWidth: 320)
                                Text("On this Mac: \(folder.localFiles) files, \(folder.localBytes.sizeText)")
                                Text("Only online: \(folder.onlineFiles) files, \(folder.onlineBytes.sizeText)").foregroundStyle(Color.hydrantTextSecondary)
                            } else {
                                Text("macOS did not allow it. They are not included in the sizes.").foregroundStyle(Color.hydrantTextSecondary)
                            }
                        }
                        .monospacedDigit()
                        Spacer()
                        Button("Show in Finder") { Finder.reveal(folder.path) }
                    }
                }
            }
            Label("Deleting a synced file removes it from every device. To free space here, choose Remove Download in Finder: the online copy stays. Hydrant never removes synced files.", systemImage: "info.circle")
                .foregroundStyle(Color.hydrantTextSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
