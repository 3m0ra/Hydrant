import HydrantCore
import SwiftUI

/// The only way from a selection to an actual cleanup.
struct CleanupReviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: CleanupPlan
    @State private var excluded = Set<UUID>()
    @State private var report: CleanupReport?
    @State private var done: Int?
    @State private var control = ScanControl()
    @State private var isConfirming = false

    private var chosen: CleanupPlan { CleanupPlan(items: plan.items.filter { !excluded.contains($0.id) }) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            if let report, !report.isDryRun { result(report) } else { preview }
        }
        .padding(Spacing.large)
        .frame(width: 640, height: 520)
        .interactiveDismissDisabled(done != nil)
        .confirmationDialog("Move \(chosen.items.count) items to the Trash?", isPresented: $isConfirming) {
            Button("Move to Trash") { run(dryRun: false) }
        } message: {
            Text("You can put them back until you empty the Trash.")
        }
    }

    @ViewBuilder private var preview: some View {
        Text("Review before cleaning").font(.title2.weight(.semibold))
        Text("Items go to the Trash. Space is freed only when you empty it.").foregroundStyle(.secondary)
        List(plan.items) { item in
            HStack(alignment: .top) {
                Toggle(isOn: Binding(get: { !excluded.contains(item.id) }, set: { value in
                    if value { excluded.remove(item.id) } else { excluded.insert(item.id) }
                    report = nil
                })) { Text("Select \(item.name)") }
                .labelsHidden()
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                    Text(item.path.abbreviatedPath).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    Text(item.consequence.localizedKey).font(.caption).foregroundStyle(.secondary)
                    if let failure = report?.failures.first(where: { $0.id == item.id }) {
                        Label(failure.reason.message, systemImage: "hand.raised").font(.caption)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    ByteText(item.estimatedBytes)
                    RiskBadge(risk: item.risk)
                }
            }
            .padding(.vertical, 2)
        }
        .disabled(done != nil)
        if let report {
            Text("Simulation: \(report.moved.count) items would move, \(report.failures.count) would be refused.")
        }
        if let done { ProgressView(value: Double(done), total: Double(max(1, chosen.items.count))) }
        HStack {
            Button("Simulate") { run(dryRun: true) }.disabled(done != nil || chosen.items.isEmpty)
                .help("Runs every safety check without moving anything.")
            Spacer()
            Button("Cancel") { if done == nil { dismiss() } else { control.cancel() } }.keyboardShortcut(.cancelAction)
            Button("Move \(chosen.estimatedBytes.formatted(.byteCount(style: .file))) to Trash…") { isConfirming = true }
                .buttonStyle(.borderedProminent)
                .disabled(done != nil || chosen.items.isEmpty)
        }
    }

    @ViewBuilder private func result(_ report: CleanupReport) -> some View {
        Text(report.wasCancelled ? "Cleanup stopped" : "Cleanup finished").font(.title2.weight(.semibold))
        Grid(alignment: .leading, horizontalSpacing: Spacing.large, verticalSpacing: 6) {
            GridRow { Text("Selected"); ByteText(report.selectedBytes) }
            GridRow { Text("Moved to the Trash"); ByteText(report.movedBytes) }
            GridRow { Text("Freed on the disk so far"); ByteText(0) }
        }
        Text("The space is still in use. Empty the Trash in Finder when you are sure.").foregroundStyle(.secondary)
        if report.failures.isEmpty {
            Spacer()
        } else {
            Text("Not moved").font(.headline)
            List(report.failures) { failure in
                VStack(alignment: .leading) {
                    Text(failure.path.abbreviatedPath).lineLimit(1).truncationMode(.middle)
                    Text(failure.reason.message).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        HStack {
            Spacer()
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
        }
    }

    private func run(dryRun: Bool) {
        let plan = chosen
        control = ScanControl()
        done = 0
        Task {
            report = await model.run(plan, dryRun: dryRun, control: control) { count in
                Task { @MainActor in if done != nil { done = count } }
            }
            done = nil
        }
    }
}
