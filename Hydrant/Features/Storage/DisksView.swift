import HydrantCore
import SwiftUI

/// Volumes, snapshots and device backups. For information only.
struct DisksView: View {
    @Environment(AppModel.self) private var model
    @State private var volumes: [VolumeInfo] = []
    @State private var backups: StorageLocations.Backups?

    var body: some View {
        PanelPage {
            SectionHeader(title: "Disks", note: "Volumes that share the same space appear once.", symbol: "externaldrive")
            ForEach(volumes) { CapacityPanel(volume: $0) }
            SectionHeader(title: "Backups and snapshots", note: "For information only. Hydrant does not change them.", symbol: "clock.arrow.circlepath")
                .padding(.top, Spacing.small)
            snapshots
            backupCard
        }
        .navigationTitle("Disks and Backups")
        .task(id: model.volume) {
            volumes = await Task.detached { VolumeInfo.mounted() }.value
            do { backups = try await StorageLocations.backups(policy: model.policy) } catch is CancellationError {} catch { model.show(error: error) }
        }
    }

    private var snapshots: some View {
        Panel {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Local snapshots").font(.headline)
                    Text("Time Machine and macOS updates keep snapshots on the disk. macOS deletes them by itself when space is needed, and does not let sandboxed apps list them.")
                    if let purgeable = model.volume?.purgeable, purgeable > 0 {
                        Text("Snapshots and other purgeable files: about \(purgeable.sizeText), as estimated by macOS.")
                    }
                    Text("Disk Utility lists them with View › Show APFS Snapshots.").foregroundStyle(Color.hydrantTextSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("Open Disk Utility") { Finder.openDiskUtility() }
            }
        }
    }

    private var backupCard: some View {
        Panel {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("iPhone and iPad backups").font(.headline)
                switch backups {
                case nil: ProgressView().controlSize(.small)
                case .some(.none): Text("There are no device backups on this Mac.").foregroundStyle(Color.hydrantTextSecondary)
                case .unreadable:
                    Text(model.access.includesHome ? "macOS protects this folder, so its size is unknown. This is normal."
                         : "Allow access to your home folder to see their size.").foregroundStyle(Color.hydrantTextSecondary)
                case .found(let list):
                    ForEach(list) { backup in
                        HStack {
                            Text("Backup of \(backup.modified.formatted(.dateTime.day().month().year()))")
                            Spacer()
                            ByteText(backup.bytes)
                            Button("Show in Finder") { Finder.reveal(backup.path) }.controlSize(.small)
                        }
                    }
                }
                Text("To delete a backup, connect the device or open Finder › device › Manage Backups. Hydrant never touches them.")
                    .font(.caption).foregroundStyle(Color.hydrantTextSecondary)
            }
        }
    }
}
