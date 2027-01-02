import Foundation
import Observation

/// What is on disk for one model, written as `install.json` inside its folder
/// once every file has been verified.
nonisolated struct InstalledModel: Codable, Equatable, Sendable {
    let entryId: String
    let revision: String
    let files: [RemoteFile]
    let totalBytes: Int64
    let installedAt: Date
}

nonisolated enum ModelStoreError: LocalizedError {
    case notEnoughDisk(needed: Int64, free: Int64)
    case sizeMismatch(String)
    case checksumMismatch(String)
    case badWeights
    case notInstalled(String)

    var errorDescription: String? {
        switch self {
        case .notEnoughDisk(let needed, let free):
            let gib = Double(1 << 30)
            return String(format: "Needs %.1f GB free, %.1f GB available.", Double(needed) / gib, Double(free) / gib)
        case .sizeMismatch(let file): return "\(file) arrived with the wrong size."
        case .checksumMismatch(let file): return "\(file) failed its checksum."
        case .badWeights: return "The model's weights do not match what the file says they are, so Lantern will not load it."
        case .notInstalled(let id): return "\(id) is not downloaded."
        }
    }
}

/// Downloads weights after install, keeps them on disk outside of backups, verifies
/// them against the hub's checksums (small settings files by size), and lets a model be removed or swapped.
/// Nothing is bundled in the binary.
@Observable
final class ModelStore {
    enum Status: Equatable {
        case notInstalled
        case fetchingManifest
        case downloading(written: Int64, total: Int64, file: String)
        /// Wi-Fi only is on and the phone is not on Wi-Fi. The download starts by itself when it is.
        case waitingForNetwork(file: String)
        case verifying(file: String)
        case installed(InstalledModel)
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .fetchingManifest, .downloading, .waitingForNetwork, .verifying: true
            default: false
            }
        }
    }

    private(set) var status: [String: Status] = [:]

    /// Weights are a gigabyte or four. Default to Wi-Fi so nobody spends their
    /// data plan by accident; the download waits for Wi-Fi rather than failing.
    var wifiOnly: Bool = UserDefaults.standard.object(forKey: ModelStore.wifiOnlyKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(wifiOnly, forKey: Self.wifiOnlyKey) }
    }
    private static let wifiOnlyKey = "lantern.wifiOnly"

    let root: URL
    private let hub: HuggingFaceHub
    private var tasks: [String: Task<Void, Never>] = [:]

    init(root: URL = ModelStore.defaultRoot, hub: HuggingFaceHub = HuggingFaceHub()) {
        self.root = root
        self.hub = hub
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        refresh()
    }

    /// Application Support, so the weights survive an app update and never sync
    /// to iCloud. Backup exclusion is set per model folder below.
    static var defaultRoot: URL {
        URL.applicationSupportDirectory.appending(path: "Models", directoryHint: .isDirectory)
    }

    func directory(for entry: ModelEntry) -> URL {
        root.appending(path: entry.folderName, directoryHint: .isDirectory)
    }

    func status(for entry: ModelEntry) -> Status {
        status[entry.id] ?? .notInstalled
    }

    func installedModel(for entry: ModelEntry) -> InstalledModel? {
        if case .installed(let model) = status(for: entry) { return model }
        return nil
    }

    var installedEntries: [ModelEntry] {
        ModelCatalog.all.filter { installedModel(for: $0) != nil }
    }

    /// Re-read `install.json` for every catalog entry. Cheap; called at launch
    /// and after any change.
    func refresh() {
        for entry in ModelCatalog.all where !(status[entry.id]?.isBusy ?? false) {
            let url = directory(for: entry).appending(path: "install.json")
            if let data = try? Data(contentsOf: url),
               let model = try? JSONDecoder().decode(InstalledModel.self, from: data),
               model.entryId == entry.id, !model.files.isEmpty,
               !Self.isOtherVersion(model, than: entry),
               Self.filesPresent(model, in: directory(for: entry)) {
                status[entry.id] = .installed(model)
            } else {
                status[entry.id] = .notInstalled
            }
        }
    }

    /// An added model was looked at in one exact version. Files of another are
    /// not it. The built-in ones have not changed since before Lantern, and
    /// taking one away from someone with no signal would do more harm.
    private static func isOtherVersion(_ model: InstalledModel, than entry: ModelEntry) -> Bool {
        guard let revision = entry.revision, !ModelCatalog.builtIn.contains(where: { $0.id == entry.id }) else { return false }
        return model.revision != revision
    }

    private static func filesPresent(_ model: InstalledModel, in directory: URL) -> Bool {
        model.files.allSatisfy { file in
            Integrity.fileSize(at: directory.appending(path: file.path)) == file.size
        }
    }

    #if DEBUG
    func seedPreviewMissing(_ entry: ModelEntry) { status[entry.id] = .notInstalled }

    /// Pretend this one is partway down, for screenshots.
    func seedPreviewDownload(_ entry: ModelEntry, part: Double) {
        status[entry.id] = .downloading(written: Int64(Double(entry.approximateBytes) * part), total: entry.approximateBytes, file: "model.safetensors")
    }

    /// Pretend these models are on the phone, for screenshots in the simulator.
    func seedPreviewInstalled(_ entries: [ModelEntry]) {
        for entry in entries {
            status[entry.id] = .installed(InstalledModel(
                entryId: entry.id, revision: "preview", files: [], totalBytes: entry.approximateBytes, installedAt: Date()))
        }
    }
    #endif

    // MARK: Install

    func install(_ entry: ModelEntry) {
        guard !(status(for: entry).isBusy) else { return }
        status[entry.id] = .fetchingManifest
        let directory = directory(for: entry)
        let hub = hub
        let id = entry.id
        let allowsCellular = !wifiOnly
        let report: @Sendable (Status) -> Void = { [weak self] update in
            Task { @MainActor [weak self] in self?.status[id] = update }
        }
        tasks[id] = Task { [weak self] in
            do {
                let installed = try await Self.performInstall(
                    entry: entry, directory: directory, hub: hub,
                    allowsCellular: allowsCellular, report: report)
                // Added again at another version while this one was coming down.
                let isStale = ModelCatalog.all.first { $0.id == id }.map { Self.isOtherVersion(installed, than: $0) } ?? false
                self?.status[id] = isStale ? .notInstalled : .installed(installed)
            } catch is CancellationError {
                self?.status[id] = .notInstalled
            } catch {
                self?.status[id] = .failed(error.localizedDescription)
            }
            self?.tasks[id] = nil
        }
    }

    func cancel(_ entry: ModelEntry) {
        tasks[entry.id]?.cancel()
    }

    /// Delete the weights. Partial downloads and resume data go too.
    func remove(_ entry: ModelEntry) throws {
        cancel(entry)
        let directory = directory(for: entry)
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
        status[entry.id] = .notInstalled
    }

    var bytesOnDisk: Int64 {
        ModelCatalog.all.compactMap { installedModel(for: $0)?.totalBytes }.reduce(0, +)
    }

    /// Runs off the main actor. Downloads each file in turn, verifies it, and only
    /// then writes `install.json`, so a half-finished folder is never mistaken for
    /// an installed model.
    @concurrent
    nonisolated private static func performInstall(
        entry: ModelEntry,
        directory: URL,
        hub: HuggingFaceHub,
        allowsCellular: Bool,
        report: @Sendable @escaping (Status) -> Void
    ) async throws -> InstalledModel {
        if entry.revision == nil { throw CustomModelError.addAgain(entry.displayName) }
        let manifest = try await hub.manifest(for: entry.id, revision: entry.revision)
        if manifest.gated { throw HubError.gated(entry.id) }

        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try Self.excludeFromBackup(directory)

        let already = manifest.files.filter { Self.isVerified($0, of: manifest.revision, in: directory) }
        let remaining = manifest.files.filter { !already.contains($0) }
        let remainingBytes = remaining.reduce(0) { $0 + $1.size }
        let free = (try? directory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            .volumeAvailableCapacityForImportantUsage) ?? 0
        let needed = DeviceCapability.requiredDiskBytes(for: remainingBytes)
        if remainingBytes > 0, free < needed {
            throw ModelStoreError.notEnoughDisk(needed: needed, free: free)
        }

        var doneBytes = already.reduce(0) { $0 + $1.size }
        let total = manifest.totalBytes

        // From here until the end it is part one version, part another, so it
        // must not pass for either.
        if !remaining.isEmpty { try? fm.removeItem(at: directory.appending(path: "install.json")) }

        for file in remaining {
            try Task.checkCancellation()
            let destination = directory.appending(path: file.path)
            guard HuggingFaceHub.isInside(file.path) else { throw HubError.badResponse }
            try fm.createDirectory(
                at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            let resume = directory.appending(path: file.path + ".\(manifest.revision.prefix(12)).resume")
            let url = hub.downloadURL(repo: entry.id, revision: manifest.revision, path: file.path)
            let base = doneBytes
            report(.downloading(written: base, total: total, file: file.path))

            let downloader = FileDownloader(allowsCellular: allowsCellular)
            let downloaded = try await downloader.download(url, resumeDataURL: resume) { written, _ in
                report(.downloading(written: base + written, total: total, file: file.path))
            } waiting: {
                report(.waitingForNetwork(file: file.path))
            }

            report(.verifying(file: file.path))
            guard Integrity.fileSize(at: downloaded) == file.size else {
                try? fm.removeItem(at: downloaded)
                throw ModelStoreError.sizeMismatch(file.path)
            }
            if let expected = file.sha256 {
                let actual = try Integrity.sha256(of: downloaded)
                guard actual == expected else {
                    try? fm.removeItem(at: downloaded)
                    throw ModelStoreError.checksumMismatch(file.path)
                }
            }
            if file.path.hasSuffix(".safetensors") {
                do { try WeightsHeader.check(downloaded) } catch {
                    try? fm.removeItem(at: downloaded)
                    throw error
                }
            }
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.moveItem(at: downloaded, to: destination)
            try Self.markVerified(file, of: manifest.revision, in: directory)
            doneBytes += file.size
        }

        try Self.removeOthers(than: manifest.files.map(\.path), in: directory)
        let installed = InstalledModel(
            entryId: entry.id, revision: manifest.revision, files: manifest.files,
            totalBytes: total, installedAt: Date())
        let data = try JSONEncoder().encode(installed)
        try data.write(to: directory.appending(path: "install.json"), options: .atomic)
        return installed
    }

    /// The loader reads every weights file in the folder, listed or not, so
    /// ones left from an earlier version must go.
    nonisolated static func removeOthers(than files: [String], in directory: URL) throws {
        // Mac disks ignore case, so two spellings can be one file.
        let wanted = Set((files.flatMap { [$0, $0 + ".verified"] } + ["install.json"]).map { $0.lowercased() })
        let base = directory.standardizedFileURL.resolvingSymlinksInPath().pathComponents
        let found = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey])?.compactMap { $0 as? URL } ?? []
        for url in found where (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
            let path = url.standardizedFileURL.resolvingSymlinksInPath().pathComponents
            guard path.starts(with: base), !wanted.contains(path.dropFirst(base.count).joined(separator: "/").lowercased()) else { continue }
            try FileManager.default.removeItem(at: url)
        }
    }

    // MARK: Per-file verification records

    /// A file counts as verified when it is the right size and its sidecar
    /// `.verified` note carries the checksum that was confirmed. Re-hashing a
    /// 4 GB file on every launch would be the alternative.
    nonisolated private static func isVerified(_ file: RemoteFile, of revision: String, in directory: URL) -> Bool {
        let destination = directory.appending(path: file.path)
        guard Integrity.fileSize(at: destination) == file.size else { return false }
        let note = try? String(contentsOf: directory.appending(path: file.path + ".verified"), encoding: .utf8)
        return note == (file.sha256 ?? "size-only \(revision)")
    }

    nonisolated private static func markVerified(_ file: RemoteFile, of revision: String, in directory: URL) throws {
        // A small file has no checksum, so it only counts for the version it came with.
        let note = file.sha256 ?? "size-only \(revision)"
        try note.write(
            to: directory.appending(path: file.path + ".verified"), atomically: true, encoding: .utf8)
    }

    nonisolated private static func excludeFromBackup(_ url: URL) throws {
        var url = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
    }
}
