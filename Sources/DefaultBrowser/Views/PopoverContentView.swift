import SwiftUI

/// Brand book §18.3, matching the popover layout used by Imperator AirDrop, EQ,
/// FreeGames and MenuBarFolders: 14pt glyph + app name header, divider, content,
/// divider, footer with Open at Login on the left and actions on the right.
struct PopoverContentView: View {
    @Environment(BrowserStore.self) private var store
    @Environment(PanelState.self) private var panelState

    /// Runs once a switch is accepted so the popover can close itself.
    let onSwitched: () -> Void

    /// Tells the window the content changed height, so an open panel re-measures.
    let onLayoutChanged: () -> Void

    /// The update checker's status, read here so a change redraws the band. A
    /// closure so the layout probe can render the panel in any status.
    var updateStatus: () -> UpdateChecker.Status = { UpdateChecker.shared.status }

    // The popover is sized from these constants rather than from SwiftUI's own
    // measurement, the same way MenuBarFolders sizes its grid popover.
    static let panelWidth: CGFloat = 340
    static let headerHeight: CGFloat = 40
    /// The footer row held to 16pt (brand book 7.2) plus the 12pt of padding above
    /// and below it, which is what every Imperator footer measures.
    /// `tools/verify-panel-layout.mjs` renders this footer next to the brandbook's
    /// own and fails if the two heights differ, or if this constant is wrong.
    static let footerHeight: CGFloat = 40
    /// The list's inset from the panel edge. With the row's own padding (8 at the
    /// sides, 6 above and below the 20pt icon) a row's content lands at 16pt from
    /// the panel edge and 12pt from the dividers, the same as every other band.
    static let listInsetH: CGFloat = 8
    static let listInsetV: CGFloat = 6
    /// 4pt between rows, the same in every reorderable list (proposal, 2026-12-19).
    static let rowSpacing: CGFloat = 4
    static let maxListHeight: CGFloat = 380
    /// The empty state draws a 36pt glyph plus one line of text where the list would be.
    static let emptyStateHeight: CGFloat = 110
    /// Two lines of caption text plus padding.
    static let errorBannerHeight: CGFloat = 52

    /// The rows laid end to end with their gaps and the padding around them,
    /// before the cap. The list positions its rows by hand inside a container of
    /// exactly this height.
    static func listContentHeight(browserCount: Int) -> CGFloat {
        guard browserCount > 0 else { return 0 }
        let rows = CGFloat(browserCount) * BrowserRow.height
        let gaps = CGFloat(browserCount - 1) * rowSpacing
        return rows + gaps + listInsetV * 2
    }

    static func listHeight(browserCount: Int) -> CGFloat {
        guard browserCount > 0 else { return emptyStateHeight }
        return min(listContentHeight(browserCount: browserCount), maxListHeight)
    }

    static func totalHeight(browserCount: Int, hasError: Bool, updatesExpanded: Bool) -> CGFloat {
        let error = hasError ? errorBannerHeight + 1 : 0
        let updates = 1 + (updatesExpanded ? UpdatesBand.expandedHeight : UpdatesBand.collapsedHeight)
        return headerHeight + 1 + listHeight(browserCount: browserCount) + error + updates + 1 + footerHeight
    }

    /// What decides the window's height, so a change in any of it re-measures.
    private struct LayoutKey: Equatable {
        let browserCount: Int
        let hasError: Bool
        let updatesExpanded: Bool
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            Divider()
            UpdatesBand(status: updateStatus(), onLayoutChanged: onLayoutChanged)
            Divider()
            PanelFooter()
        }
        .frame(width: Self.panelWidth)
        .background(Color.black.opacity(0.15))
        .onChange(of: LayoutKey(
            browserCount: store.browsers.count,
            hasError: store.errorMessage != nil,
            updatesExpanded: panelState.updatesExpanded
        )) { _, _ in
            onLayoutChanged()
        }
    }

    private var header: some View {
        HStack {
            // Brand book 9.1: the app's own glyph, 16pt, template rendered.
            Image(nsImage: GlobeIcon.statusBarImage(size: 16))
                .renderingMode(.template)
                .foregroundStyle(.white)
                .frame(width: 16, height: 16)
                // Brand book 9.1: the globe is drawn 0.5pt inside its 16pt image on each side (measured on a capture);
                // pulled out so it sits 16pt from the panel edge and 8pt from the
                // name as drawn.
                .padding(.horizontal, -0.5)
            Text("Imperator DefaultBrowser")
                .font(.headline)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var content: some View {
        if store.browsers.isEmpty {
            emptyState
        } else {
            browserList
        }

        if let errorMessage = store.errorMessage {
            Divider()
            errorBanner(errorMessage)
        }
    }

    /// Brand book 7.14 and 7.18: a ScrollView of rows positioned by hand, so they
    /// can be lifted and slid. Not a `List`, and not a `LazyVStack`, which would
    /// lay the rows out where a drag cannot move them.
    private var browserList: some View {
        BrowserList(onSwitched: onSwitched)
            .frame(height: Self.listHeight(browserCount: store.browsers.count))
            .disabled(store.isSwitching)
            .opacity(store.isSwitching ? 0.5 : 1.0)
            .animation(.easeInOut(duration: 0.2), value: store.isSwitching)
    }

    /// Brand book §7.11.
    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(nsImage: GlobeIcon.statusBarImage(size: 36))
                .renderingMode(.template)
                .frame(width: 36, height: 36)
                .foregroundStyle(.tertiary)
            Text("No browsers found")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.emptyStateHeight)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle")
                .font(.caption)
            Text(message)
                .font(.caption)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: { store.errorMessage = nil }) {
                Image(systemName: "xmark")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
            .help("Dismiss")
        }
        .foregroundStyle(AppColors.error)
        .padding(.horizontal, 16)
        .frame(height: Self.errorBannerHeight)
    }
}

/// Brand book 9.2: Open at Login on the left, the actions on the right, 16pt
/// across and 12pt above and below. Its own view so the layout gate can render it
/// alone and compare it with the brandbook's footer.
///
/// No Settings button: this app has no settings window. The browser order is
/// reordered in the panel and the update check lives in the UPDATES band, which is
/// where brand book 7.4 puts it for an app without one.
struct PanelFooter: View {
    var body: some View {
        HStack {
            LaunchAtLoginToggle()
            Spacer()
            Button(action: { AboutPanel.show() }) {
                Text("About")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
            .help("About Imperator DefaultBrowser")
            Button(action: { NSApp.terminate(nil) }) {
                Text("Quit")
                    .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
