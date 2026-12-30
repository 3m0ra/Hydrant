import Observation
import SwiftUI

enum Theme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
    var title: LocalizedStringKey {
        switch self {
        case .system: "Same as system"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

/// Preferences, stored only in the app's own local defaults.
@MainActor @Observable
final class AppSettings {
    private enum Key {
        static let theme = "theme", privateMode = "privateMode", largeFile = "largeFileMB"
        static let duplicate = "minimumDuplicateMB", excluded = "excludedPaths", days = "historyDays"
        static let binary = "binaryUnits", gentle = "alwaysGentle", apps = "excludedApps"
        static let menuBar = "showMenuBar", lowSpace = "warnLowSpace", lowSpaceGB = "lowSpaceGB"
        static let all = [theme, privateMode, largeFile, duplicate, excluded, days, binary, gentle, apps, menuBar, lowSpace, lowSpaceGB]
    }
    @ObservationIgnored private let store = UserDefaults.standard

    var theme = Theme.system { didSet { store.set(theme.rawValue, forKey: Key.theme) } }
    var privateMode = false { didSet { store.set(privateMode, forKey: Key.privateMode) } }
    var largeFileMB = 500 { didSet { store.set(largeFileMB, forKey: Key.largeFile) } }
    var minimumDuplicateMB = 1 { didSet { store.set(minimumDuplicateMB, forKey: Key.duplicate) } }
    var excludedPaths: [String] = [] { didSet { store.set(excludedPaths, forKey: Key.excluded) } }
    /// Zero keeps the history until the user clears it.
    var historyDays = 90 { didSet { store.set(historyDays, forKey: Key.days) } }

    var binaryUnits = false { didSet { store.set(binaryUnits, forKey: Key.binary) } }
    /// Slows the analysis down even when the Mac is not in Low Power Mode.
    var alwaysGentle = false { didSet { store.set(alwaysGentle, forKey: Key.gentle) } }
    /// Bundle identifiers of apps whose files are never suggested.
    var excludedApps: [String] = [] { didSet { store.set(excludedApps, forKey: Key.apps) } }
    /// Off unless the user asks: with it, Hydrant stays open after the window closes.
    var showMenuBar = false { didSet { store.set(showMenuBar, forKey: Key.menuBar) } }
    var warnLowSpace = false { didSet { store.set(warnLowSpace, forKey: Key.lowSpace) } }
    var lowSpaceGB = 20 { didSet { store.set(lowSpaceGB, forKey: Key.lowSpaceGB) } }

    static var keepsRunning: Bool { UserDefaults.standard.bool(forKey: Key.menuBar) }

    init() {
        theme = store.string(forKey: Key.theme).flatMap(Theme.init) ?? .system
        privateMode = store.bool(forKey: Key.privateMode)
        largeFileMB = store.object(forKey: Key.largeFile) as? Int ?? 500
        minimumDuplicateMB = store.object(forKey: Key.duplicate) as? Int ?? 1
        excludedPaths = store.stringArray(forKey: Key.excluded) ?? []
        historyDays = store.object(forKey: Key.days) as? Int ?? 90
        binaryUnits = store.bool(forKey: Key.binary)
        alwaysGentle = store.bool(forKey: Key.gentle)
        excludedApps = store.stringArray(forKey: Key.apps) ?? []
        showMenuBar = store.bool(forKey: Key.menuBar)
        warnLowSpace = store.bool(forKey: Key.lowSpace)
        lowSpaceGB = store.object(forKey: Key.lowSpaceGB) as? Int ?? 20
    }

    /// Leaves private mode alone: switching it also affects stored history.
    func reset() {
        let keepPrivate = privateMode
        Key.all.forEach(store.removeObject)
        theme = .system
        largeFileMB = 500
        minimumDuplicateMB = 1
        excludedPaths = []
        historyDays = 90
        binaryUnits = false
        alwaysGentle = false
        excludedApps = []
        showMenuBar = false
        warnLowSpace = false
        lowSpaceGB = 20
        privateMode = keepPrivate
    }
}
