import HydrantCore
import SwiftUI

struct MenuBarLabel: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        Label(model.volume?.available.sizeText ?? "Hydrant", systemImage: "internaldrive")
            .labelStyle(.titleAndIcon)
            .accessibilityLabel(Text("Free space: \(model.volume?.available.sizeText ?? "–")"))
            .task { await model.watchFreeSpace() }
    }
}

struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let volume = model.volume {
            Text("\(volume.available.sizeText) free of \(volume.total.sizeText)")
            Text("\(volume.used.sizeText) used (\(volume.usedFraction.formatted(.percent.precision(.fractionLength(0)))))")
            Divider()
        }
        Button("Analyze My Mac") { open(.overview); model.analyze() }.disabled(model.isBusy)
        Button("Disk Map") { open(.diskMap) }
        Button("Open Hydrant") { open(model.destination ?? .overview) }
        Divider()
        Button("Quit Hydrant") { NSApplication.shared.terminate(nil) }
    }

    private func open(_ destination: Destination) {
        model.destination = destination
        openWindow(id: "main")
        NSApplication.shared.activate()
    }
}
