import CoreGraphics

/// The arithmetic behind the lift-and-slide reorder, apart from the view so
/// `--self-test` can assert it. Where a dragged row lands, and how an order
/// changes, is the part of the gesture a layout bug or an off-by-one corrupts
/// quietly: the rows still move, they just land one slot from where the pointer is.
enum ReorderMath {
    /// The slot a carried row belongs in, given where its centre is.
    ///
    /// Nearest slot centre, not "the cell the centre is in". A row is shorter than
    /// its pitch (32pt of row, 6pt of gap), so cells would be centred 3pt below the
    /// rows in them, and the row would swap slots 3pt earlier going down than going
    /// up. Rounding the distance from the first row's centre swaps at the halfway
    /// point between two resting rows in both directions.
    static func slot(forRowCenter center: CGFloat, firstCenter: CGFloat, pitch: CGFloat, count: Int) -> Int {
        guard count > 0, pitch > 0 else { return 0 }
        let raw = Int(((center - firstCenter) / pitch).rounded())
        return min(max(raw, 0), count - 1)
    }

    /// `order` with `item` taken out and put back at `slot`. Unchanged when the
    /// item is not in it, or is already there.
    static func moved<T: Equatable>(_ order: [T], _ item: T, to slot: Int) -> [T] {
        guard let from = order.firstIndex(of: item) else { return order }
        let to = min(max(slot, 0), order.count - 1)
        guard to != from else { return order }
        var result = order
        result.remove(at: from)
        result.insert(item, at: to)
        return result
    }

    /// One step up or down, for the VoiceOver actions. A step off either end
    /// leaves the order as it is.
    static func stepped<T: Equatable>(_ order: [T], _ item: T, by step: Int) -> [T] {
        guard let from = order.firstIndex(of: item) else { return order }
        return moved(order, item, to: from + step)
    }
}
