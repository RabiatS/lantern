import Foundation
import Observation

/// A fixed set of files from one repository, pinned to one version of it.
nonisolated struct FileBundle: Sendable {
    struct File: Hashable, Sendable {
        let source: String
        let target: String
        let size: Int64
        let sha256: String?
    }

    let repo: String
    let revision: String
    /// Where the files go inside the store's own folder.
    let folder: String
    let files: [File]

    var totalBytes: Int64 { files.reduce(0) { $0 + $1.size } }
}

/// Downloads, verifies and keeps one bundle: the picture model, or the natural
/// voices. Same bones as ModelStore, for things that are not language models.
@Observable
final class BundleStore {
    enum Status: Equatable {
        case notInstalled
        case downloading(written: Int64, total: Int64, file: String)
        case waitingForNetwork(file: String)
        case verifying(file: String)
        case installed
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .downloading, .waitingForNetwork, .verifying: true
            default: false
            }
        }
    }

    private(set) var status: Status = .notInstalled
    /// How much has arrived, 0 to 1.
    var part: Double {
        switch status {
        case .downloading(let written, let total, _): total > 0 ? Double(written) / Double(total) : 0
        case .verifying, .installed: 1
        default: 0
        }
    }
    let root: URL
    private var task: Task<Void, Never>?
    var wifiOnly = true

    private let bundle: FileBundle

    var directory: URL { root.appending(path: bundle.folder, directoryHint: .isDirectory) }

    init(_ bundle: FileBundle, root: URL) {
        self.bundle = bundle
        self.root = root
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        refresh()
    }

    func refresh() {
        guard !status.isBusy else { return }
        let all = bundle.files.allSatisfy { Self.isVerified($0, in: directory) }
        status = all ? .installed : .notInstalled
    }

    var isInstalled: Bool { status == .installed }

    #if DEBUG
    /// Show a state without the files, to look at screens in the simulator.
    func pretend(_ status: Status) { self.status = status }
    #endif

    func install() {
        guard !status.isBusy else { return }
        let directory = directory
        let bundle = bundle
        // At once, so a second tap finds it busy.
        status = .downloading(written: 0, total: bundle.totalBytes, file: "")
        let allowsCellular = !wifiOnly
        let report: @Sendable (Status) -> Void = { [weak self] update in
            Task { @MainActor in self?.status = update }
        }
        task = Task { [weak self] in
            do {
                try await Self.performInstall(bundle, directory: directory, allowsCellular: allowsCellular, report: report)
                self?.status = .installed
            } catch is CancellationError {
                self?.status = .notInstalled
            } catch {
                self?.status = .failed(error.localizedDescription)
            }
            self?.task = nil
        }
    }

    func cancel() { task?.cancel() }

    func remove() throws {
        cancel()
        if FileManager.default.fileExists(atPath: root.path) {
            try FileManager.default.removeItem(at: root)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        }
        status = .notInstalled
    }

    @concurrent
    nonisolated private static func performInstall(
        _ bundle: FileBundle, directory: URL, allowsCellular: Bool, report: @Sendable @escaping (Status) -> Void
    ) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        var url = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)

        let remaining = bundle.files.filter { !isVerified($0, in: directory) }
        let total = bundle.totalBytes
        var done = bundle.files.filter { isVerified($0, in: directory) }.reduce(0) { $0 + $1.size }
        let hub = HuggingFaceHub()
        for file in remaining {
            try Task.checkCancellation()
            let destination = directory.appending(path: file.target)
            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            let resume = directory.appending(path: file.target + ".resume")
            let source = hub.downloadURL(repo: bundle.repo, revision: bundle.revision, path: file.source)
            let base = done
            report(.downloading(written: base, total: total, file: file.source))
            let downloaded = try await FileDownloader(allowsCellular: allowsCellular).download(source, resumeDataURL: resume) { written, _ in
                report(.downloading(written: base + written, total: total, file: file.source))
            } waiting: {
                report(.waitingForNetwork(file: file.source))
            }
            report(.verifying(file: file.source))
            guard Integrity.fileSize(at: downloaded) == file.size else {
                try? fm.removeItem(at: downloaded)
                throw ModelStoreError.sizeMismatch(file.source)
            }
            if let expected = file.sha256 {
                guard try Integrity.sha256(of: downloaded) == expected else {
                    try? fm.removeItem(at: downloaded)
                    throw ModelStoreError.checksumMismatch(file.source)
                }
            }
            if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
            try fm.moveItem(at: downloaded, to: destination)
            try (file.sha256 ?? "size-only").write(to: directory.appending(path: file.target + ".verified"), atomically: true, encoding: .utf8)
            done += file.size
        }
    }

    nonisolated private static func isVerified(_ file: FileBundle.File, in directory: URL) -> Bool {
        guard Integrity.fileSize(at: directory.appending(path: file.target)) == file.size else { return false }
        let note = try? String(contentsOf: directory.appending(path: file.target + ".verified"), encoding: .utf8)
        if note == (file.sha256 ?? "size-only") { return true }
        // Small files used to be checked by size alone. Check them now, in place.
        guard note == "size-only", file.size < 8 << 20, let expected = file.sha256 else { return false }
        return (try? Integrity.sha256(of: directory.appending(path: file.target))) == expected
    }
}
