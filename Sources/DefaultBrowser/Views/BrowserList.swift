import AppKit
import SwiftUI

/// The browser list in the panel: positioned rows, reordered by lifting one.
///
/// Brand book 7.18. The row you grab lifts and follows the pointer, and every
/// other row springs to its new slot while you hold it, so the drop only confirms
/// what is already on screen. A `List` with `.onMove`, or `onDrag`/`onDrop`, runs a
/// system drag session instead: a translucent snapshot follows the pointer and the
/// real rows sit still until the drop.
///
/// A click on a row still makes that browser the default. A drag must never do
/// that as well: lifting a row starts with a press on it, and a tap gesture can
/// still fire at the end of one. Taps are ignored from the moment a row lifts
/// until a moment after it drops, which is the difference between reordering the
/// list and changing the system's default browser.
struct BrowserList: View {
    @Environment(BrowserStore.self) private var store
    @Environment(PanelState.self) private var panelState

    /// Runs once a switch is accepted so the panel can close itself.
    let onSwitched: () -> Void

    /// Display order as bundle identifiers. Follows the store, except while a row
    /// is lifted, when it is the live order the other rows slide into.
    @State private var order: [String] = []
    @State private var lifted: LiftedRow?
    /// Taps before this moment are ignored. `.distantFuture` while a row is
    /// lifted, a short time after the drop so the tap that ends a drag is dropped.
    @State private var ignoreTapsUntil = Date.distantPast

    private struct LiftedRow {
        let id: String
        /// Pointer position in the list's coordinate space.
        var pointerY: CGFloat
        /// Pointer minus row centre when lifted, so the row stays where it was
        /// grabbed instead of jumping to centre under the pointer.
        let grab: CGFloat
        let startOrder: [String]
    }

    private static let space = "browserList"
    /// Brand book 7.18, the house settle for both rows and grids.
    private static let settle = Animation.spring(response: 0.32, dampingFraction: 0.8)

    private static let rowWidth = PopoverContentView.panelWidth - PopoverContentView.listPadding * 2
    private static let pitch = BrowserRow.height + PopoverContentView.rowSpacing
    private static let firstCenter = PopoverContentView.listPadding + BrowserRow.height / 2

    var body: some View {
        ScrollView {
            ZStack(alignment: .topLeading) {
                ForEach(orderedBrowsers) { browser in
                    row(browser)
                }
            }
            .frame(
                width: PopoverContentView.panelWidth,
                height: PopoverContentView.listContentHeight(browserCount: orderedBrowsers.count)
            )
            .coordinateSpace(name: Self.space)
            // The two things that used to live in the Settings window. Scanning
            // is gone, because the panel rescans every time it opens; this is the
            // way back to alphabetical.
            .contextMenu {
                Button("Reset Order") { store.resetOrder() }
                    .disabled(!store.hasCustomOrder)
            }
        }
        .onAppear { order = store.browsers.map(\.id) }
        .onChange(of: store.browsers.map(\.id)) { _, ids in
            // A rescan, a reset, or a committed reorder lands here. A lifted row
            // owns the order until it is dropped, so model updates wait.
            guard lifted == nil, ids != order else { return }
            withAnimation(Self.settle) { order = ids }
        }
        .onChange(of: panelState.openCount) { _, _ in
            // The panel closed under a lifted row. Put everything back.
            lifted = nil
            ignoreTapsUntil = .distantPast
            order = store.browsers.map(\.id)
        }
    }

    private func row(_ browser: Browser) -> some View {
        let isLifted = lifted?.id == browser.id
        return BrowserRow(
            browser: browser,
            isDefault: store.isDefault(browser)
        ) {
            guard Date() >= ignoreTapsUntil else { return }
            store.makeDefault(browser, onSuccess: onSwitched)
        }
        .frame(width: Self.rowWidth)
        .scaleEffect(isLifted ? 1.03 : 1)
        .shadow(
            color: .black.opacity(isLifted ? 0.45 : 0),
            radius: isLifted ? 12 : 0,
            y: isLifted ? 6 : 0
        )
        .position(x: PopoverContentView.panelWidth / 2, y: centerY(of: browser))
        .zIndex(isLifted ? 1 : 0)
        // Animates the lift and, on release, the glide into the slot. While held
        // the row tracks the pointer.
        .animation(Self.settle, value: isLifted)
        .simultaneousGesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .named(Self.space))
                .onChanged { drag(browser, $0) }
                .onEnded { _ in drop() }
        )
        .accessibilityAction(named: "Move Up") { move(browser, by: -1) }
        .accessibilityAction(named: "Move Down") { move(browser, by: 1) }
    }

    // MARK: - Layout

    /// The store's browsers in `order`. Anything the order has not seen yet, a
    /// browser installed since the panel opened, keeps its discovery position at
    /// the end rather than disappearing.
    private var orderedBrowsers: [Browser] {
        let byID = Dictionary(store.browsers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var result: [Browser] = []
        for id in order {
            if let browser = byID[id], seen.insert(id).inserted { result.append(browser) }
        }
        for browser in store.browsers where seen.insert(browser.id).inserted { result.append(browser) }
        return result
    }

    private func centerY(of browser: Browser) -> CGFloat {
        if let lifted, lifted.id == browser.id {
            return lifted.pointerY - lifted.grab
        }
        let index = order.firstIndex(of: browser.id) ?? order.count
        return Self.firstCenter + CGFloat(index) * Self.pitch
    }

    // MARK: - Reordering

    private func drag(_ browser: Browser, _ value: DragGesture.Value) {
        if lifted == nil {
            lifted = LiftedRow(
                id: browser.id,
                pointerY: value.startLocation.y,
                grab: value.startLocation.y - centerY(of: browser),
                startOrder: order
            )
            ignoreTapsUntil = .distantFuture
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        guard var current = lifted, current.id == browser.id else { return }
        current.pointerY = value.location.y
        lifted = current

        let slot = ReorderMath.slot(
            forRowCenter: current.pointerY - current.grab,
            firstCenter: Self.firstCenter,
            pitch: Self.pitch,
            count: order.count
        )
        let next = ReorderMath.moved(order, browser.id, to: slot)
        if next != order {
            withAnimation(Self.settle) { order = next }
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
        }
    }

    /// One write per drop, and only when the order actually changed. A drag across
    /// five slots saves once, not five times.
    private func drop() {
        guard let current = lifted else { return }
        withAnimation(Self.settle) { lifted = nil }
        // The tap that ends a drag arrives after this. Ignore it.
        ignoreTapsUntil = Date().addingTimeInterval(0.3)
        guard order != current.startOrder else { return }
        commitOrder()
    }

    /// Brand book 7.18: a row only a pointer can move is a control half finished.
    private func move(_ browser: Browser, by step: Int) {
        let next = ReorderMath.stepped(order, browser.id, by: step)
        guard next != order else { return }
        withAnimation(Self.settle) { order = next }
        commitOrder()
    }

    private func commitOrder() {
        let byID = Dictionary(store.browsers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        store.reorder(to: order.compactMap { byID[$0] })
    }
}
