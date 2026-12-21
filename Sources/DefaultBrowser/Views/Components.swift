import SwiftUI
import ServiceManagement

/// Brand book §7.1: a button has no hover state. Full opacity at all times; the
/// only feedback is 0.7 while the mouse button is held down.
struct PressedButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1.0) : 0.4)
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
/// - **The footer**, where a label sits beside it: no bleed, scaled from its
///   leading edge so the drawing starts where the box does and the HStack's 8pt is
///   the gap as drawn (from its centre it was 18.5pt), and the row is held to 16pt
///   by `LaunchAtLoginToggle` (brand book 7.2), which makes every Imperator footer
///   40pt tall (16 + the 12pt padding twice).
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
    /// Where the scaled drawing sits in the layout box: the centre for a row, which
    /// bleeds, the leading edge beside a label (the footer).
    var anchor: UnitPoint = .center

    /// The control's claimed size under the shipped sdk 27 stamp.
    static let unscaled = CGSize(width: 54, height: 24)
    static let scale: CGFloat = 0.55
    static let sideBearing: CGFloat = (unscaled.width - unscaled.width * scale) / 2
    static let verticalBearing: CGFloat = (unscaled.height - unscaled.height * scale) / 2

    var body: some View {
        Toggle(label, isOn: $isOn)
            .toggleStyle(.switch)
            .scaleEffect(Self.scale, anchor: anchor)
            .tint(tint)
            .labelsHidden()
            .padding(.trailing, bleed ? -Self.sideBearing : 0)
            .padding(.vertical, bleed ? -Self.verticalBearing : 0)
    }
}

/// Brand book §7.2: the login item behind the Open at Login switch, one shared value.
@MainActor
@Observable
final class LaunchAtLogin {
    static let shared = LaunchAtLogin()

    private(set) var isEnabled = SMAppService.mainApp.status == .enabled
    @ObservationIgnored private var observer: NSObjectProtocol?
    /// Each read takes a ticket, and only the newest may write: a read started before a
    /// click could otherwise land after it and turn the switch back.
    @ObservationIgnored private var generation = 0

    /// One observer for the whole app: each switch used to refresh on every activation.
    private init() {
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// Asks the login items service off the main thread; the answer lands on main.
    func refresh() {
        generation += 1
        let ticket = generation
        Task {
            let enabled = await Self.readStatus()
            guard ticket == generation, isEnabled != enabled else { return }
            isEnabled = enabled
        }
    }

    @concurrent
    nonisolated private static func readStatus() async -> Bool {
        return SMAppService.mainApp.status == .enabled
    }

    /// The click, and the only path that writes.
    func set(_ enabled: Bool) {
        isEnabled = enabled   // the switch follows the click at once
        let service = SMAppService.mainApp
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {}
        // A login item switched off in System Settings needs the user's approval there.
        if enabled, service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        refresh()   // what macOS did, not what was asked
    }
}

/// Brand book §7.2. Sits on the left of every popover footer.
struct LaunchAtLoginToggle: View {
    private let login = LaunchAtLogin.shared

    var body: some View {
        let isOn = login.isEnabled
        // Brand book 7.2: 8pt from the label to the drawn switch. Scaled from its
        // centre, the switch left 12pt of its 54pt layout box empty on the
        // label's side and drew the gap at 19pt.
        HStack(spacing: 8) {
            Text("Open at Login")
                .font(.caption)
            // A binding with an action, never onChange: the click is the only write.
            BrandSwitch(label: "Open at Login", isOn: Binding(get: { isOn }, set: { login.set($0) }), bleed: false, anchor: .leading)
        }
        // Brand book 7.2: the switch keeps a 24pt layout height; the row is held to
        // 16pt so the footer has the same 12pt gaps as every other band.
        .frame(height: 16)
        // Login Items can change in System Settings: read macOS again whenever it shows.
        .onAppear { login.refresh() }
    }
}
