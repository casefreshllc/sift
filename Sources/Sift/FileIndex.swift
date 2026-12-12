import Foundation
import CoreServices

/// One indexed file. `key` is the lowercased name as UTF-8 bytes, so searching is a raw byte scan.
struct FileEntry {
    let name: String
    let key: [UInt8]
    let path: String
    let folder: String      // parent folder, relative to the chosen root
    let ext: String
    let size: Int64
    let modified: Date
}

@MainActor
final class FileIndex: ObservableObject {
    // Saved settings — only changed by setFolder / setExtensions.
    @Published private(set) var folderPath: String
    @Published private(set) var extensions: [String]
    @Published private(set) var filterEnabled: Bool

    /// The types actually used for scanning: none (= all files) when the checkbox is off.
    var activeExtensions: [String] { filterEnabled ? extensions : [] }

    @Published private(set) var all: [FileEntry] = []
    @Published private(set) var results: [FileEntry] = []
    @Published private(set) var isScanning = false
    /// Goes up by one each time a fresh list of files is in place (after a scan).
    @Published private(set) var listVersion = 0
    @Published var query = "" { didSet { applyFilter() } }

    private var lastQuery = ""
    private var scanGeneration = 0
    private var watcher: FolderWatcher?

    private static let folderKey = "folderPath"
    private static let extensionsKey = "extensions"
    private static let filterEnabledKey = "filterEnabled"

    init() {
        let d = UserDefaults.standard
        folderPath = d.string(forKey: Self.folderKey) ?? ""
        extensions = d.stringArray(forKey: Self.extensionsKey) ?? []
        filterEnabled = d.bool(forKey: Self.filterEnabledKey)
        if !folderPath.isEmpty {
            startWatching()
            rescan()
        }
    }

    var extensionsText: String { extensions.joined(separator: ", ") }

    func setFolder(_ path: String) {
        folderPath = path
        UserDefaults.standard.set(path, forKey: Self.folderKey)
        startWatching()
        rescan()
    }

    func setFilterEnabled(_ on: Bool) {
        guard on != filterEnabled else { return }
        filterEnabled = on
        UserDefaults.standard.set(on, forKey: Self.filterEnabledKey)
        rescan()
    }

    /// Returns true when the types changed and the list is being rebuilt.
    @discardableResult
    func setExtensions(_ text: String) -> Bool {
        let parsed = text
            .split(whereSeparator: { $0 == "," || $0 == " " || $0 == ";" })
            .map { $0.lowercased()
                .replacingOccurrences(of: "*", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }
            .filter { !$0.isEmpty }
        var seen = Set<String>()
        let unique = parsed.filter { seen.insert($0).inserted }
        guard unique != extensions else { return false }  // e.g. just typed a comma or space: nothing to rescan
        extensions = unique
        UserDefaults.standard.set(extensions, forKey: Self.extensionsKey)
        rescan()
        return true
    }

    // MARK: Scanning

    func rescan() {
        scanGeneration += 1   // also cancels any scan still running
        let gen = scanGeneration
        // No folder yet, or "Only these file types" is checked with no types typed: show nothing.
        if folderPath.isEmpty || (filterEnabled && extensions.isEmpty) {
            all = []
            isScanning = false
            listVersion += 1
            applyFilter(fromScratch: true)
            return
        }
        let root = folderPath
        let exts = Set(activeExtensions)
        isScanning = true
        Task.detached(priority: .userInitiated) {
            let entries = FolderScanner.scan(root: root, extensions: exts)
            await self.finishScan(entries, generation: gen)
        }
    }

    private func finishScan(_ entries: [FileEntry], generation: Int) {
        guard generation == scanGeneration else { return }  // a newer scan superseded this one
        all = entries
        isScanning = false
        listVersion += 1
        applyFilter(fromScratch: true)
    }

    private func startWatching() {
        watcher = nil
        guard !folderPath.isEmpty else { return }
        watcher = FolderWatcher(path: folderPath) { [weak self] in
            Task { @MainActor in self?.rescan() }
        }
    }

    // MARK: Searching

    /// Space-separated terms, all must appear in the file name (case-insensitive), like Everything.
    /// When the new query just extends the old one, only the current results are re-filtered.
    private func applyFilter(fromScratch: Bool = false) {
        let q = query.precomposedStringWithCanonicalMapping.lowercased()
        let terms = q.split(separator: " ").map { Array($0.utf8) }
        if terms.isEmpty {
            results = all
        } else {
            let base = (!fromScratch && !lastQuery.isEmpty && q.hasPrefix(lastQuery)) ? results : all
            results = base.filter { e in terms.allSatisfy { Self.contains(e.key, $0) } }
        }
        lastQuery = q
    }

    nonisolated static func contains(_ hay: [UInt8], _ needle: [UInt8]) -> Bool {
        if needle.isEmpty { return true }
        if needle.count > hay.count { return false }
        return hay.withUnsafeBytes { h in
            needle.withUnsafeBytes { n in
                memmem(h.baseAddress, h.count, n.baseAddress, n.count) != nil
            }
        }
    }
}

enum FolderScanner {
    static func scan(root: String, extensions: Set<String>) -> [FileEntry] {
        let rootURL = URL(fileURLWithPath: root, isDirectory: true)
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        guard let en = FileManager.default.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }

        let keySet = Set(keys)
        var rootPrefix = rootURL.path
        if !rootPrefix.hasSuffix("/") { rootPrefix += "/" }

        var out: [FileEntry] = []
        for case let url as URL in en {
            let ext = url.pathExtension.lowercased()
            if !extensions.isEmpty && !extensions.contains(ext) { continue }
            guard let v = try? url.resourceValues(forKeys: keySet), v.isRegularFile == true else { continue }

            let name = url.lastPathComponent
            let parent = url.deletingLastPathComponent().path
            var folder: String
            if (parent + "/").hasPrefix(rootPrefix) {
                folder = String((parent + "/").dropFirst(rootPrefix.count))
                if folder.hasSuffix("/") { folder.removeLast() }
            } else {
                folder = parent
            }
            out.append(FileEntry(
                name: name,
                key: Array(name.precomposedStringWithCanonicalMapping.lowercased().utf8),
                path: url.path,
                folder: folder,
                ext: ext,
                size: Int64(v.fileSize ?? 0),
                modified: v.contentModificationDate ?? .distantPast
            ))
        }
        out.sort { $0.key.lexicographicallyPrecedes($1.key) }
        return out
    }
}

/// Watches the folder tree with FSEvents and calls back (coalesced, ~1s) when anything changes.
final class FolderWatcher {
    private var stream: FSEventStreamRef?
    private let onChange: () -> Void

    init?(path: String, onChange: @escaping () -> Void) {
        self.onChange = onChange
        var ctx = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<FolderWatcher>.fromOpaque(info).takeUnretainedValue().onChange()
        }
        guard let s = FSEventStreamCreate(
            kCFAllocatorDefault, callback, &ctx,
            [path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            1.0,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)
        ) else { return nil }
        stream = s
        FSEventStreamSetDispatchQueue(s, DispatchQueue.main)
        FSEventStreamStart(s)
    }

    deinit {
        if let s = stream {
            FSEventStreamStop(s)
            FSEventStreamInvalidate(s)
            FSEventStreamRelease(s)
        }
    }
}
