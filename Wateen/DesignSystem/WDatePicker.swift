import SwiftUI
import UIKit

/// A compact date picker that always shows the Gregorian calendar, in the
/// digits chosen in Settings. SwiftUI's DatePicker passes the app locale to its label but its
/// calendar popover falls back to the device calendar, which is Hijri on many
/// Saudi phones set to Arabic.
struct WDatePicker: View {
    let title: LocalizedStringKey
    @Binding var selection: Date
    var maximum: Date? = nil
    var mode: UIDatePicker.Mode = .date
    @Environment(\.locale) private var locale

    init(_ title: LocalizedStringKey, selection: Binding<Date>, maximum: Date? = nil, mode: UIDatePicker.Mode = .date) {
        self.title = title
        self._selection = selection
        self.maximum = maximum
        self.mode = mode
    }

    var body: some View {
        LabeledContent {
            Picker(selection: $selection, maximum: maximum, mode: mode, locale: locale)
                .fixedSize()
        } label: {
            Text(title)
        }
    }

    private struct Picker: UIViewRepresentable {
        @Binding var selection: Date
        let maximum: Date?
        let mode: UIDatePicker.Mode
        let locale: Locale

        func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

        func makeUIView(context: Context) -> UIDatePicker {
            let p = UIDatePicker()
            p.preferredDatePickerStyle = .compact
            p.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
            p.setContentHuggingPriority(.required, for: .horizontal)
            p.setContentCompressionResistancePriority(.required, for: .horizontal)
            return p
        }

        func updateUIView(_ p: UIDatePicker, context: Context) {
            context.coordinator.selection = $selection
            var cal = Calendar(identifier: .gregorian)
            cal.locale = locale
            cal.timeZone = .current
            if p.locale != locale { p.locale = locale }
            if p.calendar != cal { p.calendar = cal }
            if p.datePickerMode != mode { p.datePickerMode = mode }
            if p.maximumDate != maximum { p.maximumDate = maximum }
            if p.date != selection { p.setDate(selection, animated: false) }
        }

        func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIDatePicker, context: Context) -> CGSize? {
            uiView.sizeThatFits(UIView.layoutFittingCompressedSize)
        }

        final class Coordinator: NSObject {
            var selection: Binding<Date>
            init(selection: Binding<Date>) { self.selection = selection }
            @objc func changed(_ p: UIDatePicker) { selection.wrappedValue = p.date }
        }
    }
}
