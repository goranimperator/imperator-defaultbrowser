import SwiftUI

/// One installed browser, one row.
///
/// The switch at the right is what marks the default browser. Brand book 7.5 has
/// two kinds of row: a row with tools at its right (rename, delete) marks the
/// active one with a radio mark at its left, as Imperator CRT Overlay's presets
/// do; a row with nothing at its right, like this one, carries the switch there.
/// No fill behind the active row and no hover fill.
struct BrowserRow: View {
    let browser: Browser
    let isDefault: Bool
    let action: () -> Void

    static let height: CGFloat = 32
    /// The transparent edge an app icon carries at 20pt, measured on Safari, Google
    /// Chrome and Firefox: 1 to 1.5pt per side. Pulling the icon's layout in by this
    /// much makes the visible gap on each side of it 8pt, like every other gap in
    /// the row (Goran, 2026-12-19). The icon is drawn at the same size.
    static let iconEdge: CGFloat = 1.5

    var body: some View {
        // 8pt between grip, icon and name, the one gap a row uses.
        HStack(spacing: 8) {
            // Brand book 7.18: the affordance for a row that can be dragged. The
            // drag itself is the list's gesture on the whole row, not on this.
            // The band label's grey, .secondary (Goran, 2026-12-19).
            DragGrip()
                .foregroundStyle(.secondary)
                .help("Drag to reorder")

            Image(nsImage: browser.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 20, height: 20)
                .padding(.horizontal, -Self.iconEdge)

            // Brand book §7.5: one weight whether the row is the default or not; the
            // switch is what marks the default.
            Text(browser.name)
                .font(.system(size: 13))
                .foregroundStyle(Color.primary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 8)

            indicator
        }
        .padding(.horizontal, 8)
        .frame(height: Self.height)
        .expandTapTarget()
        .onTapGesture(perform: action)
        .help(isDefault ? "\(browser.name) is the default browser" : "Make \(browser.name) the default browser")
    }

    /// Brand book §7.2: the system switch, the same control the footer and the
    /// Settings rows use, not a drawn lookalike.
    ///
    /// It never takes a click of its own here. The row is the control, which
    /// rules out the one gesture a live toggle would invite and the system
    /// cannot honour: switching the default browser off. macOS always has one.
    private var indicator: some View {
        BrandSwitch(label: browser.name, isOn: .constant(isDefault))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
