#if PROBES
import AppKit

/// Drives a real drag and a real click through the real panel, for `--drag-probe`.
///
/// The reorder gesture is the one part of this app a source check cannot vouch for,
/// and its worst failure is not a list that will not move: it is a drag that also
/// switches the system's default browser, because the same press that lifts a row
/// can still end in a tap. This drives the panel and then reads what happened.
///
/// The drags are real mouse events through the window server, as a hand makes them,
/// and move the pointer while they run: Apple's drag to reorder runs a drag session,
/// and events posted into the window do not start one. The clicks still go into the
/// panel window.
///
/// It touches no data of the user's. The browsers are fixed fakes, the switch is a
/// recorder instead of the LaunchServices setter, and the saved order goes to the
/// scratch directory in `IMPERATOR_STATE_DIR`, without which the app refuses to
/// start the probe. It is compiled only into the probe build (`make probes`),
/// never into a release (brandbook 7.18).
@MainActor
enum DragProbe {
    static let browsers: [Browser] = (0..<4).map {
        Browser(
            bundleID: "com.example.probe\($0)",
            name: "Probe \($0)",
            url: URL(filePath: "/Applications/Probe\($0).app", directoryHint: .checkFileSystem)
        )
    }

    /// Every browser the switch was asked to make the default.
    static var switchRequests: [String] = []

    /// Window x that lands on a row's name, clear of the grip and the switch.
    private static let x: CGFloat = 170

    static func run(panel: MenuBarPanel, store: BrowserStore, panelState: PanelState) async -> Int32 {
        var eventNumber = 0
        func post(_ type: NSEvent.EventType, at point: NSPoint) {
            eventNumber += 1
            guard let event = NSEvent.mouseEvent(
                with: type, location: point, modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: panel.windowNumber, context: nil,
                eventNumber: eventNumber, clickCount: 1,
                pressure: type == .leftMouseUp ? 0 : 1
            ) else { return }
            panel.sendEvent(event)
        }

        // Window coordinates have their origin at the bottom left; the layout is
        // measured from the top, below the header and its divider. Read when
        // asked, not once: opening UPDATES grows the window downward.
        func point(slot: Int, extra: CGFloat = 0) -> NSPoint {
            let height = panel.contentLayoutRect.height
            let top = PopoverContentView.headerHeight + 1
                + PopoverContentView.listInsetV + BrowserRow.height / 2
                + CGFloat(slot) * (BrowserRow.height + PopoverContentView.rowSpacing)
            return NSPoint(x: x, y: height - top - extra)
        }

        // A real event at a window point: window, then screen with its origin at the
        // bottom left, then the window server's top-left global space.
        func hid(_ type: CGEventType, at point: NSPoint) {
            let onScreen = panel.convertPoint(toScreen: point)
            let top = NSScreen.screens.first?.frame.maxY ?? onScreen.y
            CGEvent(
                mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type,
                mouseCursorPosition: CGPoint(x: onScreen.x, y: top - onScreen.y), mouseButton: .left
            )?.post(tap: .cghidEventTap)
        }

        func settle(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }

        /// Waits for an effect instead of for a fixed time. SwiftUI delivers a
        /// gesture's callbacks on its own schedule, and on a busy machine a tap
        /// has been seen to land well after a fixed 600ms: a probe that checked at
        /// 600ms and exited reported a click as lost when it had only not arrived.
        func waitUntil(_ timeoutMs: Int = 4000, _ condition: () -> Bool) async -> Bool {
            var waited = 0
            while waited < timeoutMs, !condition() {
                await settle(50)
                waited += 50
            }
            return condition()
        }

        /// How long a drag is watched for a tap that should NOT come. A negative
        /// check can only pass honestly if it waited longer than a late tap takes.
        let grace = 1200

        func order() -> [String] { store.browsers.map(\.bundleID) }
        var failed = false
        func report(_ name: String, _ ok: Bool, _ detail: String) {
            print("\(ok ? "ok  " : "FAIL") \(name): \(detail)")
            if !ok { failed = true }
        }

        // The events go into a window that has to be on screen, the key window of
        // an active app, or the press is spent on activating it and the gesture
        // never starts. A panel hides itself when its app deactivates, and an app
        // started from a terminal, one run after another, is handed focus back to
        // whatever was in front before it. So readiness is checked before every
        // phase and not once, and a panel that cannot be made ready is reported as
        // unreachable. That is not a failure of the gesture, and must not read as one.
        var recoveries = 0
        func ready() async -> Bool {
            var waited = 0
            while waited < 5000, !(NSApp.isActive && panel.isVisible && panel.isKeyWindow) {
                recoveries += 1
                if !NSApp.isActive { NSApp.activate(ignoringOtherApps: true) }
                if !panel.isVisible { panel.orderFrontRegardless() }
                if !panel.isKeyWindow { panel.makeKey() }
                await settle(100)
                waited += 100
            }
            // The first press after a re-activation is spent on the activation
            // itself, so give the window a moment to settle before the events.
            if waited > 0 { await settle(600) }
            return NSApp.isActive && panel.isVisible && panel.isKeyWindow
        }
        func unreachable(_ phase: String) -> Int32 {
            print("preconditions: active=\(NSApp.isActive) visible=\(panel.isVisible) key=\(panel.isKeyWindow)")
            print("DRAG_PROBE_UNREACHABLE: the panel was not the key window of an active app before \(phase)")
            return 2
        }

        guard await ready() else { return unreachable("the drag") }

        let start = order()
        print("start order: \(start.joined(separator: ","))")

        // 1. Drag the first row down onto the third slot.
        let steps = 10
        let from = point(slot: 0), to = point(slot: 2, extra: 4)
        hid(.mouseMoved, at: from)
        await settle(100)
        hid(.leftMouseDown, at: from)
        await settle(150)
        for step in 1...steps {
            let t = CGFloat(step) / CGFloat(steps)
            hid(.leftMouseDragged, at: NSPoint(x: from.x, y: from.y + (to.y - from.y) * t))
            await settle(40)
        }
        // The others slide while the row is held; let them settle before the drop.
        await settle(200)
        hid(.leftMouseUp, at: to)

        let expected = [start[1], start[2], start[0], start[3]]
        _ = await waitUntil { order() == expected }
        await settle(grace)
        // Judged before the checks, so a panel lost to a stray click elsewhere is
        // reported as unreachable, and a drag that did not reorder is still a
        // failure. The end of the run is not a place to ask: a successful click
        // closes the panel by design.
        guard NSApp.isActive, panel.isVisible else { return unreachable("the end of the first drag") }
        report("drag reorders", order() == expected, "got \(order().joined(separator: ",")), want \(expected.joined(separator: ","))")
        report("drag does not switch the default", switchRequests.isEmpty, "switch requests: \(switchRequests)")

        let saved = (try? JSONDecoder().decode(
            [String].self,
            from: Data(contentsOf: URL(filePath: ProcessInfo.processInfo.environment["IMPERATOR_STATE_DIR"] ?? "/nonexistent", directoryHint: .checkFileSystem)
                .appending(path: "order.json", directoryHint: .checkFileSystem))
        )) ?? []
        report("drag is saved", saved == expected, "order.json holds \(saved.joined(separator: ","))")

        // 2. Drag a row a little and let go where it started: no reorder, no switch.
        guard await ready() else { return unreachable("the second drag") }
        let before = order()
        hid(.mouseMoved, at: point(slot: 1))
        await settle(100)
        hid(.leftMouseDown, at: point(slot: 1))
        await settle(150)
        hid(.leftMouseDragged, at: point(slot: 1, extra: 6))
        await settle(80)
        hid(.leftMouseDragged, at: point(slot: 1))
        await settle(80)
        hid(.leftMouseUp, at: point(slot: 1))
        await settle(grace)
        guard NSApp.isActive, panel.isVisible else { return unreachable("the end of the second drag") }
        report("a drag back to the same slot changes nothing", order() == before, "order \(order().joined(separator: ","))")
        report("and still does not switch", switchRequests.isEmpty, "switch requests: \(switchRequests)")

        // 3. The UPDATES switch, clicked twice. Brandbook APP-UPGRADE step 3a: under
        // some SDK stamps a SwiftUI control backed by `@AppStorage` repaints once
        // and then stops, so the value is written and acted on while the drawing
        // sits on whatever the first change left. One click proves nothing, because
        // the first always lands. This reads the `NSSwitch` itself, which SwiftUI
        // only updates in a redraw, as well as the stored value.
        guard await ready() else { return unreachable("the UPDATES switch") }
        let key = UpdateChecker.enabledKey
        let original = UserDefaults.standard.object(forKey: key)
        panelState.updatesExpanded = true
        await settle(500)

        func switches(in view: NSView) -> [NSSwitch] {
            (view as? NSSwitch).map { [$0] } ?? [] + view.subviews.flatMap(switches(in:))
        }
        func topFirst(_ list: [NSSwitch]) -> [NSSwitch] {
            list.sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
        }
        let all = panel.contentView.map { topFirst(switches(in: $0)) } ?? []
        // Rows first, then Check for updates, then Open at Login.
        let expectedSwitches = store.browsers.count + 2
        if all.count == expectedSwitches {
            let toggle = all[store.browsers.count]
            let centre = toggle.convert(NSPoint(x: toggle.bounds.midX, y: toggle.bounds.midY), to: nil)
            func click() async {
                post(.leftMouseDown, at: centre)
                await settle(80)
                post(.leftMouseUp, at: centre)
            }
            let startsOn = toggle.state == .on
            await click()
            let firstOK = await waitUntil { (UserDefaults.standard.object(forKey: key) as? Bool) == !startsOn && (toggle.state == .on) == !startsOn }
            report(
                "the UPDATES switch follows the first click",
                firstOK,
                "stored \(String(describing: UserDefaults.standard.object(forKey: key))), drawn \(toggle.state == .on ? "on" : "off"), started \(startsOn ? "on" : "off")"
            )
            await settle(600)
            await click()
            let secondOK = await waitUntil { (UserDefaults.standard.object(forKey: key) as? Bool) == startsOn && (toggle.state == .on) == startsOn }
            report(
                "and the second",
                secondOK,
                "stored \(String(describing: UserDefaults.standard.object(forKey: key))), drawn \(toggle.state == .on ? "on" : "off")"
            )
        } else {
            report("the UPDATES switch is found", false, "found \(all.count) switches, expected \(expectedSwitches)")
        }
        // Leave the user's setting as it was found, including not set at all.
        if let original { UserDefaults.standard.set(original, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        panelState.updatesExpanded = false
        await settle(500)

        // 4. A plain click, no movement, switches the default. Without this the
        // checks above would pass on a list that ignores every click.
        let target = order()[1]
        await settle(600)
        guard await ready() else { return unreachable("the click") }
        post(.leftMouseDown, at: point(slot: 1))
        await settle(60)
        post(.leftMouseUp, at: point(slot: 1))
        _ = await waitUntil { !switchRequests.isEmpty }
        report("a click switches the default", switchRequests == [target], "switch requests: \(switchRequests), want [\(target)]")

        if recoveries > 0 { print("note: the panel had to be re-activated \(recoveries) time(s) during this run") }
        print(failed ? "DRAG_PROBE_FAILED" : "DRAG_PROBE_OK")
        return failed ? 1 : 0
    }
}
#endif
