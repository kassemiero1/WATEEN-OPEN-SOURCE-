import SwiftUI

/// A time-of-day control that looks like the compact DatePicker but always
/// shows the chosen digits and the app's own language (iOS's picker can fall
/// back to Arabic-Indic digits). Tapping opens hour, minute and AM/PM wheels.
struct TimeField: View {
    let title: LocalizedStringKey
    /// Minutes after midnight.
    @Binding var minutes: Int
    var labelsHidden = false
    @State private var editing = false

    var body: some View {
        HStack {
            if !labelsHidden { Text(title); Spacer() }
            Button { editing = true } label: {
                Text(Fmt.time(minutesOfDay: minutes))
                    .monospacedDigit()
                    .foregroundStyle(.wText)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(.wRaised, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(title))
            .accessibilityValue(Fmt.time(minutesOfDay: minutes))
        }
        .sheet(isPresented: $editing) {
            TimeWheels(title: title, minutes: $minutes)
                .presentationDetents([.height(320)])
        }
    }
}

/// Hour (1-12), minute and AM/PM (ص / م) wheels in the chosen digits.
struct TimeWheelPicker: View {
    @Binding var minutes: Int

    private var hour12: Binding<Int> {
        Binding { let h = (minutes / 60) % 12; return h == 0 ? 12 : h }
        set: { h in minutes = ((h % 12) + (pm.wrappedValue ? 12 : 0)) * 60 + minutes % 60 }
    }
    private var minute: Binding<Int> {
        Binding { minutes % 60 } set: { minutes = (minutes / 60) * 60 + $0 }
    }
    private var pm: Binding<Bool> {
        Binding { minutes >= 12 * 60 } set: { isPM in
            let h = (minutes / 60) % 12
            minutes = (h + (isPM ? 12 : 0)) * 60 + minutes % 60
        }
    }

    var body: some View {
            HStack(spacing: 0) {
                Picker("", selection: hour12) {
                    ForEach(1...12, id: \.self) { Text(verbatim: "\($0)".displayDigits).tag($0) }
                }
                Picker("", selection: minute) {
                    ForEach(0..<60, id: \.self) { Text(verbatim: String(format: "%02d", $0).displayDigits).tag($0) }
                }
                Picker("", selection: pm) {
                    Text(tr("AM")).tag(false)
                    Text(tr("PM")).tag(true)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            // Hour, minute, AM/PM read left to right in both languages, like a clock.
            .environment(\.layoutDirection, .leftToRight)
    }
}

private struct TimeWheels: View {
    let title: LocalizedStringKey
    @Binding var minutes: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TimeWheelPicker(minutes: $minutes)
            .padding(.horizontal)
            .navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(tr("Done")) { dismiss() } }
            }
        }
    }
}

extension TimeField {
    /// Binds to a Date (only its hour and minute are used and changed).
    init(_ title: LocalizedStringKey, date: Binding<Date>, labelsHidden: Bool = false) {
        self.title = title
        self.labelsHidden = labelsHidden
        self._minutes = Binding {
            let c = Fmt.calendar.dateComponents([.hour, .minute], from: date.wrappedValue)
            return (c.hour ?? 0) * 60 + (c.minute ?? 0)
        } set: { m in
            date.wrappedValue = Fmt.calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: date.wrappedValue) ?? date.wrappedValue
        }
    }
    init(_ title: LocalizedStringKey, minutes: Binding<Int>, labelsHidden: Bool = false) {
        self.title = title
        self._minutes = minutes
        self.labelsHidden = labelsHidden
    }
}
