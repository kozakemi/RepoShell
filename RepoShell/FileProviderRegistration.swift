import FileProvider
import Foundation
import os

enum FileProviderRegistration {
    static let domain = NSFileProviderDomain(
        identifier: NSFileProviderDomainIdentifier("repositories"),
        displayName: "RepoShell"
    )

#if targetEnvironment(simulator)
    private static let documentsFallback = OSAllocatedUnfairLock(initialState: false)
#endif

    static var usesProviderLocation: Bool {
#if targetEnvironment(simulator)
        if documentsFallback.withLock({ $0 }) { return false }
#endif
        return RepoStorage.groupContainer != nil
    }

    static func register(report: ((String?) -> Void)? = nil) {
#if targetEnvironment(simulator)
        do {
            guard let group = RepoStorage.groupContainer else { throw CocoaError(.fileReadNoPermission) }
            try ProviderWorkspace.publish(repositories: RepoStorage.repositoriesRoot(), metadata: RepoStorage.storageBase(), sharedGroup: group)
        } catch {
            report?(String(format: String(localized: "The Files location could not be added: %@"), error.localizedDescription))
            return
        }
#endif
        NSFileProviderManager.add(domain) { error in
#if targetEnvironment(simulator)
            // The 17.0 simulator can deny creation of the replicated root.
            // Only offer Documents if it is already the live workspace.
            if #unavailable(iOS 18), RepoStorage.usesDocumentsFolder {
                let denied = (error as? POSIXError)?.code == .EPERM
                documentsFallback.withLock { $0 = denied }
            }
#endif
            if error == nil { signal() }
            let message = error.map { error in
                String(
                    format: String(localized: "The Files location could not be added: %@"),
                    error.localizedDescription
                )
            }
            report?(message)
        }
    }

    static func signal(_ identifier: NSFileProviderItemIdentifier = .rootContainer) {
        guard let manager = NSFileProviderManager(for: domain) else { return }
        manager.signalEnumerator(for: identifier) { _ in }
        // Replicated providers also need an indexed change notification when no
        // folder enumerator is active (for example, while the app is foreground).
        if identifier != .workingSet { manager.signalEnumerator(for: .workingSet) { _ in } }
    }
}
