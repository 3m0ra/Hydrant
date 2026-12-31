import SwiftUI

/// The whole area is the container: water below, facts on top, one main button.
struct OverviewContent: View {
    enum Request { case perform(OverviewState.Action), pause, open(ResidueKind), details, showDisk(String) }

    let state: OverviewState
    let send: (Request) -> Void
    @State private var explainsClarity = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let columnWidth: CGFloat = 380

    var body: some View {
        ZStack {
            ZStack {
                Color.hydrantBackground
                WaterlineView(scene: state.scene, clearWidth: Self.columnWidth, open: { send(.open($0.kind)) })
            }
            // The container reaches the top of the window, behind the toolbar.
            .ignoresSafeArea()
            VStack(spacing: 0) {
                Spacer(minLength: Spacing.small)
                Group { if state.hasFolders { facts } else { welcome } }
                    .frame(maxWidth: Self.columnWidth)
                Spacer(minLength: Spacing.small)
                footer
            }
            forecastLabel
        }
        .foregroundStyle(Color.hydrantTextOnWater)
    }

    // MARK: - Centre

    private var welcome: some View {
        VStack(spacing: Spacing.compact) {
            Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 96, height: 96).accessibilityHidden(true)
            Text("Hydrant").font(.hydrantTitle).foregroundStyle(Color.hydrantText)
            Text("Choose the folders to scan. Your files stay on this Mac.")
                .font(.hydrant(14)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 260)
            mainButton.padding(.top, Spacing.small)
        }
        .padding(.horizontal, Spacing.large)
    }

    private var facts: some View {
        VStack(spacing: Spacing.large) {
            VStack(spacing: 2) {
                diskName
                if let disk = state.disk, let level = disk.level {
                    let percentage = WaterLevel.percentage(level)
                    Text(percentage.percentText)
                        .font(.hydrantPercentage).foregroundStyle(Color.hydrantText)
                        .contentTransition(.numericText(value: Double(percentage)))
                        .animation(reduceMotion ? nil : Motion.figure, value: percentage)
                    Text("Used Space").font(.hydrant(14, .medium))
                    Text("\(disk.used.sizeText) used of \(disk.total.sizeText)").monospacedDigit().padding(.top, Spacing.small)
                    Text("\(disk.available.sizeText) available").monospacedDigit()
                } else {
                    Text("Capacity not available").font(.hydrantTitle).foregroundStyle(Color.hydrantText)
                    Text("macOS does not report the size of this disk.")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(summary)
            VStack(spacing: Spacing.compact) {
                result
                buttons
            }
        }
        .font(.hydrant(13))
        .multilineTextAlignment(.center)
        .padding(.horizontal, Spacing.medium)
    }

    @ViewBuilder private var diskName: some View {
        let name = state.disk.map { Text($0.name) } ?? Text("Disk")
        if state.disks.count > 1 {
            Menu {
                ForEach(state.disks) { disk in Button(disk.name) { send(.showDisk(disk.id)) } }
            } label: { name }
                .menuStyle(.borderlessButton).fixedSize().font(.hydrant(15, .medium))
                .help("Choose which disk to show")
        } else {
            name.font(.hydrant(15, .medium))
        }
    }

    @ViewBuilder private var result: some View {
        switch state.work {
        case .measuring(let items):
            working("Scan in progress") {
                ProgressView().progressViewStyle(.linear)
                Text("\(items) items examined").monospacedDigit()
            }
        case .examining(let done, let total):
            working("Scan in progress") {
                ProgressView(value: Double(done), total: Double(max(1, total)))
                Text("Looking for items you can remove")
            }
        case .cleaning:
            working("Moving items to the Trash") { ProgressView().progressViewStyle(.linear) }
        case .none:
            if state.hasScanned { found } else {
                Text(state.wasInterrupted ? "The scan was stopped. Nothing was changed." : "The scan only reads sizes and dates. It changes nothing.")
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func working(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.hydrant(15, .semibold)).foregroundStyle(Color.hydrantText)
            content()
        }
        .frame(width: 260)
        .tint(Color.hydrantText)
    }

    private var found: some View {
        VStack(spacing: 2) {
            if state.residue.recognizedBytes > 0 {
                ByteText(state.residue.recognizedBytes).font(.hydrantFigure).foregroundStyle(Color.hydrantText)
                Text("potentially reclaimable")
            } else if state.residue.scannedBytes > 0 {
                Text("No residue recognized in the scanned folders").font(.hydrant(15, .semibold)).foregroundStyle(Color.hydrantText)
            } else {
                Text("No scanned folder is on this disk").font(.hydrant(15, .semibold)).foregroundStyle(Color.hydrantText)
            }
            if state.residue.undecidedBytes > 0 {
                Text("\(state.residue.undecidedBytes.sizeText) more to evaluate").monospacedDigit().padding(.top, 2)
            }
            if state.selectedBytes > 0 { Text("Selected: \(state.selectedBytes.sizeText)").fontWeight(.medium).monospacedDigit().padding(.top, 2) }
            if state.wasInterrupted { Text("The last scan was stopped. These are the earlier results.") }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var buttons: some View {
        VStack(spacing: 6) {
            mainButton
            if state.work.isScanning {
                Button(state.isPaused ? "Resume" : "Pause") { send(.pause) }.buttonStyle(.hydrantOnWater)
            } else if state.action == .review {
                Button("Scan Again") { send(.perform(.scanAgain)) }.buttonStyle(.hydrantOnWater).disabled(state.isBusy)
            }
        }
    }

    @ViewBuilder private var mainButton: some View {
        switch state.action {
        case .chooseFolders: button("Choose Folders", .chooseFolders)
        case .scan: button("Scan", .scan).disabled(state.isBusy)
        case .stop: button("Stop Scan", .stop).keyboardShortcut(.cancelAction)
        case .review: button("Review Results", .review)
        case .scanAgain: button("Scan Again", .scanAgain).disabled(state.isBusy)
        case .none: EmptyView()
        }
    }

    private func button(_ title: LocalizedStringKey, _ action: OverviewState.Action) -> some View {
        Button(title) { send(.perform(action)) }.buttonStyle(.hydrantPrimaryLarge)
    }

    // MARK: - Bottom line

    private var footer: some View {
        HStack(alignment: .center, spacing: Spacing.medium) {
            if state.hasFolders { clarity } else { Label("No network, no account, no tracking", systemImage: "lock") }
            Spacer(minLength: Spacing.small)
            if let date = state.lastScan {
                Text("Last scan: \(date.formatted(.relative(presentation: .named)))").lineLimit(1).layoutPriority(-1)
                Spacer(minLength: Spacing.small)
            }
            if state.hasFolders {
                Button { send(.details) } label: { scope }.buttonStyle(.hydrantOnWater).help("Details and folder access")
            } else if let disk = state.disk, let level = disk.level {
                Text("\(disk.name) · \(WaterLevel.percentage(level).percentText) used").monospacedDigit().lineLimit(1)
            }
        }
        .font(.hydrant(12))
        .padding(.horizontal, Spacing.large)
        .frame(height: 52)
    }

    @ViewBuilder private var scope: some View {
        if state.missingFolders > 0 {
            Label("\(state.missingFolders) folders not available", systemImage: "exclamationmark.triangle")
        } else {
            Label("\(state.folderCount) folders", systemImage: "folder")
        }
    }

    private var clarity: some View {
        let clarity = state.residue.clarity
        return HStack(spacing: Spacing.small) {
            if clarity == .unknown {
                Text(state.hasScanned ? "Clarity not assessed on this disk" : "Scan the folders to assess the clarity.").lineLimit(2)
            } else {
                Text("Clarity").fontWeight(.semibold)
                ClarityScale(clarity: clarity)
                Text(clarity.title)
            }
            Button("How clarity is calculated", systemImage: "info.circle") { explainsClarity.toggle() }
                .labelStyle(.iconOnly).buttonStyle(.plain).help("How clarity is calculated")
                .popover(isPresented: $explainsClarity, arrowEdge: .top) { ClarityExplanation(state: state) }
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Forecast

    /// The dashed line is always named, so that nobody takes it for the present.
    @ViewBuilder private var forecastLabel: some View {
        if let forecast = state.visibleForecast {
            GeometryReader { proxy in
                let label = WaterlineView.forecastLabel(at: forecast, in: proxy.size)
                Text("Estimated level after emptying the Trash")
                    .font(.hydrant(11, .medium)).foregroundStyle(Color.hydrantText)
                    .multilineTextAlignment(.leading)
                    .frame(width: label.width, height: label.height, alignment: .topLeading)
                    .position(x: label.midX, y: label.midY)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    /// One sentence with everything the water shows.
    private var summary: Text {
        guard let disk = state.disk, let level = disk.level else { return Text("Capacity not available") }
        let base = Text("\(disk.name). \(WaterLevel.percentage(level).percentText) used. \(disk.available.sizeText) available.")
        guard state.hasScanned, state.residue.scannedBytes > 0 else { return base }
        return Text("\(base) \(Text("\(state.residue.recognizedBytes.sizeText) potentially reclaimable in the scanned folders."))")
    }
}

/// Five steps, so the state can be read without telling colours apart.
struct ClarityScale: View {
    let clarity: WaterClarity
    var body: some View {
        HStack(spacing: 2) {
            ForEach(1..<6) { step in
                Image(systemName: step <= 6 - clarity.rawValue ? "drop.fill" : "drop").font(.hydrant(10))
            }
        }
        .accessibilityHidden(true)
    }
}

struct ClarityExplanation: View {
    let state: OverviewState
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.compact) {
            Text("Clarity of the scanned folders").font(.headline)
            Text("It compares what Hydrant recognizes as removable with everything it scanned: low risk items and the extra copies of identical files.")
            if let share = state.residue.share {
                Text("\(state.residue.recognizedBytes.sizeText) of \(state.residue.scannedBytes.sizeText): \(share.formatted(.percent.precision(.fractionLength(0...1))))")
                    .font(.body.weight(.medium)).monospacedDigit()
            }
            Text("Items that need your judgement, large files, protected files and AI models never affect it.")
            Text("It says nothing about the health, safety or speed of your Mac.").foregroundStyle(Color.hydrantTextSecondary)
            Text("Crystal clear below 1%, good below 3%, can be improved below 7%, needs cleaning below 15%.")
                .font(.caption).foregroundStyle(Color.hydrantTextSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Spacing.medium)
        .frame(width: 320)
    }
}
