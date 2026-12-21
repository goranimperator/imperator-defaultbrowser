import AppKit
import SwiftUI

/// Headless geometry readout for `--measure-row`, behind `tools/verify-row-layout.mjs`.
///
/// The popover's row geometry used to be checked by eye and written into a
/// manual gate. That missed a real defect for several releases: `scaleEffect`
/// scales what a switch draws but not the box it occupies, so a 0.55 switch
/// kept a full 54x24pt layout box and sat 12.15pt short of the row's trailing
/// padding. Nothing in the source said 12.15, and a screenshot of a translucent
/// menu bar panel is an awkward thing to measure, so it survived review.
///
/// This renders the real `BrowserRow` through `NSHostingView` and reports where
/// the switch actually lands, which makes that class of defect a number a gate
/// can assert on.
///
/// Run it from the bundled binary, not from `.build/release`. AppKit draws the
/// control generation named by the sdk field in LC_BUILD_VERSION, which only
/// `make build` stamps correctly, and the switch is a different size under each:
/// 42x25 at sdk 14.0, 54x24 at sdk 27.2. Measuring the unstamped binary once
/// produced a confident, wrong answer that moved the switch 3.3pt.
@MainActor
enum LayoutProbe {
    /// Row width inside the popover: 340pt panel less the list's 8pt side inset.
    private static let rowWidth = 340 - PopoverContentView.listInsetH * 2

    static func measureRow() -> Int32 {
        let browser = Browser(
            bundleID: "com.example.Probe",
            name: "Probe Browser",
            url: URL(filePath: "/Applications/Probe.app", directoryHint: .checkFileSystem)
        )

        let row = BrowserRow(browser: browser, isDefault: true, action: {})
            .frame(width: rowWidth)

        let host = NSHostingView(rootView: row)
        host.frame = NSRect(x: 0, y: 0, width: rowWidth, height: BrowserRow.height)
        host.layoutSubtreeIfNeeded()

        guard let control = firstSwitch(in: host) else {
            print("no NSSwitch found in the rendered row")
            return 1
        }

        // The switch is drawn scaled, so its own bounds are the unscaled control.
        // What matters is the rectangle it occupies on screen, which is what
        // converting through the host view gives.
        let drawn = control.convert(control.bounds, to: host)

        print("switch bounds (unscaled control): \(fmt(control.bounds.width)) x \(fmt(control.bounds.height))")
        if let parent = control.superview {
            let box = parent.convert(parent.bounds, to: host)
            print("switch layout box: x=\(fmt(box.minX)) w=\(fmt(box.width))")
        }
        print("row width: \(fmt(host.frame.width))")
        print("row height: \(fmt(host.frame.height))")
        print("switch frame: x=\(fmt(drawn.minX)) y=\(fmt(drawn.minY)) w=\(fmt(drawn.width)) h=\(fmt(drawn.height))")
        print("trailing gap: \(fmt(host.frame.width - drawn.maxX))")
        print("leading gap: \(fmt(drawn.minX))")
        // Every gap in the row as drawn: the painted runs from left to right (grip,
        // icon, name, switch), so the spacing can be read off the real rendering.
        print("painted runs: \(paintedRuns(host: host).map { "\(fmt($0.lowerBound))-\(fmt($0.upperBound))" }.joined(separator: " "))")
        // The default row must not be marked with a fill any more: the switch
        // is the only thing that says which browser holds the role. Rendered
        // rather than grepped, because "no background modifier in the source"
        // and "nothing painted behind the row" are different claims.
        let defaultAlpha = backgroundAlpha(isDefault: true, browser: browser)
        let plainAlpha = backgroundAlpha(isDefault: false, browser: browser)
        print("row fill alpha, default row: \(fmt(defaultAlpha))")
        print("row fill alpha, other row: \(fmt(plainAlpha))")

        print("MEASURE_ROW_OK")
        return 0
    }

    /// Heights of the whole panel and of its footer, for `--measure-panel`.
    ///
    /// Two comparisons, both against something the app does not control:
    ///
    /// - Our footer against the brandbook's own, copied literally below from
    ///   sections 7.2, 9.2 and 18.3. "The footer looks wrong" is a claim about
    ///   every Imperator panel, so the reference is the template they all share
    ///   rather than a number typed into this app.
    /// - The panel height the app computes against the height SwiftUI actually
    ///   lays out. The panel is sized from constants, so a constant that drifts
    ///   from the layout opens the panel clipped or with a gap, and nothing else
    ///   would notice.
    static func measurePanel() -> Int32 {
        let width = PopoverContentView.panelWidth

        func fittingHeight<V: View>(_ view: V) -> CGFloat {
            let host = NSHostingView(rootView: view.frame(width: width))
            host.frame = NSRect(x: 0, y: 0, width: width, height: 1000)
            host.layoutSubtreeIfNeeded()
            return host.fittingSize.height
        }

        let ours = fittingHeight(PanelFooter())
        let reference = fittingHeight(BrandbookFooter())
        print("footer height: \(fmt(ours))")
        print("brandbook footer height: \(fmt(reference))")
        print("footerHeight constant: \(fmt(PopoverContentView.footerHeight))")

        // The whole panel, in every state that changes its height. Fixed browsers
        // rather than this machine's, so a 12-row list that scrolls is measured
        // here too, and the answer does not depend on what is installed.
        func browsers(_ count: Int) -> [Browser] {
            (0..<count).map {
                Browser(
                    bundleID: "com.example.probe\($0)",
                    name: "Probe Browser \($0)",
                    url: URL(filePath: "/Applications/Probe\($0).app", directoryHint: .checkFileSystem)
                )
            }
        }

        let sampleRelease = UpdateChecker.Release(
            version: "9.9.9",
            page: URL(string: "https://github.com/goranimperator/imperator-defaultbrowser/releases/tag/v9.9.9")!
        )
        let cases: [(count: Int, expanded: Bool, error: Bool, status: UpdateChecker.Status, name: String)] = [
            (1, false, false, .idle, "idle"), (1, true, false, .idle, "idle"),
            (3, false, false, .idle, "idle"), (3, true, false, .idle, "idle"),
            (3, false, true, .idle, "idle"), (3, true, true, .idle, "idle"),
            (9, false, false, .idle, "idle"), (9, true, false, .idle, "idle"),
            (12, false, false, .idle, "idle"), (12, true, true, .idle, "idle"),
            (3, true, false, .available(sampleRelease), "available"),
            (3, false, false, .available(sampleRelease), "available"),
            (3, true, false, .checking, "checking"),
            (3, true, false, .failed, "failed"),
        ]

        for c in cases {
            let store = BrowserStore(browsers: browsers(c.count))
            if c.error { store.errorMessage = "Could not switch to Probe Browser 0: probe." }
            let state = PanelState()
            state.updatesExpanded = c.expanded
            let view = PopoverContentView(onSwitched: {}, onLayoutChanged: {}, updateStatus: { c.status })
                .environment(store)
                .environment(state)
            let computed = PopoverContentView.totalHeight(
                browserCount: c.count, hasError: c.error, updatesExpanded: c.expanded
            )
            let laid = fittingHeight(view)
            print(
                "panel case browsers=\(c.count) expanded=\(c.expanded ? 1 : 0) error=\(c.error ? 1 : 0) " +
                "status=\(c.name) computed=\(fmt(computed)) laid=\(fmt(laid))"
            )
        }

        print("MEASURE_PANEL_OK")
        return 0
    }

    /// Alpha painted behind the row, sampled at the vertical middle of the left
    /// padding: inside the row's frame, left of the icon, so only a background
    /// can put anything there. A rounded rectangle fill covers this point; its
    /// 6pt corner radius only cuts the corners.
    private static func backgroundAlpha(isDefault: Bool, browser: Browser) -> CGFloat {
        let row = BrowserRow(browser: browser, isDefault: isDefault, action: {})
            .frame(width: rowWidth)
        let host = NSHostingView(rootView: row)
        host.frame = NSRect(x: 0, y: 0, width: rowWidth, height: BrowserRow.height)
        host.layoutSubtreeIfNeeded()

        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return -1 }
        // Transparent to start with, so anything non-zero was painted by the row.
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)

        let x = Int(4 * (rep.pixelsWide / Int(host.bounds.width.rounded())))
        let y = rep.pixelsHigh / 2
        return rep.colorAt(x: x, y: y)?.alphaComponent ?? -1
    }

    /// `Toggle(.switch)` is an `NSSwitch` under SwiftUI, so the tree walk finds
    /// the real control rather than a SwiftUI shape that happens to look like one.
    private static func firstSwitch(in view: NSView) -> NSView? {
        if view is NSSwitch { return view }
        for subview in view.subviews {
            if let found = firstSwitch(in: subview) { return found }
        }
        return nil
    }

    /// Runs of painted columns in the rendered row, in points from its leading
    /// edge, merged across gaps narrower than 1.5pt (inside a glyph, between the
    /// letters of a word), so each run is one part of the row.
    private static func paintedRuns(host: NSView) -> [ClosedRange<CGFloat>] {
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return [] }
        rep.size = host.bounds.size
        host.cacheDisplay(in: host.bounds, to: rep)
        let scale = CGFloat(rep.pixelsWide) / host.bounds.width
        var runs: [ClosedRange<CGFloat>] = []
        var start: Int?
        var last = -1
        for x in 0..<rep.pixelsWide {
            var painted = false
            for y in 0..<rep.pixelsHigh where (rep.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.1 {
                painted = true
                break
            }
            guard painted else { continue }
            if start != nil, CGFloat(x - last) / scale <= 1.5 {
                last = x
            } else {
                if let s = start { runs.append(CGFloat(s) / scale...CGFloat(last + 1) / scale) }
                start = x
                last = x
            }
        }
        if let s = start { runs.append(CGFloat(s) / scale...CGFloat(last + 1) / scale) }
        return runs
    }

    private static func fmt(_ value: CGFloat) -> String {
        String(format: "%.2f", Double(value))
    }
}

/// The brandbook's footer, copied literally: `LaunchAtLoginToggle` from section
/// 7.2 with its unframed `Toggle`, in the `HStack` and padding of sections 9.2 and
/// 18.3. Not shared with the app on purpose: the point is to compare against the
/// template, not against our own code. Nothing in here is ours to restyle.
private struct BrandbookLaunchAtLoginToggle: View {
    @State private var isEnabled = false

    var body: some View {
        HStack(spacing: 8) {
            Text("Open at Login")
                .font(.caption)
            Toggle("Open at Login", isOn: $isEnabled)
                .toggleStyle(.switch)
                .scaleEffect(0.55, anchor: .leading)   // drawn from the label's side (7.2)
                .tint(AppColors.brand)
                .labelsHidden()
        }
        .frame(height: 16)   // the switch keeps a 24pt layout height (7.2)
    }
}

private struct BrandbookFooter: View {
    var body: some View {
        HStack {
            BrandbookLaunchAtLoginToggle()
            Spacer()
            Button(action: {}) {
                HStack(spacing: 4) {
                    Image(systemName: "gear")
                    Text("Settings")
                }
                .font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
            Button(action: {}) {
                Text("Quit").font(.caption)
            }
            .buttonStyle(PressedButtonStyle())
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}
