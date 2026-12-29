import AVKit
import PDFKit
import QuickLook
import SwiftUI
import UIKit
import WebKit

/// What the file page's toolbar menu needs to know about the text being shown.
/// The page publishes it through a preference, so the menu lives in the navigation bar
/// instead of taking rows out of the content.
struct PreviewTextActions: Equatable {
    var text: String
    var encoding: PreviewTextEncoding?
    var confidence: PreviewEncodingConfidence?
    var isMarkdown: Bool
    var rendered: Bool
}

struct PreviewTextActionsKey: PreferenceKey {
    static let defaultValue: PreviewTextActions? = nil
    static func reduce(value: inout PreviewTextActions?, nextValue: () -> PreviewTextActions?) {
        value = nextValue() ?? value
    }
}

/// Which UIKit view in the current page should handle Find, and the commands the menu sends it.
@MainActor final class PreviewFindCoordinator: ObservableObject {
    weak var textView: UITextView?
    weak var webView: WKWebView?
    var canFind: Bool { textView != nil || webView != nil }
    func register(textView: UITextView) { webView = nil; self.textView = textView }
    func register(webView: WKWebView) { textView = nil; self.webView = webView }
    func clear() { textView = nil; webView = nil }
    func present() {
        if let textView {
            textView.findInteraction?.presentFindNavigator(showingReplace: false)
        } else if let webView {
            webView.findInteraction?.presentFindNavigator(showingReplace: false)
        }
    }
}

enum PreviewTextZoom {
    static let storageKey = "file.preview.fontScale"
    static let minimum = 0.6
    static let maximum = 2.5
    static let defaultScale = 1.0
    static let step = 0.1

    static func clamped(_ value: Double) -> Double {
        let bounded = min(max(value, minimum), maximum)
        return (bounded * 20).rounded() / 20.0
    }

    static func increased(from value: Double) -> Double {
        clamped(clamped(value) + step)
    }

    static func decreased(from value: Double) -> Double {
        clamped(clamped(value) - step)
    }

    static func scaledPointSize(base: CGFloat, scale: Double, min minPt: CGFloat = 10, max maxPt: CGFloat = 64) -> CGFloat {
        min(maxPt, max(minPt, (base * CGFloat(clamped(scale))).rounded()))
    }

    static func percentageLabel(for scale: Double) -> String {
        "\(Int((clamped(scale) * 100).rounded()))%"
    }
}

struct PreviewTextPage: View {
    @AppStorage("file.preview.lineNumbers") private var lineNumbers = true
    @AppStorage(PreviewTextZoom.storageKey) private var fontScale = PreviewTextZoom.defaultScale
    let state: WorkspacePreviewModel.TextState
    @Binding var markdownMode: PreviewMarkdownMode
    var localContext: MarkdownImageContext? = nil
    var choose: (PreviewTextEncoding) -> Void
    @EnvironmentObject private var find: PreviewFindCoordinator
    @State private var livePinchScale: Double?
    @State private var hudScale: Double?
    @State private var hudHideTask: Task<Void, Never>?

    private var showsRendered: Bool { state.kind == .markdown && markdownMode == .rendered }
    private var hasDisplayableText: Bool { state.failure == nil && state.encoding != nil }

    var body: some View {
        VStack(spacing: 0) {
            if let note = state.note {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .accessibilityIdentifier("file.preview.note")
            }
            if let failure = state.failure {
                Text(failure)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                    .accessibilityIdentifier("file.preview.encoding.failure")
            } else if state.encoding == nil {
                ContentUnavailableView("Files", systemImage: "textformat", description: Text(state.prompt ?? ""))
                    .accessibilityIdentifier("file.preview.encoding.prompt")
            } else if showsRendered {
                PreviewMarkdownView(markdown: state.text, localContext: localContext) { live in
                    livePinchScale = live
                }
                .ignoresSafeArea(.container, edges: .bottom)
            } else {
                SourceTextView(text: state.text, spans: state.spans, lineNumbers: lineNumbers)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .overlay(alignment: .bottom) {
            if let shownScale = livePinchScale ?? hudScale {
                let canReset = livePinchScale == nil && abs(PreviewTextZoom.clamped(shownScale) - PreviewTextZoom.defaultScale) >= 0.001
                Group {
                    if canReset {
                        Button {
                            fontScale = PreviewTextZoom.defaultScale
                        } label: {
                            zoomHUDLabel(scale: shownScale)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Reset Text Size"))
                    } else {
                        zoomHUDLabel(scale: shownScale)
                    }
                }
                .padding(.bottom, 20)
                .transition(.opacity)
            }
        }
        .background {
            if hasDisplayableText {
                zoomShortcuts
            }
        }
        .onChange(of: fontScale) { _, newValue in
            hudScale = newValue
            hudHideTask?.cancel()
            hudHideTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1200))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.2)) { hudScale = nil }
            }
        }
        // An undecodable file still needs its encoding menu, so publish even when there is no text.
        .preference(key: PreviewTextActionsKey.self, value: PreviewTextActions(
            text: hasDisplayableText ? state.text : "",
            encoding: state.encoding, confidence: state.confidence,
            isMarkdown: state.kind == .markdown, rendered: showsRendered))
        .onDisappear {
            hudHideTask?.cancel()
            find.clear()
        }
    }

    private func zoomHUDLabel(scale: Double) -> some View {
        Text(verbatim: PreviewTextZoom.percentageLabel(for: scale))
            .font(.caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.regularMaterial, in: Capsule())
    }

    private var zoomShortcuts: some View {
        Group {
            Button("Larger Text") { fontScale = PreviewTextZoom.increased(from: fontScale) }
                .keyboardShortcut("=", modifiers: .command)
            Button("Smaller Text") { fontScale = PreviewTextZoom.decreased(from: fontScale) }
                .keyboardShortcut("-", modifiers: .command)
            Button("Reset Text Size") { fontScale = PreviewTextZoom.defaultScale }
                .keyboardShortcut("0", modifiers: .command)
        }
        .hidden()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Keeps file actions in the navigation toolbar, at the bottom of the system’s vertical bar on Duo.
struct PreviewContentsToolbar: ViewModifier {
    @AppStorage("file.preview.lineNumbers") private var lineNumbers = true
    @AppStorage(PreviewTextZoom.storageKey) private var fontScale = PreviewTextZoom.defaultScale
    let actions: PreviewTextActions?
    @Binding var markdownMode: PreviewMarkdownMode
    let path: String
    /// Passed in rather than read from the environment: the toolbar is attached to the same view that
    /// receives the environment object, so the object is not visible to it yet.
    @ObservedObject var find: PreviewFindCoordinator
    /// History and Blame entries, only for the working-tree file.
    var inspectLinks: FileInspectLinks? = nil
    let share: () -> Void
    let isPreparingShare: Bool
    let choose: (PreviewTextEncoding) -> Void

#if compiler(>=6.4.1)
    @Environment(\.self) private var environment
#endif

    private var showsMarkdownMode: Bool {
        guard let actions else { return false }
        return actions.isMarkdown && !actions.text.isEmpty
    }

    private var actionPlacement: ToolbarItemPlacement {
#if compiler(>=6.4.1)
        if #available(iOS 27.1, *), environment.toolbarVerticalEdge != nil { return .bottomBar }
#endif
        return .topBarTrailing
    }

    func body(content: Content) -> some View {
        content.toolbar {
            if showsMarkdownMode {
                ToolbarItem(placement: actionPlacement) { markdownModeButton }
            }
            ToolbarItem(placement: actionPlacement) { previewMenu }
        }
    }

    private var markdownModeButton: some View {
        Button {
            markdownMode = markdownMode == .rendered ? .source : .rendered
        } label: {
            Label(markdownMode == .rendered ? "Show Source" : "Show Rendered",
                  systemImage: markdownMode == .rendered ? "chevron.left.forwardslash.chevron.right" : "doc.richtext")
        }
        .accessibilityIdentifier("file.preview.markdown.mode")
    }

    private var previewMenu: some View {
        Menu {
            if let inspectLinks {
                Section {
                    Button("File History", systemImage: "clock.arrow.circlepath", action: inspectLinks.history)
                        .accessibilityIdentifier("file.menu.history")
                    Button("Blame", systemImage: "person.text.rectangle", action: inspectLinks.blame)
                        .accessibilityIdentifier("file.menu.blame")
                }
            }
            let text = actions?.text ?? ""
            if !text.isEmpty {
                Button("Find in File", systemImage: "magnifyingglass") { find.present() }
                    .disabled(!find.canFind)
            }
            Section {
                if !text.isEmpty {
                    Button("Copy Text", systemImage: "doc.on.doc") { UIPasteboard.general.string = text }
                }
                Button("Copy Path", systemImage: "link") { UIPasteboard.general.string = path }
                Button(isPreparingShare ? "Preparing File…" : "Share File", systemImage: "square.and.arrow.up", action: share)
                    .disabled(isPreparingShare)
                    .accessibilityIdentifier("file.preview.share")
            }
            if let actions {
                if !text.isEmpty {
                    Section {
                        ControlGroup {
                            Button {
                                fontScale = PreviewTextZoom.decreased(from: fontScale)
                            } label: {
                                Label("Smaller Text", systemImage: "textformat.size.smaller")
                            }
                            .disabled(PreviewTextZoom.clamped(fontScale) <= PreviewTextZoom.minimum)

                            Button {
                                fontScale = PreviewTextZoom.defaultScale
                            } label: {
                                Text(verbatim: PreviewTextZoom.percentageLabel(for: fontScale))
                            }
                            .disabled(abs(PreviewTextZoom.clamped(fontScale) - PreviewTextZoom.defaultScale) < 0.001)
                            .accessibilityLabel(Text("Reset Text Size"))

                            Button {
                                fontScale = PreviewTextZoom.increased(from: fontScale)
                            } label: {
                                Label("Larger Text", systemImage: "textformat.size.larger")
                            }
                            .disabled(PreviewTextZoom.clamped(fontScale) >= PreviewTextZoom.maximum)
                        } label: {
                            Label("Text Size", systemImage: "textformat.size")
                        }
                    }
                }
                if !text.isEmpty, !(actions.isMarkdown && actions.rendered) {
                    Toggle(isOn: $lineNumbers) { Label("Line numbers", systemImage: "list.number") }
                }
                Picker(selection: Binding(get: { actions.encoding }, set: { if let value = $0 { choose(value) } })) {
                    ForEach(PreviewTextEncoding.allCases) { Text($0.title).tag(Optional($0)) }
                } label: {
                    Label(PreviewLabels.encodingCaption(encoding: actions.encoding, confidence: actions.confidence), systemImage: "textformat")
                }
                .pickerStyle(.menu)
            }
        } label: {
            Label("More", systemImage: "ellipsis.circle")
        }
        .accessibilityIdentifier("file.preview.more")
    }
}

struct RepositoryShareSheet: UIViewControllerRepresentable {
    let asset: PreviewAsset
    let finish: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [asset.fileURL], applicationActivities: nil)
        controller.completionWithItemsHandler = { [asset] _, _, _, _ in
            withExtendedLifetime(asset) { finish() }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ImageComparisonView: View {
    let comparison: ImageComparison
    let beforeTitle: LocalizedStringKey
    let afterTitle: LocalizedStringKey
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            pane(comparison.before, title: beforeTitle)
                .accessibilityIdentifier("diff.image.before")
            pane(comparison.after, title: afterTitle)
                .accessibilityIdentifier("diff.image.after")
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private func pane(_ side: PreviewLoadResult, title: LocalizedStringKey) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let data = side.thumbnail, let image = UIImage(data: data) {
                WorkspaceImagePreview(image: image)
                Text(PreviewLabels.imageCaption(side.descriptor))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Group {
                    switch side.descriptor.status {
                    case .missing:
                        Text("No file in this version")
                    case .unsupported:
                        Text("No image preview available")
                    default:
                        Text(PreviewLabels.message(side.descriptor))
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(uiColor: .secondarySystemBackground))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct WorkspaceQuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        // Quick Look owns navigation UI and its remote preview lifecycle. Give
        // it a UIKit navigation container rather than loading its view early.
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ navigation: UINavigationController, context: Context) {
        guard let controller = navigation.viewControllers.first as? QLPreviewController else { return }
        guard context.coordinator.url != url || controller.dataSource == nil else { return }
        context.coordinator.url = url
        if controller.dataSource == nil { controller.dataSource = context.coordinator }
        controller.reloadData()
    }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        var url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
            PreviewFileItem(url: url)
        }
    }
}

struct WorkspacePlayerPreview: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let controller = AVPlayerViewController()
        let player = AVPlayer(playerItem: AVPlayerItem(asset: PreviewPlayback.asset(url)))
        player.actionAtItemEnd = .pause
        player.pause()
        controller.player = player
        context.coordinator.url = url
        controller.allowsPictureInPicturePlayback = false
        controller.loadViewIfNeeded()
        controller.view.accessibilityIdentifier = "file.preview.player"
        return controller
    }

    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player == nil || context.coordinator.url != url {
            controller.player?.pause()
            controller.player?.replaceCurrentItem(with: nil)
            let player = AVPlayer(playerItem: AVPlayerItem(asset: PreviewPlayback.asset(url)))
            player.pause()
            controller.player = player
            context.coordinator.url = url
        }
    }
    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: Coordinator) {
        controller.player?.pause()
        controller.player?.replaceCurrentItem(with: nil)
        controller.player = nil
    }
    final class Coordinator { var url: URL? }
}

/// Pinch and double-tap zoom for one already-downsampled image.
/// The scroll view only scales that bitmap; it does not reopen the worktree file.
struct WorkspaceImagePreview: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> PreviewImageCanvas {
        PreviewImageCanvas(image: image)
    }

    func updateUIView(_ view: PreviewImageCanvas, context: Context) {
        guard view.imageView.image !== image else { return }
        view.imageView.image = image
        view.resetFit()
    }
}

final class PreviewImageCanvas: UIScrollView, UIScrollViewDelegate {
    let imageView = UIImageView()
    private var fittedBounds = CGSize.zero
    private var fitting = false

    init(image: UIImage) {
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 8
        bouncesZoom = true
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .secondarySystemBackground
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        imageView.image = image
        imageView.isUserInteractionEnabled = true
        imageView.isAccessibilityElement = true
        imageView.accessibilityIdentifier = "file.preview.image"
        imageView.accessibilityLabel = String(localized: "Image preview")
        addSubview(imageView)
        let tap = UITapGestureRecognizer(target: self, action: #selector(toggleZoom(_:)))
        tap.numberOfTapsRequired = 2
        addGestureRecognizer(tap)
        accessibilityIdentifier = "file.preview.zoom"
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard !fitting, bounds.width > 1, bounds.height > 1 else { return }
        if bounds.size != fittedBounds, zoomScale <= minimumZoomScale + 0.01 {
            fittedBounds = bounds.size
            fitting = true
            fit()
            fitting = false
        }
        centerImage()
    }

    func resetFit() {
        fittedBounds = .zero
        setZoomScale(minimumZoomScale, animated: false)
        setNeedsLayout()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    private func fit() {
        guard let image = imageView.image, image.size.width > 0, image.size.height > 0, bounds.width > 1, bounds.height > 1 else { return }
        let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        imageView.frame = CGRect(origin: .zero, size: size)
        contentSize = size
        zoomScale = minimumZoomScale
    }

    private func centerImage() {
        let extraX = max(0, (bounds.width - contentSize.width) / 2)
        let extraY = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: extraY, left: extraX, bottom: extraY, right: extraX)
    }

    @objc private func toggleZoom(_ gesture: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale + 0.01 {
            setZoomScale(minimumZoomScale, animated: true)
            return
        }
        let point = gesture.location(in: imageView)
        let next = min(maximumZoomScale, 3)
        let width = bounds.width / next
        let height = bounds.height / next
        zoom(to: CGRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height), animated: true)
    }
}

/// Shows one validated PDF snapshot. PDFKit draws pages as they become visible.
struct WorkspacePDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.displayBox = .cropBox
        view.backgroundColor = .secondarySystemBackground
        view.accessibilityIdentifier = "file.preview.pdf"
        view.accessibilityLabel = String(localized: "PDF preview")
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        guard view.document?.documentURL != url else { return }
        view.document = PDFDocument(url: url)
    }
}
