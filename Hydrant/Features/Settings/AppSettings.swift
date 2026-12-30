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
        static let all = [theme, privateMode, largeFile, duplicate, excluded, days]
    }
    @ObservationIgnored private let store = UserDefaults.standard

    var theme = Theme.system { didSet { store.set(theme.rawValue, forKey: Key.theme) } }
    var privateMode = false { didSet { store.set(privateMode, forKey: Key.privateMode) } }
    var largeFileMB = 500 { didSet { store.set(largeFileMB, forKey: Key.largeFile) } }
    var minimumDuplicateMB = 1 { didSet { store.set(minimumDuplicateMB, forKey: Key.duplicate) } }
    var excludedPaths: [String] = [] { didSet { store.set(excludedPaths, forKey: Key.excluded) } }
    /// Zero keeps the history until the user clears it.
    var historyDays = 90 { didSet { store.set(historyDays, forKey: Key.days) } }

    init() {
        theme = store.string(forKey: Key.theme).flatMap(Theme.init) ?? .system
        privateMode = store.bool(forKey: Key.privateMode)
        largeFileMB = store.object(forKey: Key.largeFile) as? Int ?? 500
        minimumDuplicateMB = store.object(forKey: Key.duplicate) as? Int ?? 1
        excludedPaths = store.stringArray(forKey: Key.excluded) ?? []
        historyDays = store.object(forKey: Key.days) as? Int ?? 90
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
        privateMode = keepPrivate
    }
}
