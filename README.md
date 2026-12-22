<p align="center">
  <img src="Resources/AppIcon.png" width="128" height="128" alt="Imperator DefaultBrowser app icon">
</p>

<h1 align="center">Imperator DefaultBrowser</h1>

<p align="center">
  Switch the default web browser from the menu bar. Every installed browser gets its
  own row; click one and it takes over http and https.
</p>

<p align="center">
  <img src="Resources/Screenshot.png" width="340" alt="The menu bar panel listing Safari, Google Chrome and Firefox, each with a switch. Google Chrome's switch is on, in brand red.">
</p>

## Requirements

Requires macOS 27.3 or later, Apple silicon. Built and tested on macOS 27.3.

The build stamps the installed SDK into the binary separately from its minimum. AppKit decides which
generation of a control to draw from the SDK a binary reports, not from the macOS it is running on,
so the stamp follows each Xcode upgrade instead of the minimum.

Install at your own risk. The app is not notarized and carries no Apple Developer signature, so
macOS cannot vouch for it. It is provided as is, with no warranty, under the
[MIT license](LICENSE).

## Install

Download the latest zip from
[Releases](https://github.com/goranimperator/imperator-defaultbrowser/releases), unzip, and move
`Imperator DefaultBrowser.app` to `/Applications`.

The app is signed with a self-signed certificate and is not notarized, so Gatekeeper blocks the
first launch. Clear the quarantine flag:

```bash
xattr -dr com.apple.quarantine "/Applications/Imperator DefaultBrowser.app"
```

Or open the app once and choose **Done**. Then open **System Settings > Privacy & Security**, scroll
down and choose **Open Anyway**. Right-clicking the app and choosing **Open** no longer gets past
Gatekeeper.

There is no Dock icon. The app lives in the menu bar behind a globe glyph.

## Use

Click the globe in the menu bar. The panel lists every installed browser, one per row, each with
a switch on the right. The switch that is on, in brand red, marks the current default. Click any
other row and it becomes the default browser for http and https. LaunchServices needs a couple of
seconds to propagate the change; the row updates straight away and the app verifies in the
background.

The panel is drawn by the app rather than by `NSPopover`, which is what lets it carry the corner
macOS 27.3 draws on its own menu bar panels: 16.75 points, continuous, measured off Control Centre's
Sound panel. There is no arrow and no open or close animation, because the system's own menu bar
panels have neither. The panel closes when you click outside it, press Escape, or switch to another
app, for example with Cmd-Tab.

**Reordering.** Drag a row to put the browsers in the order you want. The row you grab lifts and
follows the pointer while the others slide out of its way, so the drop only confirms what is already
on screen. When you let go, the row glides into its place. The glide uses a private part of SwiftUI:
if a later macOS changes it, the row jumps into place instead. The order is saved to `~/Library/Application Support/ImperatorDefaultBrowser/order.json`.
Right-click the list and choose **Reset Order** to go back to alphabetical. Rows can also be moved
from the keyboard: VoiceOver exposes **Move Up** and **Move Down** on every row.

A drag never changes the default browser. Only a click does.

There is no Settings window. The panel rescans every time it opens, so there is no button for that
either.

**Updates.** Once a day the app asks GitHub whether a newer release is out. The **UPDATES** band
above the footer holds the switch for that check and a **Check Now** button, and stays closed until
there is something to report: when a newer version turns up it opens by itself and shows
**Download**, which opens the release page. There is one macOS notification per version too.

Updating is still by hand. The app is not notarized, so a downloaded update meets Gatekeeper exactly
like the first install did: choose **Done**, then run the `xattr` command from Install again. Type
it rather than pasting it from a chat window, because a pasted line can come out with curly quotes
and `xattr` then answers "No such file".

## Permissions and network

No Accessibility, Input Monitoring, or Automation grants, and no `NSUsage` keys. The app asks
LaunchServices which apps handle http and https, reads their bundles for names and icons, and asks
LaunchServices to change the handler.

**Network: one request a day.** The update check is one `GET` to
`api.github.com/repos/goranimperator/imperator-defaultbrowser/releases/latest`. It sends nothing but
the app's name and version, as the `User-Agent` GitHub requires. No telemetry, no analytics, nothing
about you. Turn it off with the switch in the **UPDATES** band. **Check Now** still runs with the
switch off, because pressing it is an explicit request. A link from the response is only opened if
it is an `https://github.com` page.

**Notifications.** macOS asks for permission the first time there is an update to report, never at
launch. Say no and nothing is lost: the **UPDATES** band still opens itself and shows the update.

**Open at Login** in the panel footer calls `SMAppService.mainApp.register()`, which adds the app to
Login Items in System Settings. Turning the toggle off unregisters it.

## What counts as a browser

An app is listed when it handles **both** `http` and `https`, declares those schemes in its
`CFBundleURLTypes`, and lives in a real application directory: `/Applications`,
`/System/Applications`, `/System/Library/CoreServices`, `~/Applications`, or the Cryptex mount that
holds Safari on macOS 15 and later.

That last rule matters more than it sounds. LaunchServices also registers the throwaway browsers
that Playwright, Puppeteer and Selenium unpack into `~/Library/Caches` and `~/.cache`, and those
would otherwise show up as something to switch to.

## How the switch works

`NSWorkspace.setDefaultApplication(at:toOpenURLsWithScheme:)` is tried first, but on macOS 14 and
later it refuses to let one app hand the browser role to another and returns
`NSCocoaErrorDomain 256`, "The file couldn't be opened." So the app falls back to
`LSSetDefaultHandlerForURLScheme`, deprecated since macOS 12 and still the only call that moves the
role. Setting either scheme moves both. Either way the app confirms the result by re-reading the
default rather than trusting the return value, and surfaces an error in the panel if the change
never landed.

Bundle identifiers are compared case-insensitively throughout, because LaunchServices does not
always echo one back in the case the app's own `Info.plist` spells it.

## Build

```bash
make install
```

Builds release with SPM, bundles as `.app`, codesigns with the self-signed `Imperator Dev` identity,
installs to `/Applications`, and launches. Other targets: `make run`, `make build`, `make probes`,
`make verify`, `make clean`.

Signing uses a stable identity rather than ad-hoc on purpose. The login item registration is keyed
to the bundle's designated requirement, and ad-hoc signing mints a new hash on every build, so each
update would look like a different app and drop the registration. Override it for a throwaway
build:

```bash
make build CODESIGN_IDENTITY=-
```

## Verify

```bash
make verify
```

Runs every runnable acceptance gate from [GATES.md](GATES.md): code signature, browser discovery,
default detection, ordering, brand book compliance, launch smoke test, app icon, pure-logic
self-test, repository hygiene, the packaged release, the SDK stamp, the reorder gesture, the
rendered row geometry, the panel's layout against the brandbook's, a scripted drag through the real
panel, the update checker's contract and the Swift 6 settings. It quits any running instance first,
because the launch smoke test needs the field clear. Three gates are deliberately manual: the live
default-browser switch, because it mutates a real system setting, how the rendered UI looks, and the
update check against the real GitHub release.

The same gates with their recorded evidence, through the ledger:

```bash
node ~/.claude/skills/unlazy/scripts/gate-check.mjs GATES.md
```

The binary carries a few headless flags the checks use, and they are handy on their own:

```bash
.build/release/DefaultBrowser --self-test
```

```bash
.build/release/DefaultBrowser --list-browsers
```

```bash
.build/release/DefaultBrowser --list-handlers-raw
```

```bash
"build/Imperator DefaultBrowser.app/Contents/MacOS/DefaultBrowser" --measure-row
```

```bash
"build/Imperator DefaultBrowser.app/Contents/MacOS/DefaultBrowser" --set-default com.apple.Safari
```

```bash
"build/Imperator DefaultBrowser.app/Contents/MacOS/DefaultBrowser" --measure-panel
```

```bash
IMPERATOR_STATE_DIR=/tmp/imperator-probe "build/probes/Imperator DefaultBrowser.app/Contents/MacOS/DefaultBrowser" --drag-probe
```

```bash
open -n "build/Imperator DefaultBrowser.app" --args --open-panel
```

`--set-default` has to run from inside the signed bundle so LaunchServices sees a real app identity,
and it changes a real system setting. `--self-test` reads and changes nothing.

`--open-panel` opens the panel a second after launch, so a script can capture it: the status item
cannot be clicked from outside without Accessibility access.

`--drag-probe` drags rows in the real panel and checks that a drag reorders and saves, that it
never switches the default, and that a plain click does. It exists only in the probe build that
`make probes` writes to `build/probes`, never in a release. Its drags are real mouse events through
the window server, so the pointer moves while it runs. It runs against four fake browsers, a
recorder in place of the switch, and the scratch directory in `IMPERATOR_STATE_DIR`, and refuses to
start without one, so it cannot touch your default browser or your saved order.

`--measure-row` and `--measure-panel` render the real views offscreen and print their geometry.
Run them from the bundled binary rather than `.build/release`: AppKit draws the generation of a
control named by the sdk field in `LC_BUILD_VERSION`, which only `make build` stamps, and the
switch is a different size under each.

## Release

Build a zip without touching git or the remote:

```bash
make dist VERSION=x.y.z
```

The version is stamped into the built bundle rather than into the source, so a test zip reports the
version it would ship as without dirtying the working tree.

Cut a full release. This bumps `Resources/Info.plist`, commits, tags `vx.y.z`, pushes, and publishes
a GitHub release with the zip attached:

```bash
make release VERSION=x.y.z
```

Everything that could go wrong is checked before anything changes: the working tree clean, the
branch `main`, the version `x.y.z` or `x.y.z.w` and newer than the last tag, `gh` signed in, and
neither the tag nor the release may already exist. The `check-version` and `release` targets live
in `imperator.mk`, the release part every Imperator app shares. That
pre-flight matters because `release` commits before it tags, so a tag collision discovered late
would leave a `Release vX` commit with nothing pointing at it.

Tags are `v` plus the version (`vx.y.z`, or `vx.y.z.w` for a small fix); the release title
carries the app name.
`CFBundleShortVersionString` comes from `VERSION`, and `CFBundleVersion` from
`git rev-list --count HEAD`, so neither is ever edited by hand. Editing `Info.plist` invalidates the
signature, so both `dist` and `release` re-sign the bundle afterwards.

```bash
make readme-screenshot
```

Replaces `Resources/Screenshot.png` with the real panel, captured from its own window. Nothing is
switched or saved. The terminal that runs it needs Screen Recording permission.

Run `make verify` first, and confirm the three manual gates still hold.

## Layout

| Path | Role |
|------|------|
| `Package.swift` | SwiftPM manifest: tools 6.4, macOS 27.3 minimum, and what Xcode 27 gives a new app in Swift 6 mode: Swift 6, `defaultIsolation(MainActor.self)`, `NonisolatedNonsendingByDefault`, `InferIsolatedConformances`, `MemberImportVisibility` |
| `Sources/DefaultBrowser/main.swift` | Entry point, `.accessory` activation policy, forced dark mode, headless flags |
| `Sources/DefaultBrowser/AppDelegate.swift` | Status item, panel, app menu with Cmd+Q, the update checker's start |
| `Sources/DefaultBrowser/MenuBarPanel.swift` | The menu bar panel itself: surface, corner, placement, dismissal |
| `Sources/DefaultBrowser/AppColors.swift` | Brand colour |
| `Sources/DefaultBrowser/ViewExtensions.swift` | `.expandTapTarget()`, which makes a view's whole frame take the click |
| `Sources/DefaultBrowser/Models/Browser.swift` | One installed browser, plus case-insensitive identifier matching |
| `Sources/DefaultBrowser/Services/BrowserService.swift` | LaunchServices discovery, filtering, and the two-path setter |
| `Sources/DefaultBrowser/Services/BrowserStore.swift` | `@MainActor @Observable`, optimistic update and confirmation polling |
| `Sources/DefaultBrowser/Services/BrowserOrderStore.swift` | The saved order, as JSON in Application Support |
| `Sources/DefaultBrowser/Services/GlobeIcon.swift` | The menu bar glyph: a plain globe drawn from three strokes |
| `Sources/DefaultBrowser/Services/SVGRenderer.swift` | SVG path data to `NSBezierPath` |
| `Sources/DefaultBrowser/Services/BrowserProbe.swift` | Headless output for the verification flags |
| `Sources/DefaultBrowser/Services/SelfTest.swift` | Assertions over the pure logic, run by `--self-test` |
| `Sources/DefaultBrowser/Services/UpdateChecker.swift` | The daily GitHub release check and its notification |
| `Sources/DefaultBrowser/URL+FileSystemPath.swift` | `URL.fileSystemPath`: a path as the old `path` property gave it, decoded and with no trailing slash |
| `Sources/DefaultBrowser/Services/ReorderMath.swift` | How an order changes: the keyboard moves, and a dropped move applied to the list |
| `Sources/DefaultBrowser/Services/LayoutProbe.swift` | Rendered row and panel geometry, run by `--measure-row` and `--measure-panel` |
| `Sources/DefaultBrowser/Services/DragProbe.swift` | A scripted drag and click through the real panel, run by `--drag-probe` in the probe build only |
| `Sources/DefaultBrowser/Views/PopoverContentView.swift` | The panel's content: header, browser list, UPDATES band and footer, and the height the window opens at |
| `Sources/DefaultBrowser/Views/BrowserList.swift` | The browser list: Apple's drag to reorder, the VoiceOver moves, and **Reset Order** |
| `Sources/DefaultBrowser/Views/BrowserRow.swift` | One browser: grip, icon, name and switch |
| `Sources/DefaultBrowser/Views/DragGrip.swift` | The two-by-three dot grip at the left of a row |
| `Sources/DefaultBrowser/Views/DropLanding.swift` | Glides a dropped browser row into its place: gives the drag image the place's frame, through SwiftUI's private drop view (brandbook 7.18) |
| `Sources/DefaultBrowser/Views/UpdatesBand.swift` | The **UPDATES** band: the daily-check switch, **Check Now** and **Download** |
| `Sources/DefaultBrowser/Views/PanelState.swift` | What the panel and its window share: whether **UPDATES** is open |
| `Sources/DefaultBrowser/Views/Components.swift` | Shared controls: the pressed button style, the switch, and **Open at Login** |
| `Sources/DefaultBrowser/Views/AboutPanel.swift` | The About panel |
| `Resources/` | `Info.plist`, `AppIcon.icns`, and the `AppIcon.png` and `Screenshot.png` this README shows |
| `tools/` | The gate oracles behind `GATES.md` |

A SwiftPM executable with no dependencies. `LSUIElement` is true, so there is no Dock icon; the
status item is the entire interface.

Because SwiftPM does not compile asset catalogs, the menu bar icon cannot ship as an image asset. It
is stored as SVG path data, parsed at runtime, and rendered into a template `NSImage` so macOS tints
it for light and dark menu bars. The same reason is why the red accent comes from a `UserDefaults`
override rather than from an `AccentColor` asset.

`Resources/AppIcon.icns` is the app icon artwork itself and is checked in, so there is nothing that
generates it. `make icon` only copies the `.icns` 256px slice out to `Resources/AppIcon.png`, the
preview above. That slice goes in whole rather than scaled down: the README renders it at width
128, which is 256 physical pixels on a Retina display, so a smaller source would ship soft.

## License

[MIT](LICENSE) &copy; Goran Imperator
