import SwiftUI
import ServiceManagement

/// Brand book §7.1.
struct HoverButton<Label: View>: View {
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    @State private var isHovered = false

    var body: some View {
        Button(action: action) { label() }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .opacity(isHovered ? 1.0 : 0.45)
            .animation(.easeInOut(duration: 0.2), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

/// Brand book §7.2. The app's switch, drawn once so a row and the footer cannot
/// drift apart.
///
/// The macOS 27 switch claims 54x24pt in layout and `scaleEffect` shrinks only the
/// drawing, so a 0.55 switch paints 29.7x13.2pt in the middle of that box and
/// leaves 12.15pt empty on each side and 5.4pt above and below. Where that matters
/// depends on what sits beside it:
///
/// - **A row**, where the switch is the last thing: `bleed` pulls the layout box
///   back by exactly the empty margin, so the drawn edge lands on the row's
///   padding instead of 12pt inside it, and the row is as tall as its content.
/// - **The footer**, where a label sits beside it: no bleed. The footer keeps the
///   full 24pt box, which is what makes every Imperator footer 44pt tall
///   (24 + the 10pt padding twice) and puts the label about 18pt from the
///   switch. Bleeding here once shrank this app's footer to 35pt, tighter than
///   every sibling's.
///
/// Padding rather than a fixed `.frame`: negative padding moves the layout box
/// and leaves the view, and what it answers a click on, alone. A frame would clip
/// the hit area. This is the shape Imperator MenuBarFolders ships.
///
/// Measure geometry on a binary built by `make build`, never a plain
/// `swift build` one. AppKit picks a control's generation from the sdk field in
/// LC_BUILD_VERSION, and the same Toggle is 42x25 under an sdk 14.0 stamp and
/// 54x24 under the sdk 27.2 the Makefile stamps.
struct BrandSwitch: View {
    /// The switch's accessible name. `labelsHidden()` keeps it off screen but
    /// leaves it on the control: an unnamed switch is just "switch" to VoiceOver.
    let label: String
    @Binding var isOn: Bool
    /// Pull the drawn switch onto the trailing margin and down to its own height.
    var bleed = true
    /// Track color when on. Brand red by default; the updates switch passes a neutral.
    var tint: Color = AppColors.brand

    /// The control's claimed size under the shipped sdk 27 stamp.
    static let unscaled = CGSize(width: 54, height: 24)
    static let scale: CGFloat = 0.55
    static let sideBearing: CGFloat = (unscaled.width - unscaled.width * scale) / 2
    static let verticalBearing: CGFloat = (unscaled.height - unscaled.height * scale) / 2

    var body: some View {
        Toggle(label, isOn: $isOn)
            .toggleStyle(.switch)
            .scaleEffect(Self.scale)
            .tint(tint)
            .labelsHidden()
            .padding(.trailing, bleed ? -Self.sideBearing : 0)
            .padding(.vertical, bleed ? -Self.verticalBearing : 0)
    }
}

/// Brand book §7.2. Sits on the left of every popover footer.
struct LaunchAtLoginToggle: View {
    @State private var isEnabled = SMAppService.mainApp.status == .enabled
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Text("Open at Login")
                .font(.caption)
            BrandSwitch(label: "Open at Login", isOn: $isEnabled, bleed: false)
                .onChange(of: isEnabled) { _, newValue in
                    do {
                        if newValue { try SMAppService.mainApp.register() }
                        else { try SMAppService.mainApp.unregister() }
                    } catch {
                        isEnabled = SMAppService.mainApp.status == .enabled
                    }
                }
        }
        .opacity(isHovered ? 1.0 : 0.45)
        .animation(.easeInOut(duration: 0.2), value: isHovered)
        .onHover { isHovered = $0 }
    }
}
