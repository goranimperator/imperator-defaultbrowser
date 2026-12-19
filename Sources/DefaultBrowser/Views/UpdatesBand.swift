import SwiftUI

/// Brand book 7.4's UPDATES accordion, the last band of the panel body, above the
/// footer. An app with no settings window puts the update checker's two rows here
/// and nowhere else; this app has none.
///
/// Collapsed until an update appears: the version number and the daily-check
/// switch are not what the user opened the panel for. It opens itself the first
/// time an update turns up, and that is not optional. The row here is the only
/// place an available update shows once notification permission has been denied,
/// and a collapsed accordion would break that promise silently.
///
/// No animation, chevron included. The panel resizes its window instantly, so an
/// animated reveal leaves the window at its full height while the rows are still
/// fading in: the panel stands open around an empty gap. This is the one place
/// brand book 7.4's 0.2s rotation does not apply.
struct UpdatesBand: View {
    @Environment(PanelState.self) private var panelState
    @AppStorage(UpdateChecker.enabledKey) private var checkForUpdates: Bool = true

    /// Passed in rather than read here, so a probe can render any status. The
    /// panel reads it from the checker, which is `@Observable`, so a change in it
    /// still redraws.
    let status: UpdateChecker.Status
    let onLayoutChanged: () -> Void

    /// Rigid heights, because the panel window is sized from them. Measured off
    /// the laid-out band by `--measure-panel`, and re-checked against it by
    /// `tools/verify-panel-layout.mjs`, which fails when either is wrong.
    static let collapsedHeight: CGFloat = 38
    static let expandedHeight: CGFloat = 85

    /// Brand book 4.1 and 7.4: 12pt from the divider to the label, 12 from the
    /// label to the first row, 12 from the last row to the divider.
    private static let labelTop: CGFloat = 12
    private static let labelToRows: CGFloat = 12
    private static let rowsToDivider: CGFloat = 12

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                panelState.updatesExpanded.toggle()
                onLayoutChanged()
            } label: {
                HStack {
                    Text("Updates".uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        // Always .secondary, as brandbook 7.4 now requires. Brand red measures
                        // about 1.7:1 on this surface, far under the 4.5:1 small text needs, and
                        // the panel already says it twice, by opening itself and by the status
                        // line.
                        .foregroundStyle(Color.secondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(panelState.updatesExpanded ? 90 : 0))
                }
                // The whole header row is the button, not just its label and
                // chevron: a plain button is only as wide as what it draws.
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(panelState.updatesExpanded ? "expanded" : "collapsed")
            .padding(.horizontal, 16)
            .padding(.top, Self.labelTop)
            // Brand book 7.4 gives the spacing around an open accordion. A closed
            // one has nothing below its label, and the footer divider would sit
            // flush against the text, so it takes the same space as above it.
            .padding(.bottom, panelState.updatesExpanded ? 0 : Self.labelTop)

            if panelState.updatesExpanded {
                updateRows
                    .padding(.top, Self.labelToRows)
                    .padding(.bottom, Self.rowsToDivider)
            }
        }
        .onChange(of: status) { _, status in
            if case .available = status, !panelState.autoExpanded {
                panelState.autoExpanded = true
                panelState.updatesExpanded = true
            }
            onLayoutChanged()
        }
    }

    /// The two rows UPDATE-CHECKER.md specifies: the label with the switch, then
    /// the status line with Check Now.
    private var updateRows: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text("Check for updates")
                    .font(.caption)
                Spacer()
                // The shared switch, drawn onto the trailing margin. The recipe
                // reaches the same place with `scaleEffect(_, anchor: .trailing)`.
                BrandSwitch(label: "Check for updates", isOn: $checkForUpdates)
                    .onChange(of: checkForUpdates) { _, on in
                        if on { UpdateChecker.shared.checkIfDue() }
                    }
            }
            // Brand book 7.2: every row with a switch is 16pt tall.
            .frame(height: 16)
            HStack(spacing: 8) {
                Text(statusText)
                    .font(.caption)
                    // Not brand red, which the CRT Overlay panel measured at about
                    // 1.7:1 on this surface, far under the 4.5:1 small text needs.
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                if case .available(let release) = status {
                    Button(action: { UpdateChecker.open(release.page) }) {
                        Text("Download").font(.caption)
                    }
                    .buttonStyle(PressedButtonStyle())
                }
                Button(action: { Task { await UpdateChecker.shared.check() } }) {
                    Text("Check Now").font(.caption)
                }
                .buttonStyle(PressedButtonStyle())
                .disabled(status == .checking)
            }
        }
        .padding(.horizontal, 16)
    }

    /// A 340pt row has no room to name both versions, so the panel drops the
    /// "you have" half that a settings window would carry.
    private var statusText: String {
        let current = UpdateChecker.currentVersion
        switch status {
        case .idle: return "Version \(current)"
        case .checking: return "Checking\u{2026}"
        case .upToDate: return "Up to date, version \(current)"
        case .failed: return "Could not reach GitHub"
        case .available(let release): return "Version \(release.version) is available"
        }
    }
}
