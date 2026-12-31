import HydrantCore
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.historyEntries.isEmpty, model.simulations.isEmpty {
                EmptyState(title: "No cleanups yet", symbol: "clock.arrow.circlepath", message: "What you move to the Trash appears here, so you can put it back.")
            } else {
                List {
                    if !model.simulations.isEmpty { simulations }
                    ForEach(days, id: \.day) { day in
                        Section {
                            ForEach(day.entries) { HistoryRow(entry: $0) }
                        } header: {
                            Text(day.day, format: .dateTime.weekday(.wide).day().month(.wide).year()).font(.headline).foregroundStyle(Color.hydrantText)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .navigationTitle("History")
    }

    private var days: [(day: Date, entries: [HistoryEntry])] {
        Dictionary(grouping: model.historyEntries) { Calendar.current.startOfDay(for: $0.date) }
            .map { (day: $0.key, entries: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }

    private var simulations: some View {
        Section {
            ForEach(model.simulations) { note in
                HStack(spacing: Spacing.compact) {
                    Image(systemName: "eye").frame(width: 20).foregroundStyle(Color.hydrantAccent).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Simulation")
                        Text(note.date, format: .dateTime.hour().minute()).font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                    }
                    Spacer()
                    Text("\(note.count) would move, \(note.refused) refused").foregroundStyle(Color.hydrantTextSecondary)
                    ByteText(note.bytes)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            VStack(alignment: .leading, spacing: 1) {
                Text("Simulations of this session").font(.headline).foregroundStyle(Color.hydrantText)
                Text("They moved nothing and are forgotten when you quit.").font(.caption)
            }
        }
    }
}

private struct HistoryRow: View {
    @Environment(AppModel.self) private var model
    let entry: HistoryEntry

    private enum Outcome { case complete, partial, failed }
    private var outcome: Outcome { entry.movedCount == 0 ? .failed : entry.failedCount > 0 ? .partial : .complete }
    private var restorable: Int { entry.records.count { $0.trashedPath != nil } }
    private var isUninstall: Bool { entry.records.contains { if case .application = $0.purpose { true } else { false } } }

    var body: some View {
        DisclosureGroup {
            ForEach(entry.records) { record in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text((record.originalPath as NSString).lastPathComponent)
                        PathText(record.originalPath)
                    }
                    Spacer()
                    ByteText(record.bytes).foregroundStyle(Color.hydrantTextSecondary)
                    if record.trashedPath != nil {
                        Button("Restore") { Task { await model.restore(record) } }.controlSize(.small)
                    } else {
                        Text("Only from Finder").font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                            .help("macOS did not say where the item is in the Trash.")
                    }
                }
            }
            if entry.records.isEmpty { Text("No items to restore.").foregroundStyle(Color.hydrantTextSecondary) }
        } label: {
            HStack(spacing: Spacing.compact) {
                symbol.frame(width: 20)
                VStack(alignment: .leading, spacing: 1) {
                    Text(isUninstall ? "App removal" : "Cleanup")
                    HStack(spacing: 6) {
                        Text(entry.date, format: .dateTime.hour().minute())
                        Text(status)
                    }
                    .font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                }
                Spacer()
                Text("\(entry.movedCount) moved, \(entry.failedCount) refused").foregroundStyle(Color.hydrantTextSecondary)
                ByteText(entry.movedBytes)
            }
        }
    }

    private var symbol: some View {
        switch outcome {
        case .complete: Image(systemName: "checkmark.circle").foregroundStyle(Color.hydrantSuccess).accessibilityLabel("Completed")
        case .partial: Image(systemName: "exclamationmark.circle").foregroundStyle(Color.hydrantCaution).accessibilityLabel("Partly completed")
        case .failed: Image(systemName: "xmark.circle").foregroundStyle(Color.hydrantFailure).accessibilityLabel("Not completed")
        }
    }

    private var status: LocalizedStringKey {
        if restorable == 0 { return "Nothing left to restore" }
        if entry.records.count < entry.movedCount { return "Partly restored, \(restorable) can be restored" }
        return "\(restorable) can be restored"
    }
}
