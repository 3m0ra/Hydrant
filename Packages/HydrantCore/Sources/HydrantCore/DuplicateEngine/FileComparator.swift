import CryptoKit
import Darwin
import Foundation

/// Streams file contents in fixed-size chunks; a whole file is never held in memory.
enum FileComparator {
    static let chunkSize = 1 << 20

    private static func withFile<T>(_ path: String, _ body: (Int32) throws -> T) throws -> T {
        let descriptor = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard descriptor >= 0 else { throw POSIXFailure(errno) }
        defer { close(descriptor) }
        // Large scans should not push everything else out of the system file cache.
        _ = fcntl(descriptor, F_NOCACHE, 1)
        return try body(descriptor)
    }

    private static func fill(_ buffer: UnsafeMutableRawBufferPointer, from descriptor: Int32) throws -> Int {
        var total = 0
        while total < buffer.count {
            let count = read(descriptor, buffer.baseAddress! + total, buffer.count - total)
            if count < 0 {
                if errno == EINTR { continue }
                throw POSIXFailure(errno)
            }
            if count == 0 { break }
            total += count
        }
        return total
    }

    static func areIdentical(_ a: String, _ b: String, control: ScanControl) throws -> Bool {
        try withFile(a) { first in
            try withFile(b) { second in
                let left = UnsafeMutableRawBufferPointer.allocate(byteCount: chunkSize, alignment: 16)
                let right = UnsafeMutableRawBufferPointer.allocate(byteCount: chunkSize, alignment: 16)
                defer { left.deallocate(); right.deallocate() }
                while true {
                    try control.checkpoint()
                    let leftCount = try fill(left, from: first)
                    let rightCount = try fill(right, from: second)
                    guard leftCount == rightCount else { return false }
                    if leftCount == 0 { return true }
                    guard memcmp(left.baseAddress!, right.baseAddress!, leftCount) == 0 else { return false }
                }
            }
        }
    }

    /// SHA-256 of the whole file, or of its first and last `edge` bytes.
    static func digest(_ path: String, edge: Int? = nil, control: ScanControl, onRead: (Int) -> Void = { _ in }) throws -> SHA256.Digest {
        try withFile(path) { descriptor in
            var hasher = SHA256()
            let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: edge ?? chunkSize, alignment: 16)
            defer { buffer.deallocate() }
            if let edge {
                hasher.update(bufferPointer: UnsafeRawBufferPointer(rebasing: buffer[..<(try fill(buffer, from: descriptor))]))
                if lseek(descriptor, -off_t(edge), SEEK_END) >= 0 {
                    hasher.update(bufferPointer: UnsafeRawBufferPointer(rebasing: buffer[..<(try fill(buffer, from: descriptor))]))
                }
                return hasher.finalize()
            }
            while true {
                try control.checkpoint()
                let count = try fill(buffer, from: descriptor)
                if count == 0 { return hasher.finalize() }
                hasher.update(bufferPointer: UnsafeRawBufferPointer(rebasing: buffer[..<count]))
                onRead(count)
            }
        }
    }
}

/// Identifies APFS clones, which already share their blocks on disk.
enum CloneInspector {
    static func cloneID(of path: String) -> UInt64? {
        var request = attrlist()
        request.bitmapcount = UInt16(ATTR_BIT_MAP_COUNT)
        request.forkattr = attrgroup_t(ATTR_CMNEXT_CLONEID)
        // Reply layout: 4-byte length followed by an 8-byte clone id, packed.
        var reply = [UInt8](repeating: 0, count: 12)
        let options = UInt32(FSOPT_NOFOLLOW) | UInt32(FSOPT_ATTR_CMN_EXTENDED)
        guard getattrlist(path, &request, &reply, reply.count, options) == 0 else { return nil }
        let id = reply.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt64.self) }
        return id == 0 ? nil : id
    }
}
