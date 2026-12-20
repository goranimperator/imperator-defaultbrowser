# Gates: Imperator DefaultBrowser

OWNS: Package.swift, Makefile, README.md, LICENSE, CLAUDE.md, GATES.md, .gitignore, Resources/**, Sources/**, tools/**

Scope: A brand-book-compliant macOS menu bar app that lists every installed browser one per row in a 340pt popover, switches the system default browser on click, reorders by dragging a row in the panel, and checks once a day for a newer release. It has no settings window.

Environment for every runnable gate: macOS 27.2, Xcode 27.2 (27B52), Swift 6.4.2, macOS SDK 27.2, zsh, working directory = repository root.

- [x] G1: The release build compiles
  CHECK: swift build -c release >/dev/null 2>&1 && echo BUILD_OK
  EXPECT: BUILD_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=ec04d431469f46b54c7e61edc6d02e9070165d829f9ee7815104a9634f88c5bd; exit=0; EXPECT=matched; output-sha256=f1442cb880a74e4b1de1d178c5fd94b9f63149191c757d5cd429d653fead95f7; output-bytes=9; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G2: The app bundle is produced and satisfies its designated requirement
  CHECK: make build >/dev/null 2>&1 && codesign --verify --strict "build/Imperator DefaultBrowser.app" && echo BUNDLE_SIGNED_OK
  EXPECT: BUNDLE_SIGNED_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=0f538e8e0878eef4ab69e0d6db0938386929c0621acb9914306b56042fe72108; exit=0; EXPECT=matched; output-sha256=7924ee96f5887da24427f17ca5b21b0044cd00a13b6e088db61da478daa8034a; output-bytes=17; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G3: Discovery lists real installed browsers and drops cache-unpacked ones
  CHECK: node tools/verify-discovery.mjs
  EXPECT: DISCOVERY_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=d12d5c55a2cbd20102b8662e078264ce1ed0694d84a31581a2a6a2de269876c7; exit=0; EXPECT=matched; output-sha256=fca524a4bb77592eb431422bb14cd3dca149df8ca4a72be1c8471528fff8a45d; output-bytes=353; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G4: The browser reported as default is the one macOS has registered for https
  CHECK: node tools/verify-default-detection.mjs
  EXPECT: DEFAULT_DETECTION_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=3b3f99d9e3b31b1f791e332506667d79ef7c30d318f009b0a1304824326b8339; exit=0; EXPECT=matched; output-sha256=4b6bb69241586a28f41a6f4e1820a8472d5e6aeea3345f7e75af32b16ed37a64; output-bytes=75; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G5: Ordering is alphabetical by default and honours a saved custom order
  CHECK: node tools/verify-order.mjs
  EXPECT: ORDER_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=caab20b2f7949831848dfd07ff79ac15dc645049f9de5944a7c825feab7f012d; exit=0; EXPECT=matched; output-sha256=91379676c853a16c77349fc388dd42db578d4942ecbf183e81186a17de891a35; output-bytes=82; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G6: The source and Info.plist satisfy the brand book rules that can be read statically
  CHECK: node tools/verify-brand.mjs
  EXPECT: BRAND_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=f6788b7c669eed28dc9f92fc34db6c1e075622414ecbef798516371e85dd8633; exit=0; EXPECT=matched; output-sha256=371d949561b34975f67b5d9105ff95ce5be6f8ca07e33e61ec13fe766378a0fe; output-bytes=70; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G7: The signed bundle launches, stays up, and exits cleanly without stderr noise
  CHECK: node tools/verify-launch.mjs
  EXPECT: LAUNCH_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=e43f5290318d3296b11d44206154df1f6f8d8541bab5e638ecc58a1e5f303a64; exit=0; EXPECT=matched; output-sha256=fc1847a21ea36b673a443c38280a3d3297ff34bdae3768ff72382c418de48e4e; output-bytes=70; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G8: The shipped app icon is the delivered artwork, complete at every size, and the README preview is cut from it
  CHECK: node tools/verify-icon.mjs
  EXPECT: ICON_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=c6e68cbfcb191dbcfbe108ef5717885a90685a63c030f9203535df06694df1bf; exit=0; EXPECT=matched; output-sha256=4561c6dc95ae15bbd818a6d7606c7ec51bb6e850a529478253f1cf44160eabb3; output-bytes=91; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G9: Clicking a row actually moves the system default browser
  EVIDENCE: Verified end to end on macOS 26.6.2 from inside the signed bundle. NSWorkspace.setDefaultApplication(at:toOpenURLsWithScheme:) returns NSCocoaErrorDomain 256 ("The file couldn't be opened.") for every browser on this OS, so the LSSetDefaultHandlerForURLScheme fallback is what carries the change. Safari to Google Chrome landed but took longer than 15 seconds to show up in urlForApplication(toOpen:); Chrome back to Safari confirmed in 2.2 seconds. That measurement is what raised BrowserStore.confirmationWindow from 9.6 seconds to 60: the old window gave up on a switch that had in fact landed and showed a false failure banner. Safari re-read as the default at 5, 10, 15, 20, 25 and 30 seconds after the last switch, so it holds rather than being reverted. Note for re-verification: this gate mutates a real system setting, so it is deliberately manual rather than wired into the checker.

- [x] G10: The menu bar panel and the app icon render as specified
  EVIDENCE: Re-measured on 2026-12-05 off the signed bundle on macOS 27.2 (26B123), the panel opened by `--open-panel` and captured with `screencapture -x -o -l`, which returns the window alone with its own alpha. The Settings window is gone, so this gate no longer covers one. What the capture shows, three browsers, UPDATES closed: header with the app's own globe-check glyph at 16pt and "Imperator DefaultBrowser" in .headline; one row per browser, each led by the drawn drag grip and ending in the system switch, the default browser's switch on in brand red and no fill behind any row; a band headed UPDATES with its chevron on the trailing edge; and a footer reading Open at Login on the left, About and Quit on the right, 44pt tall with about 18pt between the label and its switch. UPDATES open adds "Check for updates" with its switch, a status line ("Up to date, version 1.1.3") and Check Now. The geometry in that description is asserted by G18 and G19, not by this paragraph: row switch gap 8.15pt against 8pt of padding, footer 44pt against the brandbook's 44pt, and the computed panel height equal to the laid-out height in 14 states (250pt for three rows closed, 295pt open). Not re-measured this round: the panel's corner radius (MenuBarPanel.cornerRadius is still the measured 18.25) and the dismissal counts (Escape, click outside). MenuBarPanel changed only by gaining layoutChanged(), which re-measures an open panel without animation. Cursor: nothing in the app changes it. App icon: the .icns is byte-identical to Resources/AppIcon.icns (md5 f773eb8e6b17839e4e77630e04fe9e19, replaced 2026-12-06 (third delivery that day)). Two things this gate cannot vouch for: the README's Screenshot.png is a hand-taken capture of the PREVIOUS panel, with no grips and no UPDATES band, and needs retaking; and how the available-update state looks was never rendered, only measured (its row fits one line by arithmetic: roughly 230pt of text and buttons in 308pt). Re-measured on 2026-12-19 on macOS 27.3 (26C62), the same way: the corner is now 16.75pt continuous, the corner macOS 27.3 draws on its own menu bar panels, and the panel matches Control Centre's Sound panel within 0.24px rms on the alpha silhouette (brandbook 6.1); the header glyph is pulled out by its 0.5pt margin and the Open at Login switch is scaled from its leading edge (9.1, 7.2).

- [x] G11: Default-browser matching is case-insensitive and order application is stable
  CHECK: node tools/verify-selftest.mjs
  EXPECT: SELFTEST_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=3ccf363234f39f4a03ec8333097ef78a773083e73f9ce15d644e44fea9ac72b8; exit=0; EXPECT=matched; output-sha256=88a2f769491ba11e015a991bfad4eecb6568e88087eed627a8b11f1f5ce30761; output-bytes=29; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G12: No dead declarations, no em or en dashes, no stale references in source or docs, and no drag probe in the release binary
  CHECK: node tools/verify-hygiene.mjs
  EXPECT: HYGIENE_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=c281ab8f67a8a274550b69114569b0e552688c1b33c379e0bc59c74102f6ad67; exit=0; EXPECT=matched; output-sha256=685e131f31b5e1e07b0fee85a817a9fbe5110e102917bf82b41895b8bdf27278; output-bytes=138; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G13: The release flow produces a signed, version-stamped zip that unpacks to a launchable bundle
  CHECK: node tools/verify-release.mjs
  EXPECT: RELEASE_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=5fc69443ea96ee1fdb30a39281e9c8e96c641459e17ec9191a8af159b04afc48; exit=0; EXPECT=matched; output-sha256=70d53fedca4b4b2a97d334ffc17608e729cf1f4db1beb39e7a93cb9a0f0a4788; output-bytes=120; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G14: The shipped binary requires macOS 27.3 and reports the installed SDK
  CHECK: node tools/verify-sdk-stamp.mjs
  EXPECT: SDK_STAMP_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=52973db7742a8863c1035710ef084fdbbda75fb387c01d6aea80a1549af325b9; exit=0; EXPECT=matched; output-sha256=8ac8efb7c1b17729581f45e301dfa313b54515ea30ebc8d28f271a1df2420580; output-bytes=96; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G15: The panel reorders with Apple's own drag to reorder, nothing rebuilt by hand, and no Settings window remains
  CHECK: node tools/verify-reorder.mjs
  EXPECT: REORDER_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=d62660ca284c1de928d3ce797dd08a91527e05a9ed1ee65375cc0f3eea9ac907; exit=0; EXPECT=matched; output-sha256=7ee5fbc0f47caea57c4252e665e0e156e85366634e98b9f47b65e4a10b63b8b0; output-bytes=205; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G16: The app builds and ships in Swift 6 language mode with Observation
  CHECK: node tools/verify-modern.mjs
  EXPECT: MODERN_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=b25599c0857baec25e54a4a476d43dc5d9346bd939c5173b09792c3c566ca1b1; exit=0; EXPECT=matched; output-sha256=bed3a55e29013b453c0ad5ba415d31c81e1680e2e478775d199cb59d253955ea; output-bytes=136; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G18: The popover row's switch sits on the row's trailing padding
  CHECK: node tools/verify-row-layout.mjs
  EXPECT: ROW_LAYOUT_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=aadaaebcdb7e3a9b6c742e6c2b5e453e6c2ab8919c13dadfe172432b926df920; exit=0; EXPECT=matched; output-sha256=9f98af3654c7e128663854ebe4fa17d3725369833c9c024e919490c734baced1; output-bytes=151; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G17: A release build from nothing is clean in Swift 6 mode: no warnings and no errors
  CHECK: node tools/verify-clean-build.mjs
  EXPECT: CLEAN_BUILD_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=3630663325a6206a0b732d7f437c38d419d46a1d34c3fc59a68f5cc2e40fb8e2; exit=0; EXPECT=matched; output-sha256=de2d9d4c3dfd390f86dbaf20edd7dc8fb4be55d35768f97c5ca8fe9dbf09a122; output-bytes=94; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G19: The panel is laid out the way every Imperator panel is: its footer matches the brandbook's, and the height the app computes is the height SwiftUI lays out
  CHECK: node tools/verify-panel-layout.mjs
  EXPECT: PANEL_LAYOUT_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=3a820436bebf045bb47954b5321540636d26e0a4a19bac2b9e49fc709404e66f; exit=0; EXPECT=matched; output-sha256=b43120fc801158094b37f71678457d8c550b77e85c5775187f99ad25aac44690; output-bytes=161; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G20: A real drag in the panel reorders and saves without ever switching the default browser, a real click does switch it, and the @AppStorage switch follows two clicks
  CHECK: node tools/verify-panel-drag.mjs
  EXPECT: PANEL_DRAG_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=533b95e217c2524abf116fd254a252b93685b5f433ee2eb998c0c8eed3404c79; exit=0; EXPECT=matched; output-sha256=a8a5badf73530eb3aded4bfdfd581a2fcf8409e96459ce5fb6cee661166eafbb; output-bytes=160; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G21: The update checker keeps the brandbook recipe's promises, and the README and CLAUDE.md say what it does
  CHECK: node tools/verify-updates.mjs
  EXPECT: UPDATES_OK
  EVIDENCE: automatic-evidence=v1; definition-sha256=b6f71b1a91b619c3e9cc8c3734a5af019d172d4a450cd15ccd825ca7a75bbfaa; exit=0; EXPECT=matched; output-sha256=1e45cb70ff854b55476a21c8123ead809948555b8312bdea0f657bfe9c1296dd; output-bytes=276; shell=/bin/sh; cwd=/Users/goran/Code/imperator/imperator-menu-bar-default-browser; path=693a388e39bb/33 entries

- [x] G22: The update check works against the real GitHub release
  EVIDENCE: Manual, once, 2026-12-05, from the recipe's step 2 on the built bundle. `lastUpdateCheck` deleted, bundle launched with `--open-panel --expand-updates`: `lastUpdateCheck` was written about a second later (set only after a successful, parsed 200 response), the UPDATES band read "Up to date, version 1.1.3" against the published v1.1.3, `notifiedUpdateVersion` stayed unset, and no notification permission was asked, which is right when nothing newer exists. `checkForUpdates` was never set, so the check is on by default. Not exercised: the available-update path end to end, the permission prompt, the notification and its click. Doing that needs a copy stamped older than the latest release, and macOS then asks the user for notification permission, which an agent must not answer. The decision logic that leads there (isNewer) is asserted by --self-test, and the rows by G19 in every status. To run it by hand: stamp a copy at 0.0.1 with PlistBuddy, re-sign it, delete lastUpdateCheck and notifiedUpdateVersion, launch it, allow the permission, and click the notification.

## Evidence notes

The checker writes each runnable gate's EVIDENCE line itself, as a fingerprint, so what an oracle
measured, how it was proved to fire, and what it cannot see are kept here. G9, G10 and G22 are
manual, and their evidence is in their own lines above.

**G1.** BUILD_OK

**G2.** BUNDLE_SIGNED_OK

**G3.** filtered 5 handlers down to 4 browsers | control: dropped 1 handler(s) outside every application root: ~/.ScreamingFrogSEOSpider/chrome/147.0.7727.102-sf1/Chromium.app | DISCOVERY_OK. The control is stated against the application roots rather than a list of cache markers, because the roots are what BrowserService filters on and a marker list goes stale: the Playwright cache this gate first caught is gone from the machine, and Screaming Frog's unpacked Chromium took its place under ~/.ScreamingFrogSEOSpider, which no marker matched. Both controls were proved to fire: narrowing ALLOWED_ROOTS so that /Applications counts as outside makes the gate report the three survivors, and widening it to cover ~/.ScreamingFrogSEOSpider makes the gate report that nothing was left to filter.

**G4.** app and LaunchServices plist agree: com.apple.Safari | DEFAULT_DETECTION_OK

**G5.** default order alphabetical, saved order honoured, unlisted browsers last | ORDER_OK

**G6.** checked 25 Swift files and Info.plist against the brand book | BRAND_OK. The row rules were rewritten when the fills were removed: BrowserRow.swift may no longer contain .background(, onHover or AppColors.brand, and every BrandSwitch must be built with an accessible label. All four fire when the shape each forbids is restored. Added with the panel work: every BrandSwitch built anywhere carries a label; BrandSwitch has no .frame and pulls its layout box back by derived bearings (bleed), with the footer's switch not bleeding; the header glyph is 16pt template rendered; and the footer is Open at Login, a Spacer, About, Quit at 16 by 10 with no Settings button. Now also pins the row hover fill, the hover duration, and the one-switch rule: every switch in the app is BrandSwitch, whose frame is derived from the measured control size times the scale rather than typed in.

**G7.** app stayed up for 3s and exited on SIGTERM (signal SIGTERM) | LAUNCH_OK

**G8.** 10 representations at their declared sizes, README preview cut from the same .icns | ICON_OK

**G11.** self-test passed | SELFTEST_OK

**G12.** 25 Swift files scanned for dead declarations, 49 files scanned for em and en dashes, 3 files scanned for stale path references | HYGIENE_OK

**G13.** make dist produced a signed 0.0.0-verify bundle that unpacks, verifies and runs; source Info.plist untouched | RELEASE_OK

**G14.** bundle stamps minos 27.3 with the installed sdk 27.3, so it runs on 27.3 and draws 27.3 controls | SDK_STAMP_OK

**G15.** The panel list reorders with a positioned-row DragGesture: 3pt start, 1.03 lift, house settle spring, haptics, one write per drop, taps ignored across a drag, keyboard actions, Reset Order in a context menu, no Settings window | REORDER_OK. The reorder moved from the Settings window into the panel rows (BrowserList). Shape check only; G20 runs the real gesture, and `--self-test` asserts where a dragged row lands (G11). Controls proved to fire: a reinstated .onMove, a commit inside the drag handler, the line.3.horizontal grip, a Settings button and a rebuilt Settings window all fail the gate.

**G16.** Swift 6 language mode on a macOS 27.3 minimum, 25 Swift files free of ObservableObject, store confirmed by a cancellable Task, UpdateChecker and the list reading the Observation environment | MODERN_OK. A probe build in .v6 before any change reported one real error, a plain static image cache in GlobeIcon; the manifest comment claiming the app's AppKit code blocked Swift 6 was stale. Controls proved to fire: dropping the manifest to .v5 and restoring ObservableObject on BrowserStore each fail the gate.

**G18.** row switch drawn 29.7x13.2pt, trailing gap 8.15pt against 8pt of row padding, no fill behind either row, measured on the sdk 27.2 bundle | ROW_LAYOUT_OK. Also asserts that nothing is painted behind a row, default or not, since the switch became the only marker of the default browser; proved to detect a fill at 1.00 when the old brand-red background is restored. The defect: scaleEffect scales what a control draws and leaves its layout box alone, so the row switch kept a 54x24 box, was centred in it, and sat 15.45pt from the row edge where the padding is 8. Measured through --measure-row, which renders the real BrowserRow in an NSHostingView. Controls proved to fire at 15.45 (no frame) and 11.45 (a frame built from the wrong size). The gate reads the bundled binary and refuses one whose sdk equals its minos: the same Toggle is 42x25 under an sdk 14.0 stamp and 54x24 under sdk 27.2, and measuring an unstamped build once gave a confident wrong answer that moved the switch 3.3pt the wrong way.

**G19.** footer 44pt matches the brandbook's 44pt; the computed panel height equals the laid-out height in all 14 states, measured on the sdk 27.2 bundle | PANEL_LAYOUT_OK. Prompted by a footer that was wrong: framing the switch (1.1.2) shrank it from the family's 44pt to 34pt and tightened the label-to-switch gap from about 18pt to 6pt, and the footer constant was 36. The probe renders this footer beside a literal copy of the brandbook's template (sections 7.2, 9.2, 18.3) and compares heights, so the reference is what every sibling shares and not a number typed into this app. The 14 states are one row to twelve (twelve scrolls), UPDATES open and closed, an error banner, and each update status. Control proved to fire: a footer switch that bleeds again measures 34pt against 44, fails four checks here and one in G6. Refuses a binary whose sdk equals its minos, because the switch is a different size under each.

**G20.** a real drag reorders and saves, a real click switches, the @AppStorage switch follows two clicks, and the system default stayed com.google.Chrome | PANEL_DRAG_OK. `--drag-probe` posts real mouse events into the real panel window against four fake browsers, a recorder in place of the LaunchServices setter, and a scratch IMPERATOR_STATE_DIR, so it cannot touch the user's default browser or saved order; this gate also reads the real default before and after. Reliability, measured: 8 of 8 idle, and under eight CPU-burning processes 19 passed, 0 failed and 1 could not reach the panel. A probe that checked at a fixed 600ms reported a slow tap as a lost click; it waits on conditions now, and reports an unreachable panel (exit 2, retried up to three times) separately from a gesture failure (exit 1, never retried). An end-of-run "panel lost" rule once misread every failing run as unreachable, because a successful click closes the panel by design; it is per-phase now. Controls proved to fire: a row slot that never changes, a drop that does not commit, and a drop that also switches the default each fail the matching checks. Finding: with the tap-suppression guard removed the probe still passes, so SwiftUI does not fire a tap after a drag beyond 3pt in synthesized events. The guard stays as a safety net for real hardware events, and is not claimed necessary. APP-UPGRADE step 3a, clicking an @AppStorage control twice: the UPDATES switch followed both clicks in the stored value and in the drawn NSSwitch on the sdk 27.2 build, so no SDK pin is needed. Not fully explained: in the first run of this ledger G20 failed once with a real exit 1 (not unreachable), after G17's from-scratch compile and G19, and the report was cut off before the failing line, so which check it was is unknown. It passed on the rerun, 3 of 3 idle straight afterwards, and 6 of 6 reachable runs under load (8 more could not reach the panel, which is the machine, not the gesture). The gate now prints failing checks first, and any re-activation note, so a recurrence names its check. Treat a G20 failure that does not repeat on an immediate rerun as unexplained rather than as noise.

**G21.** one https GET a day to api.github.com for this repo, sending only the app's name and version, the only network code in the app; permission asked only on news; links limited to github.com; UPDATES collapsed, unanimated, opens itself once; README and CLAUDE.md agree | UPDATES_OK. Static: it pins the request, the two headers, the permission timing, the link restriction, the daily interval and the accordion's behaviour, and checks the README states the exact request, the Gatekeeper note and when permission is asked. The version comparison is asserted for real by --self-test (G11): 1.0.10 against 1.0.9 and the other seven cases. Controls proved to fire: an extra header, links no longer limited to github.com, an animated accordion, no auto-expand, a README that claims no network, and a second permission request each fail it.

