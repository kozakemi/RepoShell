import Foundation

/// What the Status tab says about the working folder, kept apart from the view so it can be tested.
enum StatusPresentation {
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
}
