import Foundation
import CoreGraphics

/// Assertions over the pure logic the app depends on, run by `--self-test`.
///
/// There is no XCTest target here on purpose: the executable would have to be
/// split into a library plus a shim and every type made public to be importable,
/// which is a large change for a handful of pure functions. This runs in-process
/// instead, touches neither LaunchServices nor the status bar, and is wired to a
/// gate through `tools/verify-selftest.mjs`.
enum SelfTest {
    static func run() -> Int32 {
        var failures: [String] = []

        func expect(_ condition: Bool, _ description: String) {
            if !condition { failures.append(description) }
        }

        // MARK: Bundle identifier matching

        let chrome = browser("com.google.Chrome", "Google Chrome", "/Applications/Google Chrome.app")

        expect(chrome.hasBundleID("com.google.Chrome"), "exact bundle id should match")
        expect(chrome.hasBundleID("com.google.chrome"), "lowercased bundle id should match")
        expect(chrome.hasBundleID("COM.GOOGLE.CHROME"), "uppercased bundle id should match")
        expect(!chrome.hasBundleID("org.mozilla.firefox"), "a different bundle id must not match")
        expect(!chrome.hasBundleID(nil), "a nil default must not match any browser")
        expect(!chrome.hasBundleID(""), "an empty default must not match any browser")
        // Control for the case-insensitive comparison: the naive check this
        // replaced has to disagree, otherwise the test proves nothing.
        expect(
            chrome.bundleID != "com.google.chrome",
            "control failed: the case-insensitive assertions would pass with a plain == comparison"
        )

        // MARK: Saved order

        let safari = browser("com.apple.Safari", "Safari", "/Applications/Safari.app")
        let firefox = browser("org.mozilla.firefox", "Firefox", "/Applications/Firefox.app")
        let discovered = [chrome, firefox, safari]

        let unsorted = BrowserOrderStore.apply([], to: discovered)
        expect(unsorted.map(\.bundleID) == discovered.map(\.bundleID), "an empty order must not reorder anything")

        let saved = BrowserOrderStore.apply(["com.apple.Safari", "com.google.Chrome"], to: discovered)
        expect(
            saved.map(\.bundleID) == ["com.apple.Safari", "com.google.Chrome", "org.mozilla.firefox"],
            "a saved order must lead and unlisted browsers must follow"
        )

        let opera = browser("com.operasoftware.Opera", "Opera", "/Applications/Opera.app")
        let vivaldi = browser("com.vivaldi.Vivaldi", "Vivaldi", "/Applications/Vivaldi.app")
        let withNewcomers = BrowserOrderStore.apply(
            ["com.apple.Safari"],
            to: [opera, safari, vivaldi]
        )
        expect(
            withNewcomers.map(\.bundleID)
                == ["com.apple.Safari", "com.operasoftware.Opera", "com.vivaldi.Vivaldi"],
            "browsers missing from the saved order must keep their discovery order"
        )

        let stale = BrowserOrderStore.apply(
            ["com.brave.Browser", "org.mozilla.firefox"],
            to: [chrome, firefox]
        )
        expect(
            stale.map(\.bundleID) == ["org.mozilla.firefox", "com.google.Chrome"],
            "an uninstalled browser in the saved order must be ignored, not leave a hole"
        )

        // MARK: Discovery filters

        expect(
            BrowserService.isInApplicationDirectory("/Applications/Firefox.app"),
            "/Applications must be an application directory"
        )
        expect(
            BrowserService.isInApplicationDirectory(
                "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app"
            ),
            "the Cryptex mount must be an application directory"
        )
        expect(
            BrowserService.isInApplicationDirectory(NSHomeDirectory() + "/Applications/Foo.app"),
            "~/Applications must be an application directory"
        )
        expect(
            !BrowserService.isInApplicationDirectory(
                NSHomeDirectory() + "/Library/Caches/ms-playwright/firefox-1482/Nightly.app"
            ),
            "a Playwright cache must not be an application directory"
        )
        expect(
            !BrowserService.isInApplicationDirectory(NSHomeDirectory() + "/.cache/puppeteer/chrome/Chrome.app"),
            "a Puppeteer cache must not be an application directory"
        )
        // Screaming Frog unpacks its own Chromium under a dotted directory in
        // the home folder, nowhere near a cache path. It is here because the
        // discovery gate used to prove its filter with a list of cache markers
        // (ms-playwright, puppeteer, selenium) and this one matched none of
        // them, so the real filter was working while its control was not.
        expect(
            !BrowserService.isInApplicationDirectory(
                NSHomeDirectory() + "/.ScreamingFrogSEOSpider/chrome/147.0.7727.102-sf1/Chromium.app"
            ),
            "a tool's own unpacked browser must not be an application directory"
        )
        // A path that merely starts with the same characters as a root is not
        // inside it, which is what the trailing slash in the check is for.
        expect(
            !BrowserService.isInApplicationDirectory("/ApplicationsEvil/Firefox.app"),
            "a sibling directory with a shared prefix must not count as /Applications"
        )

        expect(
            BrowserService.declaresWebSchemes(urlTypes: [["CFBundleURLSchemes": ["http", "https"]]]),
            "an app declaring http and https is a browser"
        )
        expect(
            BrowserService.declaresWebSchemes(urlTypes: [["CFBundleURLSchemes": ["HTTP", "HTTPS"]]]),
            "scheme declarations are case-insensitive"
        )
        expect(
            BrowserService.declaresWebSchemes(
                urlTypes: [["CFBundleURLSchemes": ["http"]], ["CFBundleURLSchemes": ["https"]]]
            ),
            "the two schemes may be declared in separate URL types"
        )
        expect(
            !BrowserService.declaresWebSchemes(urlTypes: [["CFBundleURLSchemes": ["https"]]]),
            "an https-only handler is a link handler, not a browser"
        )
        expect(
            !BrowserService.declaresWebSchemes(urlTypes: []),
            "an app declaring no URL types is not a browser"
        )
        expect(
            !BrowserService.declaresWebSchemes(urlTypes: [["CFBundleURLName": "Web"]]),
            "a URL type with no schemes is not a browser"
        )

        // The update check's version comparison. A string comparison puts 1.0.10
        // before 1.0.9, which would hide every release past the ninth patch.
        // These six are the ones UPDATE-CHECKER.md names, plus the two ways a
        // version string can be short or garbage.
        for (candidate, current, expected) in [
            ("1.0.10", "1.0.9", true),
            ("1.0.9", "1.0.10", false),
            ("1.0.9", "1.0.9", false),
            ("1.1", "1.0.9", true),
            ("1.0", "1.0.0", false),
            ("2.0.0", "1.9.9", true),
            ("1.0.0", "1.0", false),
            ("abc", "1.0.0", false),
        ] {
            expect(
                UpdateChecker.isNewer(candidate, than: current) == expected,
                "isNewer(\(candidate), than: \(current)) should be \(expected)"
            )
        }

        // Where a dragged row lands. Rows are 32pt in a 38pt pitch, the first
        // centred at 24, in a list of four.
        let slot = { (center: CGFloat) in
            ReorderMath.slot(forRowCenter: center, firstCenter: 24, pitch: 38, count: 4)
        }
        expect(slot(24) == 0, "a row resting on the first centre belongs in slot 0")
        expect(slot(24 + 18) == 0, "a row just under halfway to the next slot stays put")
        expect(slot(24 + 20) == 1, "a row past halfway to the next slot takes it")
        expect(slot(24 + 38 * 3) == 3, "a row on the last centre belongs in the last slot")
        expect(slot(10_000) == 3, "a row dragged far below the list clamps to the last slot")
        expect(slot(-10_000) == 0, "a row dragged far above the list clamps to the first slot")
        expect(
            ReorderMath.slot(forRowCenter: 5, firstCenter: 24, pitch: 38, count: 0) == 0,
            "an empty list has only slot 0, and no crash"
        )

        let order = ["a", "b", "c", "d"]
        expect(ReorderMath.moved(order, "a", to: 2) == ["b", "c", "a", "d"], "moving a to slot 2")
        expect(ReorderMath.moved(order, "d", to: 0) == ["d", "a", "b", "c"], "moving d to slot 0")
        expect(ReorderMath.moved(order, "b", to: 1) == order, "moving a row to its own slot changes nothing")
        expect(ReorderMath.moved(order, "a", to: 99) == ["b", "c", "d", "a"], "a slot past the end clamps to the end")
        expect(ReorderMath.moved(order, "z", to: 1) == order, "an item not in the order is left alone")
        expect(ReorderMath.stepped(order, "c", by: 1) == ["a", "b", "d", "c"], "Move Down steps one slot")
        expect(ReorderMath.stepped(order, "b", by: -1) == ["b", "a", "c", "d"], "Move Up steps one slot")
        expect(ReorderMath.stepped(order, "a", by: -1) == order, "Move Up off the top does nothing")
        expect(ReorderMath.stepped(order, "d", by: 1) == order, "Move Down off the bottom does nothing")

        for failure in failures {
            print("FAIL \(failure)")
        }
        guard failures.isEmpty else { return 1 }

        print("self-test passed")
        print("SELFTEST_OK")
        return 0
    }

    private static func browser(_ bundleID: String, _ name: String, _ path: String) -> Browser {
        Browser(bundleID: bundleID, name: name, url: URL(fileURLWithPath: path))
    }
}
