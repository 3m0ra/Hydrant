import Darwin
import Foundation
import HydrantCore

// Measures the scanner on synthetic files only. Usage: hydrant-bench <file count>
let count = CommandLine.arguments.dropFirst().first.flatMap { Int($0) } ?? 10_000
let root = URL.temporaryDirectory.appending(path: "hydrant-bench-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: root) } // hydrant:own-file

let perFolder = 100
for folder in 0..<((count + perFolder - 1) / perFolder) {
    let directory = root.path + "/g\(folder / 100)/d\(folder)"
    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
    for file in 0..<min(perFolder, count - folder * perFolder) {
        let descriptor = open(directory + "/item-\(file).dat", O_CREAT | O_WRONLY, 0o600)
        guard descriptor >= 0 else { fatalError("cannot create fixtures: \(errno)") }
        close(descriptor)
    }
}

func usage() -> (cpu: Double, peakMB: Double) {
    var u = rusage()
    getrusage(RUSAGE_SELF, &u)
    let cpu = Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
    return (cpu, Double(u.ru_maxrss) / 1_048_576)
}

let before = usage()
let tree = try await TreeScanner.scan(root: root.path, options: ScanOptions(gentle: false))
let after = usage()

let control = ScanControl()
let scan = Task { try await TreeScanner.scan(root: root.path, options: ScanOptions(gentle: false), control: control) }
try await Task.sleep(for: .milliseconds(5))
let cancelStart = ContinuousClock.now
control.cancel()
_ = await scan.result
let cancelTime = ContinuousClock.now - cancelStart

print("files=\(tree.summary.files) folders=\(tree.summary.directories)",
      String(format: "seconds=%.3f cpu=%.3f peakMB=%.1f (before scan %.1f)",
             tree.summary.duration, after.cpu - before.cpu, after.peakMB, before.peakMB),
      "cancel=\(cancelTime)")
