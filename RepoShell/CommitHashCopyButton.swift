import SwiftUI
import UIKit

@MainActor enum CommitClipboard {
    nonisolated static func isFullOID(_ oid: String) -> Bool {
        (oid.utf8.count == 40 || oid.utf8.count == 64) && oid.utf8.allSatisfy {
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        }
    }
    static func copyMessage(_ message: String, to pasteboard: UIPasteboard? = nil) {
        (pasteboard ?? .general).string = message
    }
    @discardableResult static func copy(_ oid: String, to pasteboard: UIPasteboard? = nil) -> Bool {
        guard isFullOID(oid) else { return false }
        (pasteboard ?? .general).string = oid
        return true
    }
}

/// Long press a commit reference or row for clipboard actions. Message lookup
/// reads only the fixed commit object, never a diff or a history page.
private struct CommitCopyActions<Extra: View>: ViewModifier {
    let repo: URL
    let oid: String
    let extra: Extra
    @State private var failure: String?
    @State private var copying = false
    func body(content: Content) -> some View {
        content.contextMenu {
            extra
            Section {
                Button("Copy commit hash", systemImage: "number") { CommitClipboard.copy(oid) }
                    .disabled(!CommitClipboard.isFullOID(oid))
                Button("Copy commit message", systemImage: "text.alignleft") {
                    guard !copying else { return }
                    copying = true
                    Task {
                        defer { copying = false }
                        do {
                            let message = try await Task.detached(priority: .userInitiated) {
                                try GitClient.commitMessage(at: repo, commit: oid)
                            }.value
                            guard !Task.isCancelled else { return }
                            CommitClipboard.copyMessage(message)
                        } catch { failure = error.localizedDescription }
                    }
                }.disabled(copying || !CommitClipboard.isFullOID(oid))
            }
        }
        .alert("Could not read that commit.", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK", role: .cancel) { failure = nil }
        } message: { Text(failure ?? "") }
    }
}

extension View {
    func commitCopyActions(repo: URL, oid: String) -> some View {
        modifier(CommitCopyActions(repo: repo, oid: oid, extra: EmptyView()))
    }

    /// Same copy actions, with `extra` listed above them in the long-press menu.
    func commitCopyActions<Extra: View>(repo: URL, oid: String, @ViewBuilder extra: () -> Extra) -> some View {
        modifier(CommitCopyActions(repo: repo, oid: oid, extra: extra()))
    }
}

struct CommitReferenceLabel: View {
    let repo: URL
    let oid: String
    var full = false
    var body: some View {
        Text(full ? oid : String(oid.prefix(7)))
            .monospaced()
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("commit.reference.\(oid)")
            .commitCopyActions(repo: repo, oid: oid)
    }
}
