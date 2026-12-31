import HydrantCore
import SwiftUI

/// A quiet surface for a group of facts. Told apart by tone, not by shadows or borders.
struct Panel<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.hydrantSurface, in: .rect(cornerRadius: Radius.panel))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(Color.hydrantSeparator, lineWidth: 1))
    }
}

/// Scrolling page of panels, used by the sections that only inform.
struct PanelPage<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.medium) { content }
                .padding(Spacing.large)
                .frame(maxWidth: Metrics.readableWidth)
                .frame(maxWidth: .infinity)
        }
    }
}

struct SectionHeader: View {
    let title: LocalizedStringKey
    var note: LocalizedStringKey?
    var symbol: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            if let symbol { Image(systemName: symbol).foregroundStyle(Color.hydrantAccent).accessibilityHidden(true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.hydrantSection).foregroundStyle(Color.hydrantText)
                if let note { Text(note).foregroundStyle(Color.hydrantTextSecondary).fixedSize(horizontal: false, vertical: true) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A share as a thin line of water. Always next to the figures it draws.
struct CapacityBar: View {
    let fraction: Double
    var height: CGFloat = 8
    var color: Color = .hydrantWater

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.hydrantWaterTrack)
                if fraction > 0 { Capsule().fill(color).frame(width: max(height, proxy.size.width * min(1, fraction))) }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Disk capacity with the same level as the overview, in one line.
struct CapacityPanel: View {
    let volume: VolumeInfo
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: Spacing.small) {
                HStack(alignment: .firstTextBaseline) {
                    Label(volume.name, systemImage: volume.isInternal ? "internaldrive" : "externaldrive").font(.headline)
                    Spacer()
                    Text("\(volume.available.sizeText) free of \(volume.total.sizeText)")
                }
                CapacityBar(fraction: volume.usedFraction)
                VolumeNote(volume: volume).font(.callout).foregroundStyle(Color.hydrantTextSecondary)
            }
            .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

struct VolumeNote: View {
    let volume: VolumeInfo
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { used; Spacer(); purgeable }
            VStack(alignment: .leading, spacing: 2) { used; purgeable }
        }
        .monospacedDigit()
    }
    private var used: some View { Text("\(volume.used.sizeText) used (\(WaterLevel.percentage(volume.usedFraction).percentText))") }
    @ViewBuilder private var purgeable: some View {
        if volume.purgeable > 0 {
            Text("macOS can free about \(volume.purgeable.sizeText) more by itself")
                .fixedSize(horizontal: false, vertical: true)
                .help("An estimate made by macOS. It includes local snapshots and purgeable caches.")
        }
    }
}

/// Stays at the bottom of a section and says what is selected before anything can happen to it.
struct SelectionBar<Hint: View, Actions: View>: View {
    let count: Int
    let bytes: Int64
    @ViewBuilder let hint: Hint
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(spacing: Spacing.compact) {
            if count > 0 {
                Text("\(count) selected · \(bytes.sizeText)").font(.body.weight(.medium)).monospacedDigit().foregroundStyle(Color.hydrantText)
            }
            hint.foregroundStyle(Color.hydrantTextSecondary).lineLimit(2)
            Spacer(minLength: Spacing.small)
            actions
        }
        .padding(.horizontal, Spacing.medium)
        .padding(.vertical, Spacing.compact)
        .background(count > 0 ? Color.hydrantSelection : .hydrantBackgroundAlternate)
        .overlay(alignment: .top) { Rectangle().fill(Color.hydrantSeparator).frame(height: 1) }
        .animation(Motion.selection, value: count > 0)
    }
}

/// The two steps that lead to a cleanup. Neither moves anything by itself.
struct ReviewButtons: View {
    @Environment(AppModel.self) private var model
    let items: [CleanupItem]
    var isBlocked = false

    var body: some View {
        Group {
            Button("Simulate") { model.review(items, simulating: true) }
                .help("Runs every safety check without moving anything.")
            Button("Review Selection…") { model.review(items) }.buttonStyle(.hydrantPrimary)
        }
        .disabled(items.isEmpty || isBlocked)
    }
}

/// An empty section: a drop with a symbol, what it means, and what to do next.
struct EmptyState<Actions: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    let message: LocalizedStringKey
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: Spacing.compact) {
            ZStack {
                Ripples().stroke(Color.hydrantWater.opacity(0.45), lineWidth: 1.5).frame(width: 128, height: 34).offset(y: 34)
                Image(systemName: symbol).font(.hydrant(34, .light)).foregroundStyle(Color.hydrantAccent)
            }
            .frame(height: 96)
            .accessibilityHidden(true)
            Text(title).font(.title2.weight(.semibold)).foregroundStyle(Color.hydrantText)
            Text(message).foregroundStyle(Color.hydrantTextSecondary).multilineTextAlignment(.center).frame(maxWidth: 420)
                .fixedSize(horizontal: false, vertical: true)
            HStack { actions }.padding(.top, Spacing.tiny)
        }
        .padding(Spacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyState where Actions == EmptyView {
    init(title: LocalizedStringKey, symbol: String, message: LocalizedStringKey) {
        self.init(title: title, symbol: symbol, message: message) { EmptyView() }
    }
}

/// Rings on still water.
private struct Ripples: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            for inset in [0, 0.17, 0.34] { path.addEllipse(in: rect.insetBy(dx: rect.width * inset, dy: rect.height * inset)) }
        }
    }
}

/// Asks for a scan when a section has nothing to work on.
struct NeedsScanView: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    var body: some View {
        if model.scan.isRunning {
            ScanStatusView().frame(maxWidth: 420).padding(Spacing.large)
        } else if model.access.grants.isEmpty {
            EmptyState(title: "No folders chosen", symbol: symbol, message: "Choose the folders to scan. Your files stay on this Mac.") {
                Button("Choose Folders") { model.access.requestFolder(); model.refreshVolume() }.buttonStyle(.hydrantPrimaryLarge)
            }
        } else {
            EmptyState(title: "Nothing scanned yet", symbol: symbol, message: "The scan only reads sizes and dates. It changes nothing.") {
                Button("Scan") { model.analyze() }.buttonStyle(.hydrantPrimaryLarge)
            }
        }
    }
}

struct ScanStatusView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            switch model.scan {
            case .idle: EmptyView()
            case .measuring(let progress):
                // The number of files is unknown beforehand, so no invented percentage.
                ProgressView().progressViewStyle(.linear)
                Text("Measuring folders: \(progress.items) items, \(progress.allocatedBytes.sizeText)")
                    .monospacedDigit()
            case .examining(let done, let total):
                ProgressView(value: Double(done), total: Double(max(total, 1)))
                Text("Looking for items you can remove")
            }
            HStack {
                Button(model.isPaused ? "Resume" : "Pause") { model.togglePause() }
                Button("Stop Scan") { model.cancel() }.keyboardShortcut(.cancelAction)
            }
        }
        .tint(.hydrantAccent)
        .foregroundStyle(Color.hydrantTextSecondary)
        .accessibilityElement(children: .contain)
    }
}

/// Shown by sections that are useless without the home folder.
struct NeedsHomeView: View {
    @Environment(AppModel.self) private var model
    let explanation: LocalizedStringKey
    var body: some View {
        EmptyState(title: "Home folder needed", symbol: "folder.badge.questionmark", message: explanation) {
            Button("Add Folder…") { model.access.requestFolder(); model.refreshVolume() }.buttonStyle(.hydrantPrimary)
        }
    }
}

extension Int {
    /// A whole percentage in the user's language.
    var percentText: String { (Double(self) / 100).formatted(.percent.precision(.fractionLength(0))) }
}

extension View {
    /// Fills the space it gets and never asks for more. Split views and inspectors measure their content at no width,
    /// where text becomes very tall: without these minimums it would grow past the window.
    func fillsPane() -> some View {
        frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
    }
}
