import Foundation

/// What the Status tab says about the working folder, kept apart from the view so it can be tested.
enum StatusPresentation {
    struct FileGitBadge: Equatable {
        let letter: String
        let kind: Kind

        enum Kind: Equatable {
            case untracked
            case staged
            case modified
            case conflicted
        }
    }

    /// One line in place of the old `git status` text dump.
    static func summary(for changes: [StatusEntry]) -> String {
        changes.isEmpty
            ? String(localized: "Working tree clean")
            : String(format: String(localized: "Changed files: %lld"), changes.count)
    }

    static func staged(_ changes: [StatusEntry]) -> [StatusEntry] {
        changes.filter(\.staged)
    }

    static func unstaged(_ changes: [StatusEntry]) -> [StatusEntry] {
        changes.filter { $0.unstaged || $0.untracked }
    }

    /// The conflict shortcut belongs on the page only while there is a conflict to resolve.
    static func hasConflicts(_ changes: [StatusEntry]) -> Bool {
        changes.contains { $0.conflicted == true }
    }

    static func fileName(for path: String) -> String {
        (path as NSString).lastPathComponent
    }

    static func folderPath(for path: String) -> String? {
        let folder = (path as NSString).deletingLastPathComponent
        return folder.isEmpty ? nil : folder
    }

    /// Secondary detail shown under a status row without repeating the section title.
    static func secondaryDetail(for entry: StatusEntry) -> String? {
        if let original = entry.originalPath, !original.isEmpty {
            return original
        }
        return folderPath(for: entry.path)
    }

    static func changeBadgeText(for entry: StatusEntry) -> String? {
        if entry.conflicted == true { return String(localized: "Conflicted") }
        if entry.untracked { return String(localized: "Untracked") }
        if entry.staged && entry.unstaged { return String(localized: "Partial") }
        return nil
    }

    static func commitButtonTitle(stagedCount: Int) -> String {
        stagedCount > 0
            ? String(format: String(localized: "Commit (%lld)"), stagedCount)
            : String(localized: "Commit")
    }

    static func stagedSectionTitle(count: Int) -> String {
        String(format: String(localized: "Staged Changes (%lld)"), count)
    }

    static func unstagedSectionTitle(count: Int) -> String {
        String(format: String(localized: "Unstaged Changes (%lld)"), count)
    }

    /// Hide the bulky bottom composer when the repository is loaded, clean, and has no draft.
    static func shouldShowCommitComposer(statusLoaded: Bool, changes: [StatusEntry], message: String) -> Bool {
        !(statusLoaded && changes.isEmpty && message.isEmpty)
    }

    /// Number of leading history rows that are ahead of upstream (unpushed).
    static func aheadCommitCount(sync: SyncCounts?, isCurrentBranchHistory: Bool) -> Int {
        guard isCurrentBranchHistory, let ahead = sync?.ahead, ahead > 0 else { return 0 }
        return ahead
    }

    static func draftKey(for repositoryName: String) -> String {
        "status.commit.draft.\(repositoryName)"
    }

    static func fileBadge(for path: String, in statusByPath: [String: StatusEntry]) -> FileGitBadge? {
        guard let entry = statusByPath[path] else { return nil }
        if entry.conflicted == true {
            return FileGitBadge(letter: "U", kind: .conflicted)
        }
        if entry.untracked {
            return FileGitBadge(letter: "?", kind: .untracked)
        }
        if entry.staged && !entry.unstaged {
            return FileGitBadge(letter: "A", kind: .staged)
        }
        if entry.unstaged || entry.staged {
            return FileGitBadge(letter: "M", kind: .modified)
        }
        return nil
    }
}

enum FileTypeIcon {
    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "svg", "ico", "bmp", "tiff"
    ]
    private static let markdownExtensions: Set<String> = ["md", "markdown", "mdx"]
    private static let plainTextExtensions: Set<String> = ["txt", "log", "rtf", "csv"]
    private static let codeExtensions: Set<String> = [
        "swift", "py", "js", "ts", "tsx", "jsx", "c", "h", "cpp", "hpp", "cc", "m", "mm",
        "rs", "go", "java", "kt", "rb", "sh", "zsh", "bash", "html", "css", "scss", "sql", "php"
    ]
    private static let configExtensions: Set<String> = [
        "json", "yaml", "yml", "toml", "xml", "plist", "ini", "env", "xcconfig"
    ]
    private static let audioExtensions: Set<String> = ["mp3", "wav", "m4a", "aac", "flac", "ogg", "opus"]
    private static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "avi", "mkv", "webm"]
    private static let archiveExtensions: Set<String> = ["zip", "tar", "gz", "bz2", "xz", "7z", "rar", "dmg"]

    static func symbol(for name: String, isDirectory: Bool) -> String {
        if isDirectory { return "folder" }
        let ext = (name as NSString).pathExtension.lowercased()
        if imageExtensions.contains(ext) { return "photo" }
        if ext == "pdf" || markdownExtensions.contains(ext) { return "doc.richtext" }
        if plainTextExtensions.contains(ext) { return "doc.plaintext" }
        if codeExtensions.contains(ext) { return "chevron.left.forwardslash.chevron.right" }
        if configExtensions.contains(ext) { return "curlybraces" }
        if audioExtensions.contains(ext) { return "waveform" }
        if videoExtensions.contains(ext) { return "film" }
        if archiveExtensions.contains(ext) { return "doc.zipper" }
        return "doc.text"
    }
}

enum BranchSwitcherPresentation {
    /// Remote branches that do not yet have a matching local branch (excluding symbolic `*/HEAD` refs).
    static func uncheckedOutRemoteBranches(from branches: [BranchInfo]) -> [BranchInfo] {
        let localNames = Set(branches.filter { !$0.isRemote }.map(\.name))
        return branches.filter { item in
            guard item.isRemote, !item.name.hasSuffix("/HEAD") else { return false }
            let shortName = item.name.split(separator: "/", maxSplits: 1).dropFirst().first.map(String.init) ?? item.name
            return !localNames.contains(shortName)
        }
    }
}

enum CommitDraftStore {
    static func load(for repositoryName: String, defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: StatusPresentation.draftKey(for: repositoryName)) ?? ""
    }

    static func save(_ draft: String, for repositoryName: String, defaults: UserDefaults = .standard) {
        let key = StatusPresentation.draftKey(for: repositoryName)
        if draft.isEmpty {
            defaults.removeObject(forKey: key)
        } else {
            defaults.set(draft, forKey: key)
        }
    }

    static func clear(for repositoryName: String, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: StatusPresentation.draftKey(for: repositoryName))
    }
}
