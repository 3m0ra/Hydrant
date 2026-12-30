import HydrantCore
import SwiftUI

struct DuplicatesView: View {
    @Environment(AppModel.self) private var model
    @State private var checked = Set<String>()

    var body: some View {
        Group {
            if !model.hasScanned || model.scan.isRunning {
                NeedsScanView(symbol: "plus.square.on.square")
            } else if let progress = model.duplicateProgress {
                running(progress)
            } else if let groups = model.duplicates {
                if groups.isEmpty {
                    ContentUnavailableView {
                        Label("No duplicates", systemImage: "checkmark.circle")
                    } description: {
                        Text("No two files have exactly the same content.")
                    } actions: {
                        Button("Search Again") { model.findDuplicates() }
                    }
                } else { results(groups) }
            } else { intro }
        }
        .navigationTitle("Duplicates")
    }

    private var intro: some View {
        ContentUnavailableView {
            Label("Find identical files", systemImage: "plus.square.on.square")
        } description: {
            Text("Unlike the analysis, this reads the content of files that have the same size. Everything stays on this Mac and nothing is recorded.")
        } actions: {
            Button("Search for Duplicates") { model.findDuplicates() }.buttonStyle(.borderedProminent)
        }
    }

    private func running(_ progress: DuplicateProgress) -> some View {
        VStack(spacing: Spacing.medium) {
            if progress.totalBytes > 0 {
                ProgressView(value: Double(min(progress.comparedBytes, progress.totalBytes)), total: Double(progress.totalBytes))
                Text("Read \(progress.comparedBytes.formatted(.byteCount(style: .file))) of \(progress.totalBytes.formatted(.byteCount(style: .file)))")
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
        .frame(maxWidth: 420)
    }

    private func results(_ groups: [DuplicateGroup]) -> some View {
        let items = groups.flatMap { DuplicateFinder.cleanupItems(group: $0, removing: checked) ?? [] }
        return VStack(spacing: 0) {
            List(groups) { group in
                Section {
                    ForEach(group.files) { file in
                        Toggle(isOn: binding(file, in: group)) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text((file.path as NSString).lastPathComponent)
                                Text(file.path.abbreviatedPath).font(.caption).foregroundStyle(.secondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                        }
                        // The last copy left cannot be ticked.
                        .disabled(!checked.contains(file.path) && remaining(group) == 1)
                        .contextMenu { Button("Show in Finder") { Finder.reveal(file.path) } }
                    }
                } header: {
                    HStack {
                        Text("\(group.files.count) copies of \(group.fileSize.formatted(.byteCount(style: .file)))")
                        Spacer()
                        if group.sharesStorage {
                            Text("Some copies already share space").help("APFS clones take up space only once.")
                        }
                        Text("Recoverable: \(group.recoverableBytes.formatted(.byteCount(style: .file)))")
                    }
                }
            }
            Divider()
            HStack {
                Text("Tick the copies to remove. One always stays.").foregroundStyle(.secondary)
                Spacer()
                Button("Review…") { model.review(items) }.buttonStyle(.borderedProminent).disabled(items.isEmpty)
            }
            .padding(Spacing.medium)
        }
    }

    private func remaining(_ group: DuplicateGroup) -> Int { group.files.count { !checked.contains($0.path) } }

    private func binding(_ file: DuplicateFile, in group: DuplicateGroup) -> Binding<Bool> {
        Binding(get: { checked.contains(file.path) }, set: { value in
            if !value { checked.remove(file.path) } else if remaining(group) > 1 { checked.insert(file.path) }
        })
    }
}
