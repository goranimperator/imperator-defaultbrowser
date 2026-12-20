import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var panel: MenuBarPanel!

    private var store: BrowserStore!
    private let panelState = PanelState()

    /// The browsers the panel lists. A probe build run with `--drag-probe` lists
    /// fixed fake browsers and records switches instead of making them, so a
    /// scripted drag cannot change the system's default browser. Without a
    /// scratch `IMPERATOR_STATE_DIR` it refuses to run, so it cannot save over the
    /// user's order either.
    private static func makeStore() -> BrowserStore {
#if PROBES
        if CommandLine.arguments.contains("--drag-probe") {
            guard let scratch = ProcessInfo.processInfo.environment["IMPERATOR_STATE_DIR"], !scratch.isEmpty else {
                print("DRAG_PROBE_REFUSED: IMPERATOR_STATE_DIR is not set, so a drag would save over the real order")
                exit(3)
            }
            let store = BrowserStore(browsers: DragProbe.browsers)
            store.switcher = { browser in
                DragProbe.switchRequests.append(browser.bundleID)
                return nil
            }
            return store
        }
#endif
        let store = BrowserStore()
        store.refresh()
        return store
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Brand book §15.2: the name appears in the process list too.
        ProcessInfo.processInfo.setValue("Imperator DefaultBrowser", forKey: "processName")

        store = Self.makeStore()

        setupStatusItem()
        setupPopover()
        setupMainMenu()

        // The daily check for a newer release. It also makes the checker the
        // notification delegate, which is what lets a click on the notification
        // open the release page. Nothing is asked of the user until there is an
        // update to report.
        UpdateChecker.shared.start()

        // The panel opens at launch, so a script can capture and measure it. The
        // status item cannot be clicked from outside without Accessibility access,
        // which left the real panel the one surface no check could reach.
        //
        // Delayed because a status item has no position until the menu bar has
        // laid it out: opened straight from here the panel anchors to the
        // button's pre-layout frame and lands at the bottom of the screen.
        if CommandLine.arguments.contains("--open-panel") {
            // `--expand-updates` opens UPDATES too, which is closed until there is
            // news and so otherwise hides the status line a script wants to read.
            if CommandLine.arguments.contains("--expand-updates") {
                panelState.updatesExpanded = true
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                self?.showPopover()
                // The window number, so `make readme-screenshot` can capture exactly
                // this window with `screencapture -l`.
                try? await Task.sleep(for: .milliseconds(500))
                if let panel = self?.panel {
                    print("panel-window \(panel.windowNumber)")
                    fflush(stdout)
                }
            }
        }

#if PROBES
        if CommandLine.arguments.contains("--drag-probe") {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard let self else { return }
                self.showPopover()
                try? await Task.sleep(for: .milliseconds(400))
                exit(await DragProbe.run(panel: self.panel, store: self.store, panelState: self.panelState))
            }
        }
#endif

        // Brand book 6.1's click-outside dismissal lives in MenuBarPanel now,
        // which owns the same monitor and the same exception for the status
        // item's own click. Two monitors closing the same panel raced each
        // other on the toggle.
    }

    // MARK: - Setup

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem.button else { return }
        button.image = GlobeIcon.statusBarImage(size: 14)
        button.action = #selector(togglePopover)
        button.target = self
        button.toolTip = "Switch the default web browser"
    }

    private func setupPopover() {
        let contentView = PopoverContentView(
            onSwitched: { [weak self] in
                MainActor.assumeIsolated { self?.closePopover() }
            },
            onLayoutChanged: { [weak self] in
                MainActor.assumeIsolated { self?.panel.layoutChanged() }
            }
        )
        .environment(store)
        .environment(panelState)

        // A MenuBarPanel rather than an NSPopover. macOS 27 draws its own menu
        // bar panels as plain rounded rectangles: a 16.75 pt continuous corner, no arrow
        // and no animation, measured off Control Centre's Wi-Fi panel. An
        // NSPopover draws none of that and exposes none of it for adjustment.
        panel = MenuBarPanel(content: contentView, width: PopoverContentView.panelWidth)
        // The height is computed rather than taken from SwiftUI's fitting size,
        // the same way MenuBarFolders computes its grid, so the panel never
        // opens clipped.
        panel.contentHeight = { [weak self] in
            guard let self else { return 0 }
            return PopoverContentView.totalHeight(
                browserCount: self.store.browsers.count,
                hasError: self.store.errorMessage != nil,
                updatesExpanded: self.panelState.updatesExpanded
            )
        }
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // Brand book §15.2: Quit carries the full app name and Cmd+Q.
        let appMenu = NSMenu()
        appMenu.addItem(
            withTitle: "About Imperator DefaultBrowser",
            action: #selector(showAbout),
            keyEquivalent: ""
        )
        appMenu.addItem(.separator())
        appMenu.addItem(
            withTitle: "Quit Imperator DefaultBrowser",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        let appMenuItem = NSMenuItem()
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        NSApp.mainMenu = mainMenu
    }

    // MARK: - Actions

    @objc private func showAbout() {
        AboutPanel.show()
    }

    @objc private func togglePopover() {
        if panel.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }
        // The default handler can change from System Settings or from a browser's own
        // prompt while this app sits idle, so rescan every time the popover opens.
        store.refresh()
        LaunchAtLogin.shared.refresh()
        panel.show(from: button)
        // Active and key, or AppKit draws the switches in their inactive grey and
        // Escape goes to the app in front (brandbook 6.1).
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKey()
    }

    private func closePopover() {
        guard panel.isShown else { return }
        panel.close()
    }
}
