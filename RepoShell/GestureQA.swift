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
            Text(verbatim: String(describing: terminal.phase)).font(.caption)
                .accessibilityIdentifier("gesture.qa.phase")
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
            do {
                let root = FileManager.default.temporaryDirectory.appendingPathComponent("gesture-qa-" + UUID().uuidString)
                try GitClient.initialize(name: "Gesture QA", root: root)
                let repo = root.appendingPathComponent("Gesture QA")
                try Data("# Gesture preview\n\nSwipe the middle of this file to see its history and blame.\n".utf8)
                    .write(to: repo.appendingPathComponent("gesture.md"))
                // Three folders deep, to exercise the way back to the first level.
                let deep = repo.appendingPathComponent("docs/guides/deep")
                try FileManager.default.createDirectory(at: deep, withIntermediateDirectories: true)
                try Data("A note three folders down.\n".utf8).write(to: deep.appendingPathComponent("note.txt"))
                try GitClient.stageAll(at: repo)
                try GitClient.commit(at: repo, message: "Gesture fixture", name: "QA", email: "qa@example.invalid")
                RepoDetailCache.remove("Gesture QA")
                store = RepoStore(root: root, reloadOnStart: false)
            } catch { self.error = error.localizedDescription }
        }
    }
}

#endif

#if DEBUG
/// Opt-in UI automation fixture: the real repository list over three disposable local repositories.
struct ListQAView: View {
    @State private var store: RepoStore?
    var body: some View {
        Group {
            if let store { RepoListView().environmentObject(store) } else { ProgressView() }
        }.task {
            guard store == nil else { return }
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("list-qa-" + UUID().uuidString)
            for name in ["alpha-service", "beta-tools", "docs-site"] {
                try? GitClient.initialize(name: name, root: root)
                let repo = root.appendingPathComponent(name)
                try? Data("x\n".utf8).write(to: repo.appendingPathComponent("a.txt"))
                try? GitClient.stageAll(at: repo)
                try? GitClient.commit(at: repo, message: "init", name: "QA", email: "qa@example.invalid")
            }
            let created = RepoStore(root: root, reloadOnStart: false)
            await created.reload()
            store = created
        }
    }
}
#endif
