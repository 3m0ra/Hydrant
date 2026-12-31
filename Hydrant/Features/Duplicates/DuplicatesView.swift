import HydrantCore
import SwiftUI

struct DuplicatesView: View {
    @Environment(AppModel.self) private var model
    @State private var checked = Set<String>()

    var body: some View {
        Group {
            if !model.hasScanned || model.scan.isRunning {
                NeedsScanView(symbol: "doc.on.doc")
            } else if let progress = model.duplicateProgress {
                running(progress)
            } else if let groups = model.duplicates {
                if groups.isEmpty {
                    EmptyState(title: "No duplicates", symbol: "checkmark.circle", message: "No two files have exactly the same content.") {
                        Button("Search Again") { model.findDuplicates() }
                    }
                } else { results(groups) }
            } else { intro }
        }
        .navigationTitle("Duplicates")
    }

    private var intro: some View {
        EmptyState(title: "Find identical files", symbol: "doc.on.doc", message: "Unlike the scan, this reads the content of files that have the same size. Everything stays on this Mac and nothing is recorded.") {
            Button("Search for Duplicates") { model.findDuplicates() }.buttonStyle(.hydrantPrimaryLarge)
        }
    }

    private func running(_ progress: DuplicateProgress) -> some View {
        VStack(spacing: Spacing.medium) {
            if progress.totalBytes > 0 {
                ProgressView(value: Double(min(progress.comparedBytes, progress.totalBytes)), total: Double(progress.totalBytes))
                Text("Read \(progress.comparedBytes.sizeText) of \(progress.totalBytes.sizeText)")
                    .monospacedDigit()
            } else {
                ProgressView().progressViewStyle(.linear)
                Text("Looking for files of the same size")
            }
            HStack {
                Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                Button("Cancel") { model.cancel() }.keyboardShortcut(.cancelAction)
            }
        }
        .tint(.hydrantAccent)
        .foregroundStyle(Color.hydrantTextSecondary)
        .frame(maxWidth: 420)
    }

    private func results(_ groups: [DuplicateGroup]) -> some View {
        let items = groups.flatMap { DuplicateFinder.cleanupItems(group: $0, removing: checked) ?? [] }
        return VStack(spacing: 0) {
            List(groups) { group in
                Section {
                    ForEach(group.files) { file in
                        Toggle(isOn: binding(file, in: group)) {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text((file.path as NSString).lastPathComponent)
                                    PathText(file.path)
                                }
                                Spacer()
                                ByteText(file.snapshot.allocatedSize).foregroundStyle(Color.hydrantTextSecondary)
                                fate(of: file)
                            }
                        }
                        // The last copy left cannot be ticked.
                        .disabled(!checked.contains(file.path) && remaining(group) == 1)
                        .contextMenu { Button("Show in Finder") { Finder.reveal(file.path) } }
                    }
                } header: {
                    HStack {
                        Image(systemName: "doc.on.doc").accessibilityHidden(true)
                        Text((group.files[0].path as NSString).lastPathComponent).font(.headline).foregroundStyle(Color.hydrantText).lineLimit(1)
                        Text("\(group.files.count) copies of \(group.fileSize.sizeText)")
                        Spacer()
                        if group.sharesStorage {
                            Text("Some copies already share space").help("APFS clones take up space only once.")
                        }
                        Text("Recoverable: \(group.recoverableBytes.sizeText)")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            SelectionBar(count: items.count, bytes: items.reduce(0) { $0 + $1.estimatedBytes }) {
                Text("Tick the copies to remove. One always stays.")
            } actions: {
                ReviewButtons(items: items)
            }
        }
    }

    private func fate(of file: DuplicateFile) -> some View {
        let goes = checked.contains(file.path)
        return Label(goes ? "To the Trash" : "Stays", systemImage: goes ? "trash" : "checkmark.shield")
            .font(.callout.weight(goes ? .medium : .regular))
            .foregroundStyle(goes ? Color.hydrantCaution : .hydrantTextSecondary)
            .frame(width: 110, alignment: .leading)
    }

    private func remaining(_ group: DuplicateGroup) -> Int { group.files.count { !checked.contains($0.path) } }

    private func binding(_ file: DuplicateFile, in group: DuplicateGroup) -> Binding<Bool> {
        Binding(get: { checked.contains(file.path) }, set: { value in
            if !value { checked.remove(file.path) } else if remaining(group) > 1 { checked.insert(file.path) }
        })
    }
}
