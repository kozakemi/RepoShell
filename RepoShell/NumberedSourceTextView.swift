import UIKit

/// A visual gutter, never inserted in the text storage or copied selection.
final class NumberedSourceTextView: UITextView {
    private(set) var lineStarts = [0]
    private(set) var showsLineNumbers = false
    /// The number shown beside the first line. A blame block shows lines from the middle of a file.
    private(set) var firstLineNumber = 1
    private var numberedText: String?
    private var numberFont = UIFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
    private var gutter: CGFloat = 0

    var currentZoomScale: Double = 1.0
    var onPinchScaleChanged: ((Double) -> Void)?
    private var pinchBaseScale: Double?
    private lazy var pinchGesture: UIPinchGestureRecognizer = {
        UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    }()

    func installPinchGestureIfNeeded() {
        if pinchGesture.view !== self {
            addGestureRecognizer(pinchGesture)
        }
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            pinchBaseScale = currentZoomScale
        case .changed, .ended:
            let base = pinchBaseScale ?? currentZoomScale
            let next = PreviewTextZoom.clamped(base * Double(recognizer.scale))
            if abs(next - currentZoomScale) >= 0.049 {
                currentZoomScale = next
                onPinchScaleChanged?(next)
            }
            if recognizer.state == .ended { pinchBaseScale = nil }
        case .cancelled, .failed:
            pinchBaseScale = nil
        default:
            break
        }
    }

    static func starts(in text: String) -> [Int] {
        let units = Array(text.utf16)
        var result = [0], index = 0
        while index < units.count {
            if units[index] == 13 {
                if index + 1 < units.count, units[index + 1] == 10 { index += 1 }
                result.append(index + 1)
            } else if units[index] == 10 || units[index] == 0x2028 || units[index] == 0x2029 {
                result.append(index + 1)
            }
            index += 1
        }
        return result
    }

    /// `widest` is the largest number that will ever be shown next to this kind of text, so blocks cut
    /// from one file all get the same gutter and their code lines up.
    func configureLineNumbers(_ enabled: Bool, pointSize: CGFloat, firstLine: Int = 1, widest: Int? = nil) {
        if numberedText != text {
            numberedText = text
            lineStarts = Self.starts(in: text ?? "")
        }
        showsLineNumbers = enabled
        firstLineNumber = max(1, firstLine)
        numberFont = .monospacedDigitSystemFont(ofSize: max(11, pointSize * 0.8), weight: .regular)
        let largest = max(widest ?? 0, firstLineNumber + lineStarts.count - 1)
        let width = ceil((String(largest) as NSString).size(withAttributes: [.font: numberFont]).width) + 20
        gutter = enabled ? width : 0
        if textContainerInset.left != gutter + 16 { textContainerInset.left = gutter + 16 }
        setNeedsDisplay()
    }

    override func layoutSubviews() { super.layoutSubviews(); setNeedsDisplay() }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard showsLineNumbers, let context = UIGraphicsGetCurrentContext() else { return }
        let x = contentOffset.x
        UIColor.secondarySystemBackground.setFill()
        context.fill(CGRect(x: x, y: contentOffset.y, width: gutter, height: bounds.height))
        let visible = CGRect(x: 0, y: contentOffset.y - textContainerInset.top, width: bounds.width, height: bounds.height)
        let glyphs = layoutManager.glyphRange(forBoundingRect: visible, in: textContainer)
        layoutManager.enumerateLineFragments(forGlyphRange: glyphs) { [self] fragment, _, _, range, _ in
            let character = layoutManager.characterIndexForGlyph(at: range.location)
            // Binary search avoids scanning all source lines on every scroll.
            var low = 0, high = lineStarts.count
            while low < high {
                let mid = (low + high) / 2
                if lineStarts[mid] < character { low = mid + 1 } else { high = mid }
            }
            guard low < lineStarts.count, lineStarts[low] == character else { return }
            drawNumber(low + firstLineNumber, at: fragment.minY + textContainerInset.top, x: x)
        }
        if text.isEmpty || lineStarts.last == (text as NSString).length {
            let fragment = layoutManager.extraLineFragmentRect
            if fragment.height > 0 { drawNumber(firstLineNumber + lineStarts.count - 1, at: fragment.minY + textContainerInset.top, x: x) }
        }
    }

    private func drawNumber(_ value: Int, at y: CGFloat, x: CGFloat) {
        let style = NSMutableParagraphStyle(); style.alignment = .right
        (String(value) as NSString).draw(in: CGRect(x: x + 4, y: y + max(0, ((font?.lineHeight ?? numberFont.lineHeight) - numberFont.lineHeight) / 2), width: gutter - 12, height: numberFont.lineHeight + 2), withAttributes: [.font: numberFont, .foregroundColor: UIColor.secondaryLabel, .paragraphStyle: style])
    }
}
