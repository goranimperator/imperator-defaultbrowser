import AppKit

/// Headless output for `--list-browsers`, used by the verification scripts in tools/.
/// One tab-separated record per browser; the default is marked with a leading `*`.
enum BrowserProbe {
    /// What the switching task reports back to the run loop below. A reference
    /// type, not two local `var`s: a `Task` cannot write to captured locals.
    @MainActor
    private final class Outcome {
        var status: Int32 = 1
        var finished = false
    }

    /// Headless switch for `--set-default <bundle id>`. Prints the outcome and the
    /// resulting default so a verification script can assert on it.
    @MainActor
    static func setDefault(bundleID: String) -> Int32 {
        guard let browser = orderedBrowsers()
            .first(where: { $0.bundleID.lowercased() == bundleID.lowercased() }) else {
            print("no installed browser with bundle id \(bundleID)")
            return 1
        }

        let outcome = Outcome()
        Task { @MainActor in
            let error = await BrowserService.makeDefault(browser)
            if let error = error as NSError? {
                print("failed: domain=\(error.domain) code=\(error.code) \(error.localizedDescription)")
            } else {
                print("set: \(browser.name)")
                outcome.status = 0
            }
            outcome.finished = true
        }

        // The setter is main-actor isolated and this runs before NSApplication
        // starts, so the run loop has to keep turning for the task to make
        // progress; blocking on a semaphore here would deadlock.
        let deadline = Date().addingTimeInterval(30)
        while !outcome.finished, Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
        if !outcome.finished { print("timed out waiting for LaunchServices") }
        guard outcome.status == 0 else { return outcome.status }

        // LaunchServices needs seconds to rewrite its handler tables, and how many
        // is not predictable: usually 2 to 4, measured at over 15. Poll until the
        // new default shows up rather than reporting a stale read. The window
        // matches BrowserStore.confirmationWindow so both agree on what "failed"
        // means.
        let confirmDeadline = Date().addingTimeInterval(60)
        while Date() < confirmDeadline {
            if BrowserService.currentDefaultBundleID()?.lowercased() == browser.bundleID.lowercased() {
                print("default now: \(browser.bundleID)")
                return 0
            }
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.25))
        }

        print("default still: \(BrowserService.currentDefaultBundleID() ?? "nil")")
        return 1
    }

    static func printRawHandlers() {
        for path in BrowserService.rawHTTPSHandlerPaths() {
            print(path)
        }
    }

    /// Discovery plus the user's saved order, so this prints exactly what the
    /// popover lists.
    static func orderedBrowsers() -> [Browser] {
        BrowserOrderStore.apply(BrowserOrderStore.load(), to: BrowserService.installedBrowsers())
    }

    static func printBrowsers() {
        let currentDefault = BrowserService.currentDefaultBundleID()
        for browser in orderedBrowsers() {
            let marker = browser.bundleID == currentDefault ? "*" : "-"
            print("\(marker)\t\(browser.bundleID)\t\(browser.name)\t\(browser.url.fileSystemPath)")
        }
    }
}
