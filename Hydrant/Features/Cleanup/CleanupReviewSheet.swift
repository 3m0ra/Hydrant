import HydrantCore
import SwiftUI

/// The only way from a selection to an actual cleanup.
struct CleanupReviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let plan: CleanupPlan
    var simulatesFirst = false
    @State private var excluded = Set<UUID>()
    @State private var report: CleanupReport?
    @State private var done: Int?
    @State private var movesForReal = false
    @State private var control = ScanControl()
    @State private var isConfirming = false

    private var chosen: CleanupPlan { CleanupPlan(items: plan.items.filter { !excluded.contains($0.id) }) }
    private var isFinished: Bool { report.map { !$0.isDryRun } ?? false }

    var body: some View {
        HStack(spacing: 0) {
            WaterColumn(volume: model.volume, forecast: isFinished ? nil : model.forecast(for: chosen.items),
                        residue: model.volume.flatMap { model.residues[$0.container] } ?? ResidueSummary(), isCleaning: done != nil && movesForReal)
                .frame(width: 190)
            VStack(alignment: .leading, spacing: Spacing.medium) {
                if let report, isFinished { result(report) } else { preview }
            }
            .padding(Spacing.large)
        }
        .frame(width: 820, height: 560)
        .background(Color.hydrantBackground)
        .foregroundStyle(Color.hydrantText)
        .tint(.hydrantAccent)
        .interactiveDismissDisabled(done != nil)
        .task { if simulatesFirst, report == nil, done == nil { run(dryRun: true) } }
        .confirmationDialog("Move \(chosen.items.count) items to the Trash?", isPresented: $isConfirming) {
            Button("Move to Trash", role: .destructive) { run(dryRun: false) }
            // Return must never be the key that moves files.
            Button("Cancel", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("The selected items take up \(chosen.estimatedBytes.sizeText). You can put them back until you empty the Trash.")
        }
    }

    @ViewBuilder private var preview: some View {
        VStack(alignment: .leading, spacing: Spacing.tiny) {
            Text("Review before cleaning").font(.title2.weight(.semibold))
            Text("Items go to the Trash. Space is freed only when you empty it.").foregroundStyle(Color.hydrantTextSecondary)
        }
        List(plan.items) { item in
            HStack(alignment: .top) {
                Toggle(isOn: Binding(get: { !excluded.contains(item.id) }, set: { value in
                    if value { excluded.remove(item.id) } else { excluded.insert(item.id) }
                    report = nil
                })) { Text("Select \(item.name)") }
                .labelsHidden()
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                    PathText(item.path)
                    Text(item.consequence.localizedKey).font(.caption).foregroundStyle(Color.hydrantTextSecondary)
                    if let failure = report?.failures.first(where: { $0.id == item.id }) {
                        Label(failure.reason.message, systemImage: "hand.raised").font(.caption).foregroundStyle(Color.hydrantCaution)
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
        .scrollContentBackground(.hidden)
        .background(Color.hydrantSurface, in: .rect(cornerRadius: Radius.control))
        .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(Color.hydrantSeparator))
        .disabled(done != nil)
        if let report {
            Label("Simulation: \(report.moved.count) items would move, \(report.failures.count) would be refused.", systemImage: "eye")
                .padding(.horizontal, Spacing.compact).padding(.vertical, Spacing.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.hydrantSelection, in: .rect(cornerRadius: Radius.control))
                .foregroundStyle(Color.hydrantOnSelection)
        }
        if let done {
            VStack(alignment: .leading, spacing: Spacing.tiny) {
                Text(movesForReal ? "Moving items to the Trash" : "Simulation in progress. Nothing is moved.").foregroundStyle(Color.hydrantTextSecondary)
                ProgressView(value: Double(done), total: Double(max(1, chosen.items.count)))
            }
        }
        HStack {
            Button("Simulate") { run(dryRun: true) }.disabled(done != nil || chosen.items.isEmpty)
                .help("Runs every safety check without moving anything.")
            Spacer()
            Button("Cancel") { if done == nil { dismiss() } else { control.cancel() } }.keyboardShortcut(.cancelAction)
            Button("Move \(chosen.estimatedBytes.sizeText) to Trash…") { isConfirming = true }
                .buttonStyle(.hydrantPrimary)
                .disabled(done != nil || chosen.items.isEmpty)
        }
    }

    @ViewBuilder private func result(_ report: CleanupReport) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tiny) {
            Text(report.wasCancelled ? "Cleanup stopped" : "Cleanup finished").foregroundStyle(Color.hydrantTextSecondary)
            Text("\(report.movedBytes.sizeText) moved to the Trash").font(.hydrantTitle).monospacedDigit()
            Text("The space will be available after you empty the Trash in Finder.").foregroundStyle(Color.hydrantTextSecondary)
        }
        Grid(alignment: .leading, horizontalSpacing: Spacing.large, verticalSpacing: 6) {
            GridRow { Text("Selected"); ByteText(report.selectedBytes) }
            GridRow { Text("Moved to the Trash"); ByteText(report.movedBytes) }
            GridRow { Text("Freed on the disk so far"); ByteText(0) }
        }
        if report.failures.isEmpty {
            Spacer()
        } else {
            Label("Not moved", systemImage: "exclamationmark.triangle").font(.headline).foregroundStyle(Color.hydrantCaution)
            List(report.failures) { failure in
                VStack(alignment: .leading) {
                    PathText(failure.path)
                    Text(failure.reason.message)
                }
            }
            .scrollContentBackground(.hidden)
        }
        HStack {
            Spacer()
            Button("Done") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.hydrantPrimary)
        }
    }

    private func run(dryRun: Bool) {
        let plan = chosen
        control = ScanControl()
        done = 0
        movesForReal = !dryRun
        Task {
            report = await model.run(plan, dryRun: dryRun, control: control) { count in
                Task { @MainActor in if done != nil { done = count } }
            }
            done = nil
        }
    }
}

/// The disk as a tank beside the list: the real level now, and a dashed line for what could follow.
private struct WaterColumn: View {
    let volume: VolumeInfo?
    let forecast: Double?
    let residue: ResidueSummary
    let isCleaning: Bool

    var body: some View {
        let level = volume.flatMap { WaterLevel.fraction(used: $0.used, total: $0.total) }
        ZStack(alignment: .topLeading) {
            Color.hydrantBackgroundAlternate
            WaterlineView(scene: WaterScene(level: level, residue: residue, forecast: forecast, activity: isCleaning ? .cleaning : .calm), showsObjects: false)
            VStack(alignment: .leading, spacing: 2) {
                if let volume, let level {
                    Text(volume.name).fontWeight(.medium)
                    Text(WaterLevel.percentage(level).percentText).font(.hydrant(34, .semibold)).monospacedDigit().foregroundStyle(Color.hydrantText)
                    Text("Used Space")
                    if let forecast {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Estimated level after emptying the Trash")
                            Text(WaterLevel.percentage(forecast).percentText).font(.headline).monospacedDigit()
                        }
                        .padding(.top, Spacing.medium)
                    }
                } else {
                    Text("Capacity not available")
                }
            }
            .font(.hydrant(12))
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Color.hydrantTextOnWater)
            .padding(Spacing.medium)
        }
        .accessibilityElement(children: .combine)
    }
}
