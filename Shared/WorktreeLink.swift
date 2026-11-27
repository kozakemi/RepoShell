import Foundation

/// A working folder the user picked in the Files app.
/// Git metadata stays in the app. The bookmark identifies the authorized folder.
enum WorktreeLink {
    struct Location: Codable, Equatable {
        let path: String?
        let subfolder: String?
    }

    // Read labels saved by builds that offered a manual name.
    private struct NamedBookmark: Decodable {
        let bookmark: Data
        let displayName: String
    }

    struct FolderLabel {
        private let directoryName: String
        private let displayName: String?
        var needsDisplayName: Bool { displayName == nil }

        init(folder: URL) {
            var localizedName = (try? folder.resourceValues(forKeys: [.localizedNameKey]))?.localizedName
            if localizedName == nil || localizedName == folder.lastPathComponent {
                let fileManagerName = FileManager.default.displayName(atPath: folder.path)
                if fileManagerName != folder.path { localizedName = fileManagerName }
            }
            self.init(folder: folder, localizedName: localizedName)
        }

        init(folder: URL, localizedName: String?) {
            directoryName = folder.lastPathComponent
            if let localizedName, !localizedName.isEmpty, localizedName != directoryName {
                displayName = localizedName
            } else if folder.standardizedFileURL == URL.documentsDirectory.standardizedFileURL {
                displayName = (Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String)
                    ?? "RepoShell"
            } else {
                let parent = Array(folder.deletingLastPathComponent().pathComponents.suffix(4))
                let isContainerRoot = parent.count == 4 && UUID(uuidString: parent[3]) != nil
                    && ((directoryName == "Documents" && parent.prefix(3).elementsEqual(["Containers", "Data", "Application"]))
                        || (directoryName == "File Provider Storage" && parent.prefix(3).elementsEqual(["Containers", "Shared", "AppGroup"])))
                // Files can show an app or provider title while returning its backing directory.
                displayName = isContainerRoot ? nil : directoryName
            }
        }

        func workspace(repoName: String, preferredName: String? = nil) -> String {
            let location = location(repoName: repoName, preferredName: preferredName)
            if let path = location.path { return path }
            let fallback = String(localized: "Selected folder")
            guard let subfolder = location.subfolder else { return fallback }
            return "\(fallback)/\(subfolder)"
        }

        func location(repoName: String, preferredName: String? = nil) -> Location {
            let subfolder = subfolderName(repoName: repoName)
            let path = (preferredName ?? displayName).map { name in
                subfolder.map { "\(name)/\($0)" } ?? name
            }
            return Location(path: path, subfolder: subfolder)
        }

        func subfolderName(repoName: String) -> String? {
            guard !repoName.isEmpty, repoName != directoryName else { return nil }
            return repoName
        }
    }

    final class Access {
        /// Folder that contains the working files: the chosen location plus the repository name.
        let url: URL
        /// Folder the user picked. Security scope belongs to this URL.
        let scope: URL
        let displayName: String?
        private let started: Bool
        private let lock = NSLock()
        private var stopped = false
        init(url: URL, scope: URL, started: Bool, displayName: String?) {
            self.url = url
            self.scope = scope
            self.started = started
            self.displayName = displayName
        }
        func stop() {
            lock.lock()
            let shouldStop = started && !stopped
            stopped = true
            lock.unlock()
            if shouldStop { scope.stopAccessingSecurityScopedResource() }
        }
        deinit { stop() }
    }

    static func repoName(in identifier: String) -> String? {
        guard identifier.hasPrefix("repo:") else { return nil }
        let body = identifier.dropFirst("repo:".count)
        guard !body.isEmpty else { return nil }
        let name = body.split(separator: "/", maxSplits: 1).first.map(String.init) ?? ""
        return name.isEmpty ? nil : name
    }

    static func save(repoName: String, data: Data) throws {
        let file = directory().appendingPathComponent(safeFileName(repoName))
        try data.write(to: file, options: .atomic)
    }

    static func remove(repoName: String) {
        RepoStorage.removeLink(fileName: safeFileName(repoName))
    }

    static func begin(repoName: String, storageBase: URL? = nil) -> Access? {
        let file = directory(base: storageBase).appendingPathComponent(safeFileName(repoName))
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? makeAccess(from: data, repoName: repoName)
    }

    /// Destructive single-file recovery must not silently fall back to the app
    /// sandbox or recreate a missing linked workspace while resolving a bookmark.
    static func beginForFileRestore(repoName: String) throws -> Access? {
        let file = directory().appendingPathComponent(safeFileName(repoName))
        let data: Data
        do { data = try Data(contentsOf: file) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        return try makeAccess(from: data, repoName: repoName, createWorkingDirectory: false)
    }

    static func makeAccess(from data: Data, repoName: String, createWorkingDirectory: Bool = true) throws -> Access {
        let named = try? JSONDecoder().decode(NamedBookmark.self, from: data)
        var stale = false
        let scope = try URL(
            resolvingBookmarkData: named?.bookmark ?? data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        let started = scope.startAccessingSecurityScopedResource()
        if !started && !FileManager.default.isReadableFile(atPath: scope.path) {
            throw CocoaError(.fileReadNoPermission)
        }
        let work = workDirectory(parent: scope, repoName: repoName)
        if !createWorkingDirectory {
            guard (try? work.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
                if started { scope.stopAccessingSecurityScopedResource() }
                throw CocoaError(.fileNoSuchFile)
            }
        } else if work.standardizedFileURL.path != scope.standardizedFileURL.path {
            do {
                try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            } catch {
                if started { scope.stopAccessingSecurityScopedResource() }
                throw error
            }
        }
        return Access(url: work, scope: scope, started: started, displayName: named?.displayName)
    }

    /// Working files live in `<chosen folder>/<repository name>`.
    /// If the chosen folder is already named after the repository, it is used as-is.
    static func workDirectory(parent: URL, repoName: String) -> URL {
        if parent.lastPathComponent == repoName { return parent }
        return parent.appendingPathComponent(repoName, isDirectory: true)
    }

    static func bookmark(for folder: URL) throws -> Data {
        try folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    static func displayName(repoName: String) -> String? {
        guard let access = begin(repoName: repoName) else { return nil }
        defer { access.stop() }
        return displayName(for: access)
    }

    static func displayName(for access: Access) -> String {
        FolderLabel(folder: access.scope).workspace(repoName: access.url.lastPathComponent, preferredName: access.displayName)
    }

    static func location(for access: Access) -> Location {
        FolderLabel(folder: access.scope).location(repoName: access.url.lastPathComponent, preferredName: access.displayName)
    }

    private static func directory(base: URL? = nil) -> URL {
        let base = base ?? RepoStorage.storageBase()
        let directory = base.appendingPathComponent("worktree-links", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private static func safeFileName(_ repoName: String) -> String {
        repoName.replacingOccurrences(of: "/", with: "_") + ".bookmark"
    }
}
