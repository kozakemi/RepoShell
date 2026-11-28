import SafariServices
import SwiftUI

/// A web page to show in the system's in-app browser. Only http and https can be built:
/// SFSafariViewController raises an exception for any other scheme.
struct InAppBrowserDestination: Identifiable, Equatable {
    let url: URL
    var id: URL { url }

    init?(url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        self.url = url
    }
}

/// SFSafariViewController: the same browser chrome as Safari (address bar, reload, share, Done),
/// run out of process, with its own storage that is not shared with this app.
struct InAppBrowser: UIViewControllerRepresentable {
    let url: URL
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let configuration = SFSafariViewController.Configuration()
        configuration.entersReaderIfAvailable = false
        configuration.barCollapsingEnabled = true
        let controller = SFSafariViewController(url: url, configuration: configuration)
        controller.delegate = context.coordinator
        controller.view.accessibilityIdentifier = "markdown.browser"
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { onFinish() }
    }
}
