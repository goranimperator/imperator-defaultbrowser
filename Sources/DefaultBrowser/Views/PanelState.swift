import Observation

/// State the panel keeps between SwiftUI and the window around it.
///
/// The window is sized from constants, and what it has to be sized for lives in
/// views: whether UPDATES is open decides 82 points of height. Held here, the
/// window's height closure can read it, and a view can change it, without either
/// owning the other.
@MainActor
@Observable
final class PanelState {
    /// Whether the UPDATES accordion is open. Collapsed until an update appears.
    var updatesExpanded = false

    /// Whether the accordion has already opened itself for an update. State, not
    /// storage: it opens once per launch, and a user who closes it again is not
    /// fought on every status change after.
    var autoExpanded = false

    /// Counts how many times the panel has opened. A view that holds a gesture
    /// mid-flight resets on it, so a panel closed while a row was lifted (Escape,
    /// a click outside) does not reopen with the row still in the air.
    private(set) var openCount = 0

    func panelOpened() {
        openCount += 1
    }
}
