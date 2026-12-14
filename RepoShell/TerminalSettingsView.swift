import SwiftUI
import SwiftTerm
import UIKit

/// iSH-style Terminal Settings sheet for configuring font family, font size, and color theme.
struct TerminalSettingsSheet: View {
    @Binding var fontSize: Double
    @Binding var fontFamilyID: String
    @Binding var themeID: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var pointSize: CGFloat { CGFloat(TerminalFont.clamped(fontSize)) }
    private var selectedFamily: TerminalFontFamily { TerminalFontFamily.resolved(id: fontFamilyID) }
    private var selectedTheme: TerminalTheme { TerminalTheme.resolved(id: themeID) }

    var body: some View {
        NavigationStack {
            Form {
                previewSection
                fontSection
                themeSection
            }
            .navigationTitle("Terminal Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var previewSection: some View {
        Section("Preview") {
            TerminalFontPreview(
                size: pointSize,
                family: selectedFamily,
                theme: selectedTheme,
                colorScheme: colorScheme
            )
            .frame(maxWidth: .infinity, minHeight: max(56, pointSize * 2.4), alignment: .leading)
            .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            .listRowBackground(previewRowBackground)
        }
    }

    private var previewRowBackground: some View {
        SwiftUI.Color(selectedTheme.resolvedBackground(for: colorScheme))
    }

    private var fontSection: some View {
        Section("Font") {
            Picker("Font", selection: $fontFamilyID) {
                ForEach(TerminalFontFamily.allCases) { family in
                    Text(family.displayName).tag(family.rawValue)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("terminal.font.family")

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Size")
                    Spacer()
                    Text("\(Int(pointSize)) pt")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("terminal.font.value")
                }

                HStack(spacing: 12) {
                    Button {
                        fontSize = TerminalFont.clamped(pointSize - 1)
                    } label: {
                        Image(systemName: "minus.circle")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .disabled(pointSize <= CGFloat(TerminalFont.minimum))
                    .accessibilityIdentifier("terminal.font.decrease")
                    .accessibilityLabel(Text("Decrease Font Size"))

                    Slider(value: $fontSize, in: TerminalFont.minimum...TerminalFont.maximum, step: 1)
                        .accessibilityIdentifier("terminal.font.slider")
                        .accessibilityLabel(Text("Font Size"))

                    Button {
                        fontSize = TerminalFont.clamped(pointSize + 1)
                    } label: {
                        Image(systemName: "plus.circle")
                            .font(.title3)
                    }
                    .buttonStyle(.borderless)
                    .disabled(pointSize >= CGFloat(TerminalFont.maximum))
                    .accessibilityIdentifier("terminal.font.increase")
                    .accessibilityLabel(Text("Increase Font Size"))
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var themeSection: some View {
        Section("Theme") {
            ForEach(TerminalTheme.all) { theme in
                Button {
                    themeID = theme.id
                } label: {
                    HStack(spacing: 12) {
                        themeSwatches(theme.previewPalette)
                        Text(theme.name)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 8)
                        if selectedTheme.id == theme.id {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("terminal.theme.\(theme.id)")
            }
        }
    }

    private func themeSwatches(_ palette: [SwiftUI.Color]) -> some View {
        HStack(spacing: 3) {
            ForEach(Array(palette.prefix(5).enumerated()), id: \.offset) { _, color in
                Circle()
                    .fill(color)
                    .overlay(Circle().stroke(SwiftUI.Color.primary.opacity(0.15), lineWidth: 0.5))
                    .frame(width: 12, height: 12)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Live sample of the terminal face using the selected font family, point size, and theme colors.
struct TerminalFontPreview: UIViewRepresentable {
    var size: CGFloat
    var family: TerminalFontFamily = .system
    var theme: TerminalTheme = .system
    var colorScheme: ColorScheme = .light

    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.accessibilityIdentifier = "terminal.font.preview"
        label.numberOfLines = 0
        label.adjustsFontForContentSizeCategory = false
        label.textAlignment = .left
        apply(to: label)
        return label
    }

    func updateUIView(_ label: UILabel, context: Context) {
        apply(to: label)
    }

    private func apply(to label: UILabel) {
        let bg = theme.resolvedBackground(for: colorScheme)
        let fg = theme.resolvedForeground(for: colorScheme)
        let ansi = theme.resolvedAnsiColors(for: colorScheme)
        let uiFont = family.font(size: size)

        let cyan = uiColor(ansi[6])
        let green = uiColor(ansi[2])
        let yellow = uiColor(ansi[3])

        let text = NSMutableAttributedString()
        func append(_ string: String, color: UIColor) {
            text.append(NSAttributedString(string: string, attributes: [
                .font: uiFont,
                .foregroundColor: color,
            ]))
        }

        append("\u{e725} main", color: cyan)
        append("  /shared", color: yellow)
        append(" $", color: green)
        append(" git status", color: fg)

        label.font = uiFont
        label.textColor = fg
        label.backgroundColor = bg
        label.attributedText = text
    }

    private func uiColor(_ color: SwiftTerm.Color) -> UIColor {
        UIColor(
            red: CGFloat(color.red) / 65535.0,
            green: CGFloat(color.green) / 65535.0,
            blue: CGFloat(color.blue) / 65535.0,
            alpha: 1.0
        )
    }
}
