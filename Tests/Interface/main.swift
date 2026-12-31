import Foundation
@testable import HydrantCore

// Checks what the water says, without drawing it: no window, no files of the user.
// Compiled together with the app sources by scripts/test-interface.sh.
nonisolated(unsafe) var failures = 0
nonisolated(unsafe) var checks = 0
func check(_ condition: Bool, _ what: String, line: Int = #line) {
    checks += 1
    if !condition { failures += 1; print("✘ line \(line): \(what)") }
}
func near(_ a: Double?, _ b: Double, _ tolerance: Double = 1e-9) -> Bool { a.map { abs($0 - b) <= tolerance } ?? false }

let MB: Int64 = 1_000_000
func snapshot(_ bytes: Int64, directory: Bool = false) -> FileSnapshot {
    var raw = stat()
    raw.st_mode = (directory ? S_IFDIR : S_IFREG) | 0o644
    raw.st_size = off_t(bytes)
    raw.st_blocks = blkcnt_t(bytes / 512)
    return FileSnapshot(raw)
}
func finding(_ path: String, _ bytes: Int64, rule: String = "firefoxCache", section: CleanupSection = .system,
             risk: RiskLevel = .low, analysisOnly: Bool = false) -> Finding {
    Finding(id: path, ruleID: rule, section: section, path: path, snapshot: snapshot(bytes, directory: true), logicalBytes: bytes,
            allocatedBytes: bytes, risk: risk, ownerBundleID: nil, analysisOnly: analysisOnly)
}
func copies(_ paths: [String], _ bytes: Int64, clones: [UInt64?]? = nil) -> DuplicateGroup {
    DuplicateGroup(files: paths.enumerated().map { DuplicateFile(path: $1, snapshot: snapshot(bytes), cloneID: clones?[$0]) })
}
let block: Int64 = 512 * 2_000

// MARK: Level
check(near(WaterLevel.fraction(used: 25, total: 100), 0.25), "a quarter used is a quarter of the height")
check(WaterLevel.fraction(used: 10, total: 0) == nil, "unknown capacity has no level")
check(WaterLevel.fraction(used: 10, total: -5) == nil, "a negative capacity has no level")
check(near(WaterLevel.fraction(used: 150, total: 100), 1) && near(WaterLevel.fraction(used: -3, total: 100), 0), "the level stays between 0 and 1")
check([0, 0.001, 0.5, 0.994, 0.999, 1].map(WaterLevel.percentage) == [0, 1, 50, 99, 99, 100], "full and empty are said only when true")
check(near(WaterLevel.forecast(used: 80, total: 100, freeing: 30), 0.5), "forecast")
check(WaterLevel.forecast(used: 80, total: 100, freeing: 0) == nil, "nothing selected, no forecast")
check(WaterLevel.forecast(used: 80, total: 100, freeing: 90) == nil, "no forecast below zero")
check(WaterLevel.forecast(used: 80, total: 0, freeing: 10) == nil, "no forecast without a capacity")

// MARK: Clarity
func clarity(_ share: Double) -> WaterClarity { WaterClarity(reclaimable: Int64(share * 1_000_000), scanned: 1_000_000) }
check(clarity(0) == .crystalline && clarity(0.0099) == .crystalline, "below 1%")
check(clarity(0.01) == .good && clarity(0.0299) == .good, "from 1% to 3%")
check(clarity(0.03) == .fair && clarity(0.0699) == .fair, "from 3% to 7%")
check(clarity(0.07) == .cloudy && clarity(0.1499) == .cloudy, "from 7% to 15%")
check(clarity(0.15) == .heavy && clarity(5) == .heavy, "from 15%")
check(WaterClarity(reclaimable: 0, scanned: 0) == .unknown && WaterClarity(reclaimable: 9, scanned: 0) == .unknown, "no scan, no judgement")
check(WaterClarity(reclaimable: -4, scanned: 100) == .crystalline, "negative sizes count as nothing")
for state in WaterClarity.allCases {
    check([-1, 0, 0.02, 0.5, 9].allSatisfy { (0...1).contains(state.progress(of: $0)) }, "progress stays between 0 and 1")
}

// MARK: Residue
let base = [finding("/h/Library/Caches/a", 10 * MB)]
check(ResidueSummary(findings: base, scannedBytes: 1_000 * MB).recognizedBytes == 10 * MB, "low risk counts")
let undecided = ResidueSummary(findings: [
    finding("/h/Downloads/a.dmg", 400 * MB, rule: "installers", risk: .review), finding("/h/models/m", 300 * MB, rule: "huggingface", section: .ai, risk: .expert),
], scannedBytes: 1_000 * MB)
check(undecided.recognizedBytes == 0 && undecided.undecidedBytes == 700 * MB && undecided.clarity == .crystalline, "what needs a decision never clouds the water")
let shown = ResidueSummary(findings: [
    finding("/h/.Trash", 500 * MB, rule: "trash", risk: .review, analysisOnly: true), finding("/h/Pictures/P.photoslibrary", 500 * MB, rule: "photosLibrary", section: .media, risk: .protected, analysisOnly: true),
], scannedBytes: 1_000 * MB)
check(shown.groups.isEmpty && shown.clarity == .crystalline, "protected and informative items are not residue")
check(ResidueSummary(findings: base, scannedBytes: 0).clarity == .unknown, "missing scan size leaves the water neutral")

let nested = ResidueSummary(findings: [finding("/h/Library/Caches/a/b", 4 * MB), finding("/h/Library/Caches/a", 10 * MB), finding("/h/Library/Caches/ab", 1 * MB)], scannedBytes: 1_000 * MB)
check(nested.recognizedBytes == 11 * MB && nested.groups.first?.count == 2, "a folder and its contents count once, a similar name does not")
let same = ResidueSummary(findings: [finding("/h/x", 10 * MB), finding("/H/X", 10 * MB, risk: .review)], scannedBytes: 1_000 * MB)
check(same.recognizedBytes == 0 && same.undecidedBytes == 10 * MB, "the same item twice counts once, with the more cautious label")
let orphan = CleanupItem(path: "/h/Library/Caches/a", snapshot: snapshot(10 * MB), estimatedBytes: 10 * MB, risk: .low, reason: "", consequence: "")
let leftover = Leftover(bundleID: "com.gone.app", items: [AppDataItem(path: orphan.path, link: .exclusive(.cache), snapshot: orphan.snapshot, bytes: 10 * MB, cleanupItem: orphan, denial: nil)])
check(ResidueSummary(findings: base, leftovers: [leftover], scannedBytes: 1_000 * MB).recognizedBytes == 10 * MB, "a cache that is also a leftover counts once")

func duplicated(_ groups: [DuplicateGroup], _ findings: [Finding] = []) -> ResidueSummary { ResidueSummary(findings: findings, duplicates: groups, scannedBytes: 1_000 * MB) }
check(duplicated([copies(["/h/1", "/h/2", "/h/3"], block)]).recognizedBytes == 2 * block, "one copy always stays")
check(duplicated([copies(["/h/1", "/h/2"], block, clones: [7, 7])]).recognizedBytes == 0, "clones take up space once")
check(duplicated([copies(["/h/Library/Caches/a/1", "/h/2"], block)], base).recognizedBytes == 10 * MB, "a copy inside counted residue is not counted again")
check(duplicated([copies(["/h/Library/Caches/a/1", "/h/2", "/h/3"], block)], base).recognizedBytes == 10 * MB + block, "the copies outside still count")

let disks = ResidueSummary.byContainer(findings: [finding("/h/a", 200 * MB), finding("/Volumes/E/b", 5 * MB)], leftovers: [], duplicates: [],
                                       roots: [ScannedRoot(path: "/h", container: "one", bytes: 1_000 * MB), ScannedRoot(path: "/Volumes/E", container: "two", bytes: 1_000 * MB)])
check(disks["one"]?.clarity == .heavy && disks["two"]?.clarity == .crystalline, "each disk has its own clarity")

// MARK: Waves
for wave in [WaterWave.back, .middle, .front, .deep] {
    for (width, time) in [(320.0, 0.0), (864, 3.7), (2_560, 900)] {
        let offsets = wave.offsets(width: width, time: time, amplitude: wave.amplitude)
        check(abs(offsets.reduce(0, +) / Double(offsets.count)) < 1e-6, "the average height is the level")
        check(offsets.allSatisfy { abs($0) <= wave.amplitude * 2 }, "waves stay small")
        check(offsets == wave.offsets(width: width, time: time, amplitude: wave.amplitude), "same moment, same shape")
    }
}
for surface in [0.0, 1, 7, 360, 713, 720] {
    let amplitude = WaterWave.damped(12, surface: surface, height: 720)
    let offsets = WaterWave.back.offsets(width: 900, time: 5, amplitude: amplitude)
    check(offsets.allSatisfy { surface + $0 >= -1e-9 && surface + $0 <= 720 + 1e-9 }, "nothing spills at \(surface)")
}
check(WaterWave.damped(12, surface: 0, height: 720) == 0, "a full container is still")

// MARK: Objects
let area = CGSize(width: 864, height: 720)
func pile(_ share: Double) -> ResidueSummary {
    let total = share * 100_000
    return ResidueSummary(groups: [(ResidueKind.developer, 0.5), (.cache, 0.3), (.duplicates, 0.2)].map {
        ResidueGroup(id: .init(kind: $0.0, needsDecision: false), bytes: Int64(total * $0.1) * MB, count: 10)
    } + [ResidueGroup(id: .init(kind: .aiModels, needsDecision: true), bytes: 900 * MB, count: 1)], scannedBytes: 100_000 * MB)
}
for share in [0, 0.005, 0.02, 0.05, 0.1, 0.2, 0.9] {
    let summary = pile(share)
    for size in [CGSize(width: 500, height: 500), area, CGSize(width: 2_300, height: 1_400)] {
        let objects = FloatingLayout.objects(for: summary, area: size)
        check(objects.count <= summary.clarity.objectRange.upperBound, "no more objects than the state allows at \(share)")
        check(Set(objects.map(\.id)).count == objects.count, "every object is itself")
        check(objects == FloatingLayout.objects(for: summary, area: size), "nothing is random")
        for level in [0.01, 0.1, 0.5, 0.99, 1] {
            let surface = size.height * (1 - level)
            for (object, point) in FloatingLayout.placed(objects, in: WaterZone(size: size, clearWidth: 380), surface: surface) {
                check(abs(point.x - size.width / 2) >= 190, "no object over the text")
                check(point.x >= 0 && point.x <= size.width && point.y <= size.height - 64, "no object over the bottom line")
                check(object.floats || point.y > surface, "sunken objects are under water")
            }
        }
    }
}
check(FloatingLayout.objects(for: ResidueSummary(), area: area).isEmpty, "no scan, no objects")
check(FloatingLayout.objects(for: pile(0.2), area: area).count >= 15, "a lot of residue is visible")
let before = FloatingLayout.objects(for: pile(0.2), area: area), after = FloatingLayout.objects(for: pile(0.05), area: area)
check(after.allSatisfy { object in before.first { $0.id == object.id }.map { $0.across == object.across && $0.down == object.down } ?? true }, "objects keep their place when others go")

var labelled = WaterZone(size: area, clearWidth: 380)
labelled.label = CGRect(x: 24, y: 260, width: 136, height: 44)
check(FloatingLayout.placed(before, in: labelled, surface: 220).allSatisfy { !labelled.label!.contains($0.point) }, "no object over the name of the forecast")

// MARK: Contrast
for dark in [false, true] {
    let main = Palette.text.value(dark: dark), quiet = Palette.textOnWater.value(dark: dark)
    for state in WaterClarity.allCases {
        for tone in WaterTones.of(state, dark: dark).all + [Palette.background.value(dark: dark)] {
            check(main.contrast(with: tone) >= 4.5, "text on \(state), dark \(dark): \(main.contrast(with: tone))")
            check(quiet.contrast(with: tone) >= 4.5, "quiet text on \(state), dark \(dark): \(quiet.contrast(with: tone))")
        }
    }
    for (name, text, backs) in [("text", Palette.text, [Palette.background, Palette.sidebar, Palette.surface, Palette.selection, Palette.mapFolder, Palette.mapFile]),
                                ("secondary", Palette.textSecondary, [Palette.background, Palette.backgroundAlternate, Palette.surface, Palette.selection]),
                                ("tertiary", Palette.textTertiary, [Palette.background, Palette.surface]),
                                ("on water", Palette.textOnWater, [Palette.mapFolder, Palette.mapFile]),
                                ("on accent", Palette.onAccent, [Palette.accent, Palette.accentHover, Palette.accentPressed]),
                                ("on selection", Palette.onSelection, [Palette.selection]),
                                ("accent", Palette.accent, [Palette.background, Palette.surface]),
                                ("success", Palette.success, [Palette.background, Palette.surface]),
                                ("caution", Palette.caution, [Palette.background, Palette.surface]),
                                ("failure", Palette.failure, [Palette.background, Palette.surface])] {
        for back in backs {
            let ratio = text.value(dark: dark).contrast(with: back.value(dark: dark))
            check(ratio >= 4.5, "\(name), dark \(dark): \(ratio)")
        }
    }
}
check(near(RGB(0xFFFFFF).contrast(with: RGB(0x000000)), 21, 0.001), "contrast formula")

// MARK: What the screen says
var state = OverviewState()
check(state.action == .chooseFolders && state.scene.level == nil, "first launch asks for folders and invents nothing")
state.hasFolders = true
check(state.action == .scan && state.residue.clarity == .unknown, "with folders, the scan comes next")
state.work = .measuring(items: 3)
check(state.action == .stop && state.scene.activity == .scanning, "a scan can be stopped")
state.work = .cleaning
check(state.action == .none && state.scene.activity == .cleaning, "no main button while files move")
state.work = .none
state.lastScan = Date()
check(state.action == .scanAgain, "nothing found, nothing to review")
state.residue = pile(0.1)
check(state.action == .review, "results are there to be reviewed")
state.disk = .init(id: "/", name: "Disk", total: 1_000, available: 300)
state.forecast = 0.699
check(state.scene.forecast == nil, "a forecast that cannot be seen is not drawn")
state.forecast = 0.6
check(state.scene.forecast == 0.6 && near(state.scene.level, 0.7), "a forecast never changes the real level")
let clean = state.scene.level
state.residue = pile(0.9)
check(state.scene.level == clean, "residue never changes the level")

print(failures == 0 ? "✔ Interface checks passed: \(checks)" : "✘ \(failures) of \(checks) interface checks failed")
exit(failures == 0 ? 0 : 1)
