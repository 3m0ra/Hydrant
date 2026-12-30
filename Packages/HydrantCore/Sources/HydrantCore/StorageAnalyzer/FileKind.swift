import Foundation

public enum FileKind: String, Sendable, CaseIterable, Identifiable {
    case video, audio, image, document, archive, installer, virtualMachine, database, aiModel, project, other
    public var id: String { rawValue }

    private static let table: [String: FileKind] = {
        let groups: [(FileKind, String)] = [
            (.video, "mov mp4 m4v mkv avi webm mts m2ts mxf braw r3d prores wmv flv mpg mpeg"),
            (.audio, "mp3 m4a aac wav aif aiff flac ogg opus caf alac wma"),
            (.image, "jpg jpeg png heic heif tif tiff gif webp raw cr2 cr3 nef arw dng raf orf rw2 psd psb exr svg avif"),
            (.document, "pdf doc docx xls xlsx ppt pptx pages numbers key txt rtf md csv epub odt ods odp"),
            (.archive, "zip rar 7z tar gz tgz bz2 xz zst lz4 br"),
            (.installer, "dmg pkg mpkg iso xip ipsw"),
            (.virtualMachine, "vmdk vdi qcow2 vhd vhdx utm pvm vmwarevm raw-disk"),
            (.database, "sqlite sqlite3 db realm mdb accdb"),
            (.aiModel, "gguf ggml safetensors onnx ckpt pt pth mlmodel mlpackage tflite"),
            (.project, "prproj aep blend logicx band als fcpbundle drp sketch fig indd ai xcodeproj"),
        ]
        var result: [String: FileKind] = [:]
        for (kind, list) in groups {
            for suffix in list.split(separator: " ") { result[String(suffix)] = kind }
        }
        return result
    }()

    public init(name: String) {
        self = Self.table[(name as NSString).pathExtension.lowercased()] ?? .other
    }
}

public enum StorageCategory: String, Sendable, CaseIterable, Identifiable {
    case applications, documents, images, video, audio, caches, backups, development, aiModels, other
    public var id: String { rawValue }

    init(kind: FileKind) {
        switch kind {
        case .video: self = .video
        case .audio: self = .audio
        case .image: self = .images
        case .document: self = .documents
        case .aiModel: self = .aiModels
        default: self = .other
        }
    }

    /// Folders whose whole content belongs to one category, relative to the home folder.
    static let folders: [(String, StorageCategory)] = [
        ("Library/Caches", .caches), ("Library/Logs", .caches), (".cache", .caches), (".npm", .caches),
        ("Library/Application Support/MobileSync", .backups),
        ("Library/Developer", .development), (".cargo", .development), (".rustup", .development),
        (".gradle", .development), (".m2", .development), ("go", .development),
        (".cache/huggingface", .aiModels), (".ollama", .aiModels), (".lmstudio", .aiModels),
        (".cache/lm-studio", .aiModels), ("Applications", .applications),
        ("Pictures/Photos Library.photoslibrary", .images), ("Music/Music", .audio),
    ]
}

public struct LargeFileFilter: Sendable, Equatable {
    public var minimumBytes: Int64
    public var kind: FileKind?
    public var modifiedBefore: Date?
    public init(minimumBytes: Int64, kind: FileKind? = nil, modifiedBefore: Date? = nil) {
        self.minimumBytes = minimumBytes
        self.kind = kind
        self.modifiedBefore = modifiedBefore
    }
}

extension ScanTree {
    /// Allocated bytes per category. An estimate: it relies on location and file extension.
    public func categoryTotals(home: String) -> [StorageCategory: Int64] {
        let folders = Dictionary(uniqueKeysWithValues: StorageCategory.folders.map { (home + "/" + $0.0, $0.1) })
        let lastNames = Set(folders.keys.map { ($0 as NSString).lastPathComponent })
        // Parents always come before their children, so one pass is enough.
        var inherited = [StorageCategory?](repeating: nil, count: nodes.count)
        var totals: [StorageCategory: Int64] = [:]
        for index in nodes.indices {
            let node = nodes[index]
            let above = node.parent >= 0 ? inherited[Int(node.parent)] : nil
            let i = Index(index)
            if node.flags.contains(.directory) {
                var own = above
                let name = name(i)
                if index == 0 {
                    // The scan may start inside one of the known folders.
                    own = rootPath.hasPrefix("/Applications") ? .applications : folders.filter { rootPath == $0.key || rootPath.hasPrefix($0.key + "/") }
                        .max { $0.key.count < $1.key.count }?.value
                } else if lastNames.contains(name), let match = folders[path(i)] {
                    own = match
                } else if own == nil, name == "node_modules" || name == ".build" || name == "DerivedData" {
                    own = .development
                } else if own == nil, name.hasSuffix(".app") {
                    own = .applications
                }
                inherited[index] = own
            } else if node.allocated > 0 {
                totals[above ?? StorageCategory(kind: FileKind(name: name(i))), default: 0] += node.allocated
            }
        }
        return totals
    }

    /// Largest first. `folder` limits the search to what is inside it.
    public func largeFiles(_ filter: LargeFileFilter, in folder: Index = root, limit: Int = 1000) -> [Index] {
        let ignored: Flags = [.directory, .symlink, .insidePackage, .repeatedHardLink]
        var result: [Index] = []
        var inside = [Bool](repeating: folder == Self.root, count: folder == Self.root ? 0 : nodes.count)
        for (index, node) in nodes.enumerated() {
            if !inside.isEmpty {
                inside[index] = index == Int(folder) || (node.parent >= 0 && inside[Int(node.parent)])
                guard inside[index] else { continue }
            }
            guard node.allocated >= filter.minimumBytes, node.flags.isDisjoint(with: ignored) else { continue }
            let i = Index(index)
            if let limit = filter.modifiedBefore, modified(i) >= limit { continue }
            if let kind = filter.kind, FileKind(name: name(i)) != kind { continue }
            result.append(i)
        }
        return Array(result.sorted { allocatedSize($0) > allocatedSize($1) }.prefix(limit))
    }
}
