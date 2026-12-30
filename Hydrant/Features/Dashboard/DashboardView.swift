import HydrantCore
import SwiftUI

struct DashboardView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if let volume = model.volume { DiskCard(volume: volume) }
                scanCard
                if model.hasScanned {
                    if model.access.includesHome { recoverable }
                    CategoryCard(totals: model.categoryTotals, used: model.volume?.used ?? 0)
                }
                accessCard
            }
            .padding(Spacing.large)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Overview")
    }

    private var scanCard: some View {
        Card {
            if model.scan.isRunning {
                ScanStatusView()
            } else {
                HStack(spacing: 12) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: 56, height: 56)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        if let date = model.lastScan {
                            Text("Last analysis: \(date.formatted(.relative(presentation: .named)))").font(.headline)
                        } else {
                            Text("Find out what takes up space").font(.headline)
                        }
                        Text("The analysis only reads sizes and dates. It changes nothing.").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Analyze My Mac") { model.analyze() }
                        .buttonStyle(.borderedProminent).tint(.hydrantRed).controlSize(.large)
                        .disabled(model.isBusy)
                }
            }
        }
    }

    private var recoverable: some View {
        let removable = model.findings.filter { $0.cleanupItem != nil }
        let low = removable.filter { $0.risk == .low }.reduce(Int64(0)) { $0 + $1.allocatedBytes }
        let review = removable.filter { $0.risk != .low }.reduce(Int64(0)) { $0 + $1.allocatedBytes }
        let moved = model.historyEntries.reduce(Int64(0)) { $0 + $1.movedBytes }
        return Grid(horizontalSpacing: Spacing.medium) {
            GridRow {
                figure("Removable, low risk", low, "Recreated automatically when needed.")
                figure("Removable, to review", review, "Check that you no longer need it.")
                figure("Moved to the Trash so far", moved, model.historyEntries.first.map {
                    "Last cleanup: \($0.date.formatted(.relative(presentation: .named))). Space is freed when you empty the Trash."
                } ?? "Space is freed when you empty the Trash.")
            }
        }
    }

    private func figure(_ title: LocalizedStringKey, _ bytes: Int64, _ note: LocalizedStringKey) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.callout).foregroundStyle(.secondary)
                ByteText(bytes).font(.title2.weight(.semibold))
                Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .combine)
    }

    private var accessCard: some View {
        Card {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "folder.badge.person.crop").foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Folder access").font(.headline)
                    if model.access.grants.isEmpty {
                        Text("Hydrant sees nothing until you choose a folder.").foregroundStyle(.secondary)
                    } else {
                        Text(model.access.paths.map(\.abbreviatedPath).formatted(.list(type: .and)))
                            .foregroundStyle(.secondary).lineLimit(2)
                        if !model.access.includesHome {
                            Text("Cleanup suggestions need access to your home folder.").foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
                Button("Add Folder…") { model.access.requestFolder() }.disabled(model.isBusy)
            }
        }
    }
}

struct DiskCard: View {
    let volume: VolumeInfo
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(alignment: .firstTextBaseline) {
                    Text(volume.name).font(.headline)
                    Spacer()
                    Text("\(volume.available.sizeText) free of \(volume.total.sizeText)")
                        .monospacedDigit()
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(Color.dataFill).frame(width: proxy.size.width * volume.usedFraction)
                    }
                }
                .frame(height: 10)
                .accessibilityHidden(true)
                HStack {
                    Text("\(volume.used.sizeText) used (\(volume.usedFraction.formatted(.percent.precision(.fractionLength(0)))))")
                    if volume.purgeable > 0 {
                        Spacer()
                        Text("macOS can free about \(volume.purgeable.sizeText) more by itself")
                            .help("An estimate made by macOS. It includes local snapshots and purgeable caches.")
                    }
                }
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One hue with direct labels: the length of the bar carries the information.
private struct CategoryCard: View {
    let totals: [StorageCategory: Int64]
    let used: Int64

    var body: some View {
        let rows = totals.filter { $0.value > 0 }.sorted { $0.value > $1.value }
        let measured = rows.reduce(Int64(0)) { $0 + $1.value }
        let rest = max(0, used - measured)
        let largest = Double(max(rows.first?.value ?? 1, rest, 1))
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("What takes up space").font(.headline)
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                    ForEach(rows, id: \.key) { row($0.key.title, $0.value, largest, Color.dataFill) }
                    if rest > 0 { row("System and folders not analyzed", rest, largest, Color.dataFill.opacity(0.35)) }
                }
                Text("Categories are an estimate based on location and file type.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func row(_ title: LocalizedStringKey, _ bytes: Int64, _ largest: Double, _ fill: Color) -> some View {
        GridRow {
            Text(title)
            GeometryReader { proxy in
                UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4)
                    .fill(fill)
                    .frame(width: max(2, proxy.size.width * Double(bytes) / largest))
            }
            .frame(height: 12)
            .accessibilityHidden(true)
            ByteText(bytes).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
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
