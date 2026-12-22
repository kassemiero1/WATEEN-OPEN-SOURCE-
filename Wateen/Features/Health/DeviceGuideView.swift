import SwiftUI

// MARK: - Device & battery guide (WHOOP SCR-30, WHOOP-100…104)
//
// Plain explainer: check the battery, your charger type, charging, and charging tips.
// The band is the WHOOP 5.0 Wateen pairs with, so its lights work the same way.

struct DeviceGuideView: View {
    private static let blue = Color(hex: 0x5AA9E6)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                section("Check the battery level", symbol: "hand.tap") {
                    para("Double tap the top of your band to show the current battery level. Wateen also shows it on Device settings each time the band syncs.")
                    swatches([(Palette.recoveryHigh, "High battery: 50% to 100%"), (Palette.caution, "Medium battery: 20% to 50%"), (Palette.recoveryLow, "Low battery: less than 20%")])
                }
                section("Confirm your charger type", symbol: "battery.100.bolt") {
                    Text("Wireless battery pack").font(.w(17, .semibold)).foregroundStyle(.wText)
                    para("A charger you fill up separately, then slide onto the band to charge it on your wrist.")
                    para("Double tap the top of the pack to show its battery level.")
                    swatches([(Palette.recoveryHigh, "High battery: 90% to 100%"), (Palette.caution, "Medium battery: 25% to 90%"), (Palette.recoveryLow, "Low battery: less than 25%")])
                    Divider().overlay(.wSeparator).padding(.vertical, 8)
                    Text("Basic charger").font(.w(17, .semibold)).foregroundStyle(.wText)
                    para("A wired charger with a USB-C cable. It stays plugged in while it charges the band.")
                }
                section("Charge your band", symbol: "bolt.fill") {
                    para("Slide the charger onto the top of the band. Double tap the charger to show the status.")
                    swatches([(Palette.textPrimary, "Pulsing: charging"), (Palette.recoveryHigh, "Solid: fully charged")])
                    para("Keep Wateen open in the background while you charge, so data recorded meanwhile still syncs.")
                }
                section("Helpful charging tips", symbol: "lightbulb") {
                    tip("drop", "Waterproof charging", "The wireless pack is waterproof, so you can charge in the shower or while swimming, up to 1 metre deep.")
                    tip("figure.walk", "Charge on the go", "Charging on your wrist keeps heart rate and sleep recording without a gap.")
                    tip("battery.75", "Long-lasting power", "Keep the pack charged: it holds enough for several full band charges.")
                    tip("cable.connector", "Wired for convenience", "The basic charger's built-in cable is quick and easy. Use it somewhere dry.")
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 40)
        }
        .whoopPage()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { Text("Device & battery").homeCaps(15) } }
    }

    private func section<C: View>(_ title: String, symbol: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: symbol).font(.w(40, .light)).foregroundStyle(Self.blue)
                .frame(maxWidth: .infinity).padding(.vertical, 18)
                .background(WCardFill(), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            Text(tr(title)).font(.w(26, .medium)).foregroundStyle(.wText)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.top, 34)
    }

    private func para(_ text: String) -> some View {
        Text(tr(text)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
    }

    private func swatches(_ rows: [(Color, String)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(rows.indices, id: \.self) { i in
                HStack(spacing: 12) {
                    RoundedRectangle(cornerRadius: 3).fill(rows[i].0).frame(width: 16, height: 10).accessibilityHidden(true)
                    Text(tr(rows[i].1)).font(.w(16)).foregroundStyle(.wText)
                }
            }
        }
    }

    private func tip(_ symbol: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol).font(.w(22, .light)).foregroundStyle(Self.blue).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr(title)).font(.w(17, .semibold)).foregroundStyle(.wText)
                Text(tr(body)).font(.w(15)).foregroundStyle(.wBody).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(.top, 4)
    }
}
