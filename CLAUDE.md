# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Toolchain and SDK

`make build` passes `-platform_version` to the linker so the binary reports the installed SDK
separately from its minimum, `minos 27.3` with `sdk 27.3` on Xcode 27.3. AppKit picks which
generation of a control to draw from that sdk field, not from the running macOS, and SwiftPM would
otherwise stamp the deployment target there, so the stamp would stop following Xcode upgrades.
`tools/verify-sdk-stamp.mjs` gates both halves, because losing it is a purely visual regression that
would ship unnoticed. The minimum is macOS 27.3, as for every Imperator app (Goran, 2026-12-19).

Full procedure: `~/Code/imperator/imperator-apps-brandbook/APP-UPGRADE.md`, steps 2 and 3.

## Build

```bash
make install
```

Builds release with SPM, bundles as .app, codesigns with the self-signed `Imperator Dev` identity,
installs to /Applications, and launches. `make install` already kills the running instance first.
Other targets: `make run`, `make build`, `make clean`, `make icon`.

`Resources/AppIcon.icns` is the artwork itself and is checked in; nothing generates it. `make icon`
only re-cuts `Resources/AppIcon.png`, the README preview, from the `.icns`. Run it after replacing
the artwork, or `tools/verify-icon.mjs` fails on the drift.

Signing must use a stable identity, not ad-hoc. The login item registration is keyed to the bundle's
designated requirement, and ad-hoc signing mints a new cdhash per build, so every update would look
like a different app and drop the registration. Override only for throwaway builds:
`make build CODESIGN_IDENTITY=-`

## Release

```bash
make dist VERSION=1.0.0
```

Builds a zip in `dist/`. Touches nothing in git or on the remote.

```bash
make release VERSION=1.0.0
```

Bumps `Resources/Info.plist`, commits, tags `v1.0.0`, pushes, and publishes a GitHub release with
the zip attached. `check-version` and `release` come from `imperator.mk`, the release part every
Imperator app shares, copied from the brandbook (`docs/drafts/templates/imperator.mk` in
`imperator-apps-brandbook`); change it there, not here. It gates the release on a clean tree, the
branch being `main`, a version `x.y.z` or `x.y.z.w` newer than the last tag, `gh` being signed in,
and neither the tag nor the release existing yet. The guards this app had in `check-release` moved
into the shared file. That pre-flight is not decoration:
`release` commits before it tags, so a late tag collision would strand a `Release vX` commit with
nothing pointing at it. `CFBundleVersion` comes from `git rev-list --count HEAD` and is never
hand-edited. Full checklist: `~/.claude/skills/imperator-release/SKILL.md`.

## Verify

```bash
make verify
```

Runs every runnable gate in order and quits any running instance first, because `verify-launch.mjs`
needs the field clear. Not a dependency of `release`: failing a release because the app happened to
be open would be its own trap.

The same gates with their recorded evidence, through the ledger:

```bash
node ~/.claude/skills/unlazy/scripts/gate-check.mjs GATES.md
```

`GATES.md` holds the acceptance gates with their evidence. Nineteen are runnable (the seventeen
`tools/verify-*.mjs` plus `swift build` and `make build`), three are manual: the live default-browser
switch, because it mutates a real system setting, the rendered UI, and the update check against the
real GitHub release. Add a gate rather than a comment when a behaviour needs protecting.

Pure logic lives behind `--self-test`, asserted in `Services/SelfTest.swift` and gated by
`tools/verify-selftest.mjs`. There is no XCTest target on purpose: making one would mean splitting
the executable into a library plus a shim and exposing every type, which is a large change for a
handful of pure functions. Put a new pure-logic assertion there rather than reaching for a test
target.

`tools/verify-hygiene.mjs` fails the build on a `static let` nothing references, on an em or en dash
anywhere in the repository, and on a documented path that no longer exists.

## Architecture

- **SPM** (Package.swift): tools 6.4, the house Swift settings (`swiftLanguageMode(.v6)`,
  `defaultIsolation(MainActor.self)`, `NonisolatedNonsendingByDefault`,
  `InferIsolatedConformances`, `MemberImportVisibility`), macOS 27.3 minimum
- **LSUIElement**: menu bar only, no dock icon
- **MVVM**: `BrowserStore` (`@Observable`) → views
- **Persistence**: `~/Library/Application Support/ImperatorDefaultBrowser/order.json` (browser order only)

### Key patterns

- `NSStatusItem` + `MenuBarPanel`, an app-drawn `NSPanel`, not an `NSPopover`. `NSPopover` draws
  its own frame, exposes no radius, and neither frame it draws is the one macOS puts in the menu
  bar. Do not go back to it. The measurements are in brandbook 6.1; do not restate them from
  memory
- Status bar glyph and popover header glyph are a plain globe drawn in `GlobeIcon` (outline, equator,
  one meridian, no check mark), rendered through `SVGRenderer` to an `NSImage` with
  `isTemplate = true`, 14pt like Imperator AirDrop. Its stroke is 1.1pt at 14pt, measured off
  Finder's and Terminal's menu bar frames (2.03px against 1.98px on a Retina display); keep it
  matched to its neighbours
- `SVGRenderer.swift` began as a copy of the one in imperator-menu-bar-folders, with the shapes
  this app never draws removed: the globe uses `.circle`, `.line` and `.path`. A parser fix in either app
  is carried to the other by hand. Both are `nonisolated`, so the drawing handler is too (brandbook
  7.21)
- Popover height is calculated from constants in `PopoverContentView` and pushed into
  `MenuBarPanel.contentHeight`, the same way MenuBarFolders sizes its grid, so the panel never
  opens clipped
- The global mouse-down monitor skips clicks inside the status item's own window; closing there too
  races with the button's toggle and swallows the open
- The app going to the back closes the panel (`didResignActiveNotification`), and
  `hidesOnDeactivate` is false: a panel AppKit only hid kept its monitors. A click on the status
  item resigns the app before the item's action arrives, so the panel stays open while the mouse
  button is down on the item and the toggle closes it (brandbook 6.1)
- `BrowserService` filters LaunchServices handlers by application directory, which is what keeps
  Playwright's and Puppeteer's cached browsers out of the list
- Switching goes through `LSSetDefaultHandlerForURLScheme` because
  `NSWorkspace.setDefaultApplication` returns `NSCocoaErrorDomain 256` for the browser role on
  macOS 14+. The deprecation warning is deliberate and documented in `BrowserService`
- LaunchServices propagates a handler change over 2-4 seconds, so the store shows the new default
  immediately and confirms by polling; never assert on a single read after a switch

### Data flow

`AppDelegate` builds one `BrowserStore` → the panel lists `store.browsers` → a row tap calls
`store.makeDefault` → `BrowserService` sets the handler → the store polls until LaunchServices
agrees. Opening the panel always calls `store.refresh()`, because the default can change from
System Settings or from a browser's own prompt while the app sits idle.

## Structure

```
Sources/DefaultBrowser/
  main.swift              # Bootstrap (.accessory), forced dark mode + red accent, headless flags
  AppDelegate.swift       # Status item, panel, app menu, the update checker's start
  MenuBarPanel.swift      # The menu bar panel: surface, corner, placement, dismissal
  AppColors.swift         # Centralized brand color (AppColors.brand)
  ViewExtensions.swift    # .expandTapTarget()
  Models/Browser.swift
  Services/               # BrowserService, BrowserStore, BrowserOrderStore, UpdateChecker, ReorderMath, GlobeIcon, SVGRenderer, BrowserProbe, SelfTest, LayoutProbe, DragProbe
  Views/                  # PopoverContentView, BrowserList, BrowserRow, UpdatesBand, PanelState, AboutPanel, Components, DragGrip, DropLanding
tools/                    # the verify-*.mjs gate oracles
Resources/                # Info.plist, AppIcon.icns (the artwork), AppIcon.png (README preview), Screenshot.png (README panel capture)
```

`Resources/Screenshot.png` is the real menu bar panel, captured by `make readme-screenshot`: it
starts the built app with `--open-panel`, which prints the panel's window number, and captures that
window with `screencapture -l`. Nothing checks it against the UI, so retake it whenever the panel's
look changes. It already
outlived one redesign once, and a README that shows one UI above text describing another is worse
than no screenshot.

## Brand Book

This app follows the Imperator brand book at `~/Code/imperator/imperator-apps-brandbook/BRANDBOOK.md`.
`tools/verify-brand.mjs` enforces the parts that can be read from source; run it after touching any view.

Key rules:
- **Colors**: always `AppColors.brand`, never inline `Color(red: 0xa0/255, ...)` or bare `Color.accentColor`
- **Dark mode**: forced via `NSApp.appearance = NSAppearance(named: .darkAqua)` in main.swift
- **Accent override**: `UserDefaults.standard.set(0, forKey: "AppleAccentColor")` in main.swift
- **Menu bar panel**: 340pt wide, `NSVisualEffectView` with `.popover` material, and the content
  lays `.background(Color.black.opacity(0.15))` over it. Dismissal and Escape are the panel's own,
  not the delegate's: two monitors closing the same panel raced each other on the toggle
- **Buttons**: `PressedButtonStyle` in `Views/Components.swift`: full opacity, no hover state, 0.7 only while pressed (brandbook 7.1). `LaunchAtLoginToggle` does not dim either, and its row is held to 16pt (brandbook 7.2)
- **Rows carry no background at all**, 4pt apart. The list is inset 8pt at the sides and 6pt above and below, and a row pads 8 and 6, so its content sits 16pt from the panel edge and 12pt from the dividers like every band. 8pt between grip, icon and name as drawn: the icon's layout is pulled in by `BrowserRow.iconEdge` (1.5pt per side), the transparent edge a 20pt app icon carries (brandbook 7.5). No fill behind the default row and no hover
  fill on any row: the switch is the only thing that marks the default browser. The rows used to be filled `AppColors.brand` when active with an
  `AppColors.brand.opacity(0.1)` hover on the rest, which is three signals for one fact.
  `verify-row-layout.mjs` renders a row and samples what is painted behind it, so this is measured
  rather than grepped; `verify-brand.mjs` additionally forbids `.background(`, `onHover` and
  `AppColors.brand` in `BrowserRow.swift` so the shapes cannot come back
- **Row switch**: brandbook 7.5 has two kinds of row: a row with tools at its right marks the active
  one with a radio mark at its left (CRT Overlay's presets); this row has nothing at its right and
  keeps the switch there. `BrowserRow.indicator` is `BrandSwitch`, the same type the footer and the UPDATES
  band use. It takes a `label`, which `labelsHidden()` keeps off screen but leaves on the control:
  it was `Toggle("")` for several releases, so VoiceOver got one unnamed "switch" per browser.
  The macOS 27 switch claims 54x24 in layout and `scaleEffect(0.55)` shrinks only the drawing, so
  it leaves 12.15pt empty on each side. `bleed` pulls the layout box back by exactly that, by
  negative padding, so a row's switch lands on the row's padding (the measured gap is 8pt) and the
  row is as tall as its content. **Never a `.frame`**: the brandbook forbids it and it clips the
  hit area. Where a label sits beside the switch, in the footer, `bleed` is off, the switch scales from its
  leading edge (`anchor: .leading`) with 8pt spacing so the gap to the label is 8pt as drawn (it was
  18.5pt from the centre), and `LaunchAtLoginToggle` holds the row to 16pt (brandbook 7.2), so the
  footer is 40pt like every Imperator footer (12 + 16 + 12). The row's switch is
  `allowsHitTesting(false)`: the row is the control, so it never takes a click of its own, which
  also rules out switching the default browser off, something macOS does not allow. Nothing in the
  app changes the cursor: every hovered element keeps the macOS default arrow
- **Reordering is in the panel**: §7.18, Apple's own drag to reorder: `.reorderable()` on the rows
  and `.reorderContainer(for: Browser.self)` on the stack in a `ScrollView` (`BrowserList`), never a
  `List` with `.onMove` and never a gesture built by hand (Goran, 2026-12-20). The grabbed row lifts
  and the others slide live; SwiftUI hands over the move once, on the drop, and the app writes it
  once, and `DropLanding` glides the dropped row into its place (private API, §7.18). A click on a
  row switches the default browser and a drag never does, which `--drag-probe`
  proves with real mouse events: they move the pointer while it runs. `ReorderMath` holds the
  keyboard moves, asserted by `--self-test`, and the dropped move's apply, which only the drag probe
  proves, end to end. `tools/verify-reorder.mjs` gates the shape and `verify-panel-drag.mjs` runs the
  real thing
- **Drag grip**: `DragGrip`, the drawn two-by-three dot glyph, never `line.3.horizontal`. It has
  **no hover state** and sits at `.secondary` constantly, the grey of the band labels such as
  UPDATES (brandbook 7.18, decided 2026-12-19)
- **No Settings window.** It held three things. The browser order moved into the panel. Scanning
  is gone, because the panel rescans on every open. Reset Order is a right-click on the list
  (`.contextMenu`), the one thing that would otherwise have lost its home. Because the app has no
  settings window, brandbook 7.4 puts the update rows in the panel behind an `UPDATES` accordion;
  an app that has a settings window draws no accordion
- **UPDATES band** (`UpdatesBand`): last band of the body, between the content and the footer's
  divider. Collapsed by default, header label `.secondary` always, chevron at the trailing edge, and **no animation at all**: the panel resizes its window
  instantly, so an animated reveal opens the window around an empty gap. It opens itself, once per
  launch, the first time a status becomes `.available`, and that is not optional: with
  notifications denied it is the only place an update shows. Every band is 12pt above and below
  (brandbook 4.1, 7.4): 12 above the label, 12 below a closed label, and 12 from the last row to the
  divider when open. Its heights are constants because the window is sized from
  them, and `verify-panel-layout.mjs` fails when they drift from the layout. **Deliberate deviation**:
  brandbook 7.4 turns the label brand red while an update waits. Brand red is about 1.7:1 on this
  surface, far under the 4.5:1 small text needs, and the owner asked for it neutral, so the band
  has no red; `verify-updates.mjs` fails if it comes back
- **The store shows a new default immediately**, before the LaunchServices call returns, and
  `refresh()` puts the real handler back if the call fails. The round trip is 2 to 4 seconds and has
  been measured over 15, so waiting left the row the user had just switched on sitting visibly off
- **Cryptex symlinks**: `Browser.icon` resolves symlinks before reading the icon, and the setter maps
  the Cryptex path back to `/Applications/Safari.app` (§22)
- **SPM note**: asset catalogs do not compile under SPM, so there is no asset catalog here. The red
  accent comes from the UserDefaults override and the menu bar icon is rendered from SVG data
- **App icon deviation**: §16.2 asks for a dark background with a red accent. The shipped
  `AppIcon.icns` is a black squircle with a white sigil over a thin globe grid, supplied as finished
  artwork rather than generated, so it is the one place the family palette is not followed
- **Header glyph**: §9.1 now asks for the app's own glyph at 16pt, template rendered, left of the
  name, and the header has it. The globe is drawn 0.5pt inside its image on each side, so it is
  pulled out by `.padding(.horizontal, -0.5)`: 16pt from the panel edge and 8pt from the name as drawn. The status bar glyph is still 14pt like Imperator AirDrop; §8.1 says
  18pt, which no sibling follows

## Concurrency

The target builds with the house Swift settings, what Xcode 27 gives a new app, in
Swift 6 mode (brandbook, Toolchain and SDK): `swiftLanguageMode(.v6)`,
`defaultIsolation(MainActor.self)`, `NonisolatedNonsendingByDefault`,
`InferIsolatedConformances` and `MemberImportVisibility`. Everything is
`@MainActor` unless it says otherwise, which is what makes Swift 6 cheap here: the
only thing that blocked the language mode was a plain static image cache in
`GlobeIcon`. Do not drop back to `.v5` to silence a new diagnostic. Each one the
Swift 6 migration produced was a real main-thread assumption that was not written
down:

- `BrowserService.makeDefault` is `async`. The nested-callback version captured a
  non-Sendable closure inside AppKit's own `@Sendable` completion handler, and
  hopped back to the main queue by hand at three separate exits
- `BrowserStore` confirms a switch with a cancellable `Task` rather than a
  self-rescheduling `DispatchWorkItem`. A second switch cancels the first poll,
  so two polls cannot both write `errorMessage`
- `MenuBarPanel` uses `isolated deinit`. A plain deinit is nonisolated and cannot
  touch the monitor handles, which are `Any?` and therefore not Sendable

What runs off the main thread says so. A closure the compiler takes for main actor
code and a framework calls on another thread compiles cleanly and traps when it runs:

- `SVGRenderer`, `SVGPathParser` and the path scanner are `nonisolated`. NSImage
  may call the drawing handler `SVGRenderer.render` builds on whatever thread draws
  the image (NSImage.h). As main actor code that handler trapped in
  `dispatch_assert_queue` when the globe was drawn on a background thread
  (measured 2026-12-20); nonisolated, it draws
- `LaunchAtLogin.readStatus()` is `@concurrent`: under
  `NonisolatedNonsendingByDefault` a plain `nonisolated async` function runs on its
  caller's actor, which here is the main actor
- The notification delegate methods in `UpdateChecker` are `nonisolated` and hop to
  the main actor for the one thing they change

`tools/verify-modern.mjs` gates the language mode, the absence of
`ObservableObject`, and the shape of the confirmation poll.

## The update check

`UpdateChecker` is the brandbook's `UPDATE-CHECKER.md` with three strings changed (repo slug, app
name, User-Agent name) and nothing else, so a fix to it moves between the apps by copying the file.
Once a day it makes one `GET` to `api.github.com/repos/goranimperator/imperator-defaultbrowser/releases/latest`
and compares the tag with the running version numerically. It sends nothing but the app's name and
version, as the User-Agent. The notification permission is asked only when there is an update to
report, a link opens only if it is an `https://github.com` page, and installing stays manual because
the app is not notarized.

The update check is deliberate network code. Do not remove it as network code nobody asked for, and
do not widen what it sends. `tools/verify-updates.mjs` pins the request, the headers, the permission
timing and the link restriction, and checks that the README says the same.

It only works while the repo is public and release tags are `v` plus the version (`vX.Y.Z` or
`vX.Y.Z.W`). Overwriting a release
briefly makes `releases/latest` point at the previous one or answer 404, which the checker treats as
a failed check and retries within the hour.

## Measuring the rendered UI

`--measure-row` renders the real `BrowserRow` through `NSHostingView` and prints
the switch's geometry; `tools/verify-row-layout.mjs` asserts on it. `--measure-panel` does the
same for the whole panel in fourteen states (one row to twelve, UPDATES open or closed, an error
banner, each update status) and for the footer next to a literal copy of the brandbook's own;
`tools/verify-panel-layout.mjs` asserts that the height the app computes is the height SwiftUI lays
out and that the footer matches the brandbook's. The panel window is sized from constants, so a
constant that drifts from the layout opens it clipped or with a gap, and nothing else notices.

`--open-panel` opens the panel at launch so a script can capture it: the status item cannot be
clicked from outside without Accessibility access. `--drag-probe` drags rows in the real panel with
real mouse events, against fake browsers, a recorder in place of the switch, and the scratch
directory in `IMPERATOR_STATE_DIR`, so it cannot touch the default browser or the saved order. It is
compiled only into the probe build (`make probes`, `#if PROBES`, written to `build/probes`), never
into a release, because it drives the real pointer; without `IMPERATOR_STATE_DIR` it refuses to
start. `verify-hygiene.mjs` reads the release binary's symbols to prove the probe is not in it.

Measure the **bundled** binary, never `.build/release`. AppKit draws the
generation of a control named by the sdk field in `LC_BUILD_VERSION`, and SwiftPM
stamps that with the deployment target, so the same `Toggle` is 42x25 under an
sdk 14.0 stamp and 54x24 under the sdk 27 the Makefile applies. The gate refuses
a binary whose sdk equals its minos, because measuring an unstamped build once
produced a confident wrong answer that moved the switch 3.3pt the wrong way.

## Conventions

- `defaultIsolation(MainActor.self)` makes `@MainActor` the default. The explicit
  `@MainActor` on store and delegate classes predates it and stays; what is worth
  writing now is `nonisolated` or `@concurrent` on what runs off the main thread
- Bundle identifiers are never compared with `==`. Use `Browser.hasBundleID(_:)` or
  `BrowserStore.isDefault(_:)`, because LaunchServices does not always echo an identifier back in
  the case the app's Info.plist spells it
- No em dashes or en dashes anywhere. `tools/verify-hygiene.mjs` fails the build on one
- English only in filenames, comments, UI strings, and file content
- Commit messages in English
- No new libraries or patterns without checking the existing codebase first
- No third-party icon data ships in the app, so the README has no Third-party section. Add one
  again if icon paths from another set are ever copied in
