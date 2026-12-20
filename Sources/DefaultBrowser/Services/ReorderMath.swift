import SwiftUI

/// The arithmetic of a reorder, apart from the view so `--self-test` can assert
/// it. How an order changes is the part an off-by-one corrupts quietly: the rows
/// still move, they just land one slot from where they were sent.
enum ReorderMath {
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

/// The move SwiftUI hands over when a dragged row is dropped, applied to the list.
/// Apple's own example for a single list (SwiftUI, reorderable containers): the
/// moved items come out in their order and go back in before `destination`, or at
/// the end.
extension ReorderDifference where CollectionID == ReorderableSingleCollectionIdentifier {
    func apply<C>(to collection: inout C)
        where C: RangeReplaceableCollection, C.Element: Identifiable, C.Element.ID == ItemID
    {
        let moving = Set(sources)
        guard !moving.isEmpty else { return }
        var moved: [C.Element] = []
        moved.reserveCapacity(moving.count)
        collection.removeAll { element in
            guard moving.contains(element.id) else { return false }
            moved.append(element)
            return true
        }
        switch destination.position {
        case .before(let id):
            let index = collection.firstIndex { $0.id == id } ?? collection.endIndex
            collection.insert(contentsOf: moved, at: index)
        case .end:
            collection.append(contentsOf: moved)
        }
    }
}
