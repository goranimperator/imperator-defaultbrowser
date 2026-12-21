import SwiftUI

/// The browser list in the panel, reordered with Apple's own drag to reorder.
///
/// Brand book 7.18: `.reorderable()` on the rows and `.reorderContainer(for:)` on
/// the stack around them, new in macOS 27. The row you grab lifts, the others
/// slide out of its way while you hold it, and SwiftUI hands over the move once,
/// when the row is dropped. The app saves it then, so a drag across five slots
/// writes the order once, not five times.
///
/// A click on a row still makes that browser the default; a drag never does.
struct BrowserList: View {
    @Environment(BrowserStore.self) private var store

    /// Runs once a switch is accepted so the panel can close itself.
    let onSwitched: () -> Void
    /// Where each row sits, so a dropped row glides into its place (`DropLanding`).
    @State private var rowFrames = RowFrames<Browser.ID>()

    /// Brand book 7.18, the house settle, for the VoiceOver moves.
    private static let settle = Animation.spring(response: 0.32, dampingFraction: 0.8)

    private static let rowWidth = PopoverContentView.panelWidth - PopoverContentView.listInsetH * 2

    var body: some View {
        ScrollView {
            VStack(spacing: PopoverContentView.rowSpacing) {
                ForEach(browsers) { browser in
                    BrowserRow(browser: browser, isDefault: store.isDefault(browser)) {
                        store.makeDefault(browser, onSuccess: onSwitched)
                    }
                    .frame(width: Self.rowWidth)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { rowFrames.byID[browser.id] = $0 }
                    .accessibilityAction(named: "Move Up") { move(browser, by: -1) }
                    .accessibilityAction(named: "Move Down") { move(browser, by: 1) }
                }
                .reorderable()
            }
            .padding(.vertical, PopoverContentView.listInsetV)
            .frame(width: PopoverContentView.panelWidth)
            .reorderContainer(for: Browser.self, isEnabled: browsers.count > 1) { difference in
                var next = browsers
                difference.apply(to: &next)
                // Also for a drop back into its own place: the row glides there.
                DropLanding.target = rowFrames.landing(of: difference.sources.first, in: next.map(\.id),
                                                       oldOrder: browsers.map(\.id))
                guard next != browsers else { return }
                store.reorder(to: next)
            }
            .onDropSessionUpdated { session in
                switch session.phase {
                case .entering: DropLanding.prepare(); rowFrames.dragEntered()
                case .ended, .dataTransferCompleted: DropLanding.target = nil
                default: break
                }
            }
            // The two things that used to live in the Settings window. Scanning
            // is gone, because the panel rescans every time it opens; this is the
            // way back to alphabetical.
            .contextMenu {
                Button("Reset Order") { store.resetOrder() }
                    .disabled(!store.hasCustomOrder)
            }
        }
        // A scroll during a drag moves every place a row can land in (book 7.18).
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, y in
            rowFrames.scrollOffset = y
        }
    }

    /// The store's browsers, each once. `ForEach` needs unique identifiers, and a
    /// browser installed twice reports one bundle identifier for both copies.
    private var browsers: [Browser] {
        var seen = Set<String>()
        return store.browsers.filter { seen.insert($0.id).inserted }
    }

    /// Brand book 7.18: a row only a pointer can move is a control half finished.
    private func move(_ browser: Browser, by step: Int) {
        let next = ReorderMath.stepped(browsers, browser, by: step)
        guard next != browsers else { return }
        withAnimation(Self.settle) { store.reorder(to: next) }
    }
}
