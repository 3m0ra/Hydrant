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
                    ContentUnavailableView("No cloud folders", systemImage: "icloud",
                                           description: Text("Hydrant found no iCloud Drive, Dropbox, Google Drive or OneDrive folder."))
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
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                ForEach(folders) { folder in
                    Card {
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(folder.name).font(.headline)
                                if folder.isReadable {
                                    Text("On this Mac: \(folder.localFiles) files, \(folder.localBytes.sizeText)")
                                    Text("Only online: \(folder.onlineFiles) files, \(folder.onlineBytes.sizeText)").foregroundStyle(.secondary)
                                } else {
                                    Text("macOS did not allow it. They are not included in the sizes.").foregroundStyle(.secondary)
                                }
                            }
                            .monospacedDigit()
                            Spacer()
                            Button("Show in Finder") { Finder.reveal(folder.path) }
                        }
                    }
                }
                Card {
                    Label("Deleting a synced file removes it from every device. To free space here, choose Remove Download in Finder: the online copy stays. Hydrant never removes synced files.", systemImage: "info.circle")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Spacing.large)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }
}
