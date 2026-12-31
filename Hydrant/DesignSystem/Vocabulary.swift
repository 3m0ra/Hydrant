import HydrantCore
import SwiftUI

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
        case .low: .hydrantSuccess
        case .review: .hydrantAccent
        case .expert: .hydrantCaution
        case .protected: .hydrantTextTertiary
        }
    }
}

struct ByteText: View {
    let bytes: Int64
    init(_ bytes: Int64) { self.bytes = bytes }
    var body: some View { Text(bytes.sizeText).monospacedDigit() }
}

extension Int64 {
    /// Size in the unit chosen in Settings.
    var sizeText: String { formatted(.byteCount(style: UserDefaults.standard.bool(forKey: "binaryUnits") ? .binary : .file)) }
}

/// A path that gives way in the middle when space is short.
struct PathText: View {
    let path: String
    init(_ path: String) { self.path = path }
    var body: some View {
        Text(path.abbreviatedPath).font(.caption).foregroundStyle(Color.hydrantTextSecondary).lineLimit(1).truncationMode(.middle).help(path.abbreviatedPath)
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

extension ResidueKind {
    var title: LocalizedStringKey {
        switch self {
        case .cache: "Caches"
        case .logs: "Logs"
        case .duplicates: "Duplicate files"
        case .installers: "Installers and downloads"
        case .leftovers: "App leftovers"
        case .developer: "Developer files"
        case .aiModels: "AI Models"
        case .media: "Media caches"
        }
    }

    var symbol: String {
        switch self {
        case .cache: "circle.hexagongrid"
        case .logs: "doc.text"
        case .duplicates: "doc.on.doc"
        case .installers: "shippingbox"
        case .leftovers: "archivebox"
        case .developer: "hammer"
        case .aiModels: "cpu"
        case .media: "photo"
        }
    }

    /// What happens if it goes. No promise the Safety Engine does not make.
    func consequence(needsDecision: Bool) -> LocalizedStringKey {
        switch self {
        case .cache: needsDecision ? "Apps usually create them again. Some keep more here: check before you proceed." : "The app can create these files again."
        case .logs: "Old notes about what apps did. New ones are written when needed."
        case .duplicates: "Identical copies. One of each always stays."
        case .installers: "You may have to download them again."
        case .leftovers: needsDecision ? "Settings and data of apps no longer on this Mac. They come back only from the Trash." : "Temporary files of apps no longer on this Mac."
        case .developer: needsDecision ? "Tools may have to download or build them again." : "Created again at the next build."
        case .aiModels: "You would have to download the models again, if they are still available."
        case .media: "The app that uses them creates them again, which may take time."
        }
    }

    var destination: Destination {
        switch self {
        case .cache, .logs, .installers: .cleanup(.system)
        case .developer: .cleanup(.developer)
        case .aiModels: .cleanup(.ai)
        case .media: .cleanup(.media)
        case .duplicates: .duplicates
        case .leftovers: .leftovers
        }
    }
}

extension WaterClarity {
    var title: LocalizedStringKey {
        switch self {
        case .unknown: "Not assessed yet"
        case .crystalline: "Crystal clear"
        case .good: "Good"
        case .fair: "Can be improved"
        case .cloudy: "Needs cleaning"
        case .heavy: "A lot of residue"
        }
    }
}
