import SwiftUI

// MARK: - WHOOP settings pieces (SCR-37…45)
//
// WHOOP's settings sub-pages are not iOS lists: a caps title in the bar, caps switch rows
// with a grey line under them, filled rounded boxes (#2E3237) for rows and values, and
// pills for actions. These pieces build Wateen's own settings pages in that style.

/// The page: WHOOP background, caps title, roomy column.
struct WSettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) { content() }
                .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.interactively)
        .whoopPage()
        .tint(Palette.recoveryHigh)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text(tr(title)).homeCaps(15) } }
    }
}

/// Fill of WHOOP's settings boxes.
let wSettingsFill = Color(light: 0xF0F1F3, dark: 0x2E3237)
/// A search field or box set into the page: darker than the page, but only lightly in light mode.
let wWellFill = Color(uiColor: UIColor { UIColor.black.withAlphaComponent($0.userInterfaceStyle == .dark ? 0.25 : 0.05) })

/// Caps group heading with its rows under it.
struct WSettingsGroup<Content: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr(title)).homeCaps(13, color: Palette.textSecondary).accessibilityAddTraits(.isHeader)
            content()
            if let note { WSettingsNote(text: note) }
        }
    }
}

struct WSettingsNote: View {
    let text: String
    var body: some View {
        Text(tr(text)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
    }
}

/// WHOOP's switch row: caps title and switch, the grey line under it.
struct WToggleRow: View {
    let title: String
    @Binding var isOn: Bool
    var note: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: $isOn) { Text(tr(title)).homeCaps(14) }
            if let note { WSettingsNote(text: note) }
        }
    }
}

/// A filled box: caps label on one side, the value on the other.
struct WValueBox<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Text(tr(title)).homeCaps(13).lineLimit(2).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 18).frame(minHeight: 56)
        .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// A choice: tapping the box opens a menu of the options.
struct WMenuRow<V: Hashable>: View {
    let title: String
    @Binding var selection: V
    let options: [(V, String)]

    var body: some View {
        Menu {
            Picker(tr(title), selection: $selection) {
                ForEach(options.indices, id: \.self) { i in Text(tr(options[i].1)).tag(options[i].0) }
            }
        } label: {
            WValueBox(title: title) {
                HStack(spacing: 6) {
                    Text(tr(options.first { $0.0 == selection }?.1 ?? "")).font(.w(16, .medium)).foregroundStyle(.wText)
                    Image(systemName: "chevron.up.chevron.down").font(.w(12, .semibold)).foregroundStyle(.wText2)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// A number with − and + on either side of it.
struct WStepRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    let format: (Double) -> String

    var body: some View {
        WValueBox(title: title) {
            HStack(spacing: 4) {
                button("minus", tr("Less")) { value = max(range.lowerBound, value - step) }.disabled(value <= range.lowerBound)
                Text(format(value).displayDigits).font(.wNum(16, .semibold)).monospacedDigit().foregroundStyle(.wText)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(minWidth: 70)
                button("plus", tr("More")) { value = min(range.upperBound, value + step) }.disabled(value >= range.upperBound)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr(title))
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = min(range.upperBound, value + step)
            case .decrement: value = max(range.lowerBound, value - step)
            @unknown default: break
            }
        }
    }

    private func button(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.w(13, .bold)).foregroundStyle(.wText)
                .frame(width: 34, height: 34)
                .background(Palette.textPrimary.opacity(0.10), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension WStepRow {
    /// Whole numbers stored as Int.
    init(title: String, int value: Binding<Int>, range: ClosedRange<Int>, step: Int = 1, format: @escaping (Int) -> String) {
        self.init(title: title,
                  value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }),
                  range: Double(range.lowerBound)...Double(range.upperBound), step: Double(step),
                  format: { format(Int($0.rounded())) })
    }
}

/// A text field in a filled box with its caps label above.
struct WFieldRow: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr(title)).homeCaps(12, color: Palette.textSecondary)
            TextField(tr(placeholder), text: $text)
                .font(.w(17)).foregroundStyle(.wText)
                .padding(.horizontal, 16).frame(minHeight: 52)
                .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

/// A label and a plain value, no control.
struct WInfoRow: View {
    let title: String
    let value: String
    var body: some View {
        WValueBox(title: title) {
            Text(value.displayDigits).font(.wNum(16, .medium)).monospacedDigit().foregroundStyle(.wText2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// An outlined caps pill for an action (WHOOP's CREATE EXPORT / LOGOUT shape).
struct WOutlinedPill: View {
    let title: String
    var color: Color = Palette.textPrimary
    let action: () -> Void
    var body: some View {
        Button(action: action) { WPillLabel(title: title, color: color) }
            .buttonStyle(.plain)
    }
}

/// The outlined pill's look, for links and share buttons.
struct WPillLabel: View {
    let title: String
    var color: Color = Palette.textPrimary
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Text(tr(title)).homeCaps(13, color: color).multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .overlay(Capsule().stroke(color.opacity(0.8), lineWidth: 1.5))
            .contentShape(Capsule())
            .opacity(enabled ? 1 : 0.4)
    }
}

/// Side-by-side caps choices in filled boxes, the picked one outlined.
struct WChoiceChips<V: Hashable>: View {
    @Binding var selection: V
    let options: [(V, String)]
    var body: some View {
        HStack(spacing: 10) {
            ForEach(options.indices, id: \.self) { i in
                let (value, label) = options[i]
                Button { selection = value } label: {
                    Text(tr(label)).homeCaps(12).multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(wSettingsFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(selection == value ? Palette.recoveryHigh : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == value ? .isSelected : [])
            }
        }
    }
}
