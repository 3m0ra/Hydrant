import HydrantCore
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.historyEntries.isEmpty {
                ContentUnavailableView("No cleanups yet", systemImage: "clock.arrow.circlepath",
                                       description: Text("What you move to the Trash appears here, so you can put it back."))
            } else {
                List(model.historyEntries) { entry in
                    DisclosureGroup {
                        ForEach(entry.records) { record in
                            HStack {
                                Text(record.originalPath.abbreviatedPath).lineLimit(1).truncationMode(.middle)
                                Spacer()
                                ByteText(record.bytes).foregroundStyle(.secondary)
                                if record.trashedPath != nil {
                                    Button("Put Back") { Task { await model.restore(record) } }.controlSize(.small)
                                }
                            }
                        }
                        if entry.records.isEmpty { Text("No items to put back.").foregroundStyle(.secondary) }
                    } label: {
                        HStack {
                            Text(entry.date, format: .dateTime.day().month().year().hour().minute())
                            Spacer()
                            Text("\(entry.movedCount) moved, \(entry.failedCount) refused").foregroundStyle(.secondary)
                            ByteText(entry.movedBytes)
                        }
                    }
                }
            }
        }
        .navigationTitle("History")
    }
}
