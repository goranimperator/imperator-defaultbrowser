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
}
