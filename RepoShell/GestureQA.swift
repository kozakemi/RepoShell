#if DEBUG
import SwiftUI

/// Opt-in UI automation fixture. All Git data is local and disposable; the
/// production repository, preview, PTY and gesture implementations are used.
struct GestureQAView: View {
    @StateObject private var terminal = RepositoryTerminalModel()
    @State private var store: RepoStore?
    @State private var error: String?
    var body: some View {
        VStack(spacing: 0) {
            if !ProcessInfo.processInfo.arguments.contains("--file-operations-qa") {
                Text(verbatim: String(describing: terminal.phase)).font(.caption)
                    .accessibilityIdentifier("gesture.qa.phase")
            }
            if let store {
                RepositoryDetailNavigation(selection: "Gesture QA") { RepoDetailView(name: "Gesture QA", terminal: terminal) }.environmentObject(store)
            } else if let error { Text(verbatim: error) }
            else { ProgressView() }
        }.onChange(of: terminal.phase) { _, phase in
            // A blinking caret is an endless Core Animation animation. Keep
            // XCTest's idle wait finite without disabling page animations.
            if phase == .running { terminal.surface?.feed(text: "\u{1b}[2 q") }
        }.task {
            guard store == nil else { return }
            if ProcessInfo.processInfo.arguments.contains("--gesture-qa-first-terminal") {
                UserDefaults.standard.removeObject(forKey: "terminal.initializationConfirmed")
            }
            do {
                let root = FileManager.default.temporaryDirectory.appendingPathComponent("gesture-qa-" + UUID().uuidString)
                try GitClient.initialize(name: "Gesture QA", root: root)
                let repo = root.appendingPathComponent("Gesture QA")
                try Data("# Gesture preview\n\nSwipe the middle of this file to see its history and blame.\n".utf8)
                    .write(to: repo.appendingPathComponent("gesture.md"))
                let md = """
                # RepoShell Guide

                A short intro with **bold** and `inline code`.

                ## Links

                - [Web page](https://example.invalid/page)
                - [Sample source](Sample.swift)
                - [Deep note](docs/guides/deep/note.txt)
                - [Jump to usage](#usage)
                - [Script link](javascript:alert(1))

                ## Install

                1. Clone the repository
                2. Build with Xcode

                ## Details

                """ + String(repeating: "Paragraph of filler text to make the document long enough to scroll. ", count: 30) + """


                ## Usage

                Find the needle here.
                """
                try Data(md.utf8).write(to: repo.appendingPathComponent("GUIDE.md"))
                let swiftSource = (1...40).map { "let value\($0) = \($0) // line \($0)" }.joined(separator: "\n") + "\nfunc run() { print(\"done\") }\n"
                try Data(swiftSource.utf8).write(to: repo.appendingPathComponent("Sample.swift"))
                // Three folders deep, to exercise the way back to the first level.
                let deep = repo.appendingPathComponent("docs/guides/deep")
                try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
                try Data("A note three folders down.\n".utf8).write(to: deep.appendingPathComponent("note.txt"))
                try GitClient.stageAll(at: repo)
                try GitClient.commit(at: repo, message: "Gesture fixture", name: "QA", email: "qa@example.invalid")
                if !ProcessInfo.processInfo.arguments.contains("--gesture-qa-clean") {
                    // One untracked file and one edited tracked file, so the Status tab has rows to act on.
                    try Data("draft\n".utf8).write(to: repo.appendingPathComponent("draft.txt"))
                    try Data("A note three folders down, edited.\n".utf8).write(to: deep.appendingPathComponent("note.txt"))
                }
                if ProcessInfo.processInfo.arguments.contains("--file-operations-qa") {
                    try FileManager.default.createDirectory(at: repo.appendingPathComponent("Destination"), withIntermediateDirectories: true)
                    try FileManager.default.createDirectory(at: repo.appendingPathComponent("Folder"), withIntermediateDirectories: true)
                    try Data("folder contents\n".utf8).write(to: repo.appendingPathComponent("Folder/inside.txt"))
                }
                RepoDetailCache.remove("Gesture QA")
                store = RepoStore(root: root, reloadOnStart: false)
            } catch { self.error = error.localizedDescription }
        }
    }
}

#endif
