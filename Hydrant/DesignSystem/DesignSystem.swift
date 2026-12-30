import HydrantCore
import SwiftUI

enum Spacing {
    static let small: CGFloat = 8
    static let medium: CGFloat = 16
    static let large: CGFloat = 24
    static let corner: CGFloat = 10
}

extension Color {
    /// Only for the main "Analyze" action and the brand itself. Never for warnings or removal.
    static let hydrantRed = Color(red: 0xE5 / 255, green: 0x39 / 255, blue: 0x35 / 255)
    /// Neutral fill for data.
    static let dataFill = Color(nsColor: .secondaryLabelColor)
}

struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(Spacing.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: .rect(cornerRadius: Spacing.corner))
            .overlay(RoundedRectangle(cornerRadius: Spacing.corner).strokeBorder(.separator.opacity(0.6)))
    }
}

/// Risk is always told by icon and words, never by colour alone.
struct RiskBadge: View {
    let risk: RiskLevel
    var body: some View {
        Label(risk.title, systemImage: risk.symbol)
            .font(.callout)
            .foregroundStyle(.primary)
            .labelStyle(TintedIconLabelStyle(tint: risk.tint))
            .help(risk.explanation)
    }
}

private struct TintedIconLabelStyle: LabelStyle {
    let tint: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.foregroundStyle(tint)
            configuration.title
        }
    }
}

extension RiskLevel {
    var title: LocalizedStringKey {
        switch self {
        case .low: "Low risk"
        case .review: "Review"
        case .expert: "Expert"
        case .protected: "Protected"
        }
    }
    var explanation: LocalizedStringKey {
        switch self {
        case .low: "Recreated automatically when needed."
        case .review: "Check that you no longer need it."
        case .expert: "Remove it only if you know what it is for."
        case .protected: "Hydrant never removes this."
        }
    }
    var symbol: String {
        switch self {
        case .low: "checkmark.circle.fill"
        case .review: "eye.circle.fill"
        case .expert: "wrench.adjustable.fill"
        case .protected: "lock.fill"
        }
    }
    var tint: Color {
        switch self {
        case .low: .green
        case .review: .yellow
        case .expert: .orange
        case .protected: .secondary
        }
    }
}

struct ByteText: View {
    let bytes: Int64
    init(_ bytes: Int64) { self.bytes = bytes }
    var body: some View { Text(bytes.sizeText).monospacedDigit() }
}

/// Asks for a scan when a section has nothing to work on.
struct NeedsScanView: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    var body: some View {
        if model.scan.isRunning {
            ScanStatusView().frame(maxWidth: 420)
        } else {
            ContentUnavailableView {
                Label("Nothing analyzed yet", systemImage: symbol)
            } description: {
                Text("The analysis only reads sizes and dates. It changes nothing.")
            } actions: {
                Button("Analyze My Mac") { model.analyze() }.buttonStyle(.borderedProminent).tint(.hydrantRed)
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
                Button("Cancel") { model.cancel() }.keyboardShortcut(.cancelAction)
            }
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .contain)
    }
}

extension Int64 {
    /// Size in the unit chosen in Settings.
    var sizeText: String { formatted(.byteCount(style: UserDefaults.standard.bool(forKey: "binaryUnits") ? .binary : .file)) }
}

/// Shown by sections that are useless without the home folder.
struct NeedsHomeView: View {
    @Environment(AppModel.self) private var model
    let explanation: LocalizedStringKey
    var body: some View {
        ContentUnavailableView {
            Label("Home folder needed", systemImage: "folder.badge.questionmark")
        } description: {
            Text(explanation)
        } actions: {
            Button("Add Folder…") { model.access.requestFolder() }
        }
    }
}

/// A path that gives way in the middle when space is short.
struct PathText: View {
    let path: String
    init(_ path: String) { self.path = path }
    var body: some View {
        Text(path.abbreviatedPath).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(path.abbreviatedPath)
    }
}

extension String {
    /// `~` in place of the home folder.
    var abbreviatedPath: String {
        let home = PathTools.realHome
        if self == home { return "~" }
        return hasPrefix(home + "/") ? "~" + dropFirst(home.count) : self
    }
    /// Looks up a key that only exists at run time.
    var localizedKey: String { Bundle.main.localizedString(forKey: self, value: nil, table: "Rules") }
}

extension SafetyDenial {
    var message: String { "denial.\(rawValue)".localizedKey }
}
