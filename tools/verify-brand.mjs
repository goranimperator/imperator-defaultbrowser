#!/usr/bin/env node
// Checks the brand book rules that can be read straight out of the source.
// Section numbers refer to imperator-apps-brandbook/BRANDBOOK.md.

import { readFileSync, readdirSync, statSync } from "node:fs";
import { execFileSync } from "node:child_process";
import path from "node:path";

const repoRoot = path.resolve(import.meta.dirname, "..");
const sourceDir = path.join(repoRoot, "Sources", "DefaultBrowser");
const plist = path.join(repoRoot, "Resources", "Info.plist");

function swiftFiles(dir) {
  return readdirSync(dir).flatMap((entry) => {
    const full = path.join(dir, entry);
    if (statSync(full).isDirectory()) return swiftFiles(full);
    return full.endsWith(".swift") ? [full] : [];
  });
}

const files = swiftFiles(sourceDir);
const sources = new Map(files.map((file) => [path.relative(repoRoot, file), readFileSync(file, "utf8")]));
const allSource = [...sources.values()].join("\n");

function plistValue(key) {
  return execFileSync("/usr/libexec/PlistBuddy", ["-c", `Print :${key}`, plist], {
    encoding: "utf8",
  }).trim();
}

const failures = [];

function require(condition, message) {
  if (!condition) failures.push(message);
}

// §14.2 method 3: no bare accent colour anywhere. Comments are stripped first so
// documenting the rule does not trip it.
function stripComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
}

export function findBareAccentColor(text) {
  return /\baccentColor\b/.test(stripComments(text));
}

for (const [file, text] of sources) {
  if (findBareAccentColor(text)) {
    failures.push(`§14.2 bare accentColor in ${file}`);
  }
}

// Control for that negative assertion: the same check has to fire on a known bad line.
if (!findBareAccentColor(".tint(.accentColor)")) {
  failures.push("control failed: the accentColor check does not fire on a bare accentColor use");
}
if (findBareAccentColor("// never use Color.accentColor\n.tint(AppColors.brand)")) {
  failures.push("control failed: the accentColor check fires on a comment");
}

// §14.1 forced dark mode and §14.2 method 2 accent override, both at launch.
const mainSwift = sources.get("Sources/DefaultBrowser/main.swift") ?? "";
require(
  mainSwift.includes("NSAppearance(named: .darkAqua)"),
  "§14.1 main.swift does not force dark appearance"
);
require(
  mainSwift.includes('UserDefaults.standard.set(0, forKey: "AppleAccentColor")'),
  "§14.2 main.swift does not override the system accent colour"
);

// §2.6 the brand colour is defined once, as the brand book's hex.
const colors = sources.get("Sources/DefaultBrowser/AppColors.swift") ?? "";
require(
  colors.includes("0xa0/255.0") && colors.includes("0x18/255.0"),
  "§2.6 AppColors.brand is not #A01818"
);

// §5.1 panel width, §6.1 surface and dismissal.
require(
  allSource.includes("static let panelWidth: CGFloat = 340") &&
    allSource.includes(".frame(width: Self.panelWidth)") &&
    allSource.includes("MenuBarPanel(content: contentView, width: PopoverContentView.panelWidth)"),
  "§5.1 menu bar panel is not 340pt wide"
);
require(
  allSource.includes("Color.black.opacity(0.15)"),
  "§6.1 menu bar panel background is not black at 15%"
);

// §6.1 used to be satisfied by NSPopover's own .transient behaviour. The panel
// is drawn by the app now, so the same three promises are checked against
// MenuBarPanel: it is the system popover material, it dismisses on a click
// outside, and it closes on Escape.
const menuBarPanel = sources.get("Sources/DefaultBrowser/MenuBarPanel.swift") ?? "";
require(menuBarPanel !== "", "§6.1 MenuBarPanel.swift is missing");
require(
  menuBarPanel.includes("container.material = .popover"),
  "§6.1 the panel surface is not the system popover material"
);
require(
  menuBarPanel.includes("addGlobalMonitorForEvents"),
  "§6.1 the panel has no click-outside dismissal"
);
require(
  menuBarPanel.includes("event.keyCode == 53"),
  "§6.1 the panel does not close on Escape"
);

// The corner is the whole reason the panel exists. The number is measured, and
// MenuBarPanel.swift carries the measurement; this only catches it being
// changed by hand without one.
require(
  /static let cornerRadius: CGFloat = 16\.75\b/.test(menuBarPanel) &&
    menuBarPanel.includes("cornerCurve = .continuous"),
  "§6.1 MenuBarPanel's corner is not the measured 16.75pt continuous of macOS 27.3"
);

// Nothing may go back to NSPopover: it draws 26.25pt from an sdk 27.0 binary
// and 9.5pt from an sdk 14.0 one, and exposes no radius to set.
require(
  !/\bNSPopover\b/.test(stripComments(allSource)),
  "§6.1 an NSPopover is back; the menu bar panel has to stay app-drawn"
);

// Control for that negative assertion: it has to fire on the thing it forbids,
// and not on the comments in MenuBarPanel.swift that explain why it is gone.
if (!/\bNSPopover\b/.test(stripComments("let popover = NSPopover()"))) {
  failures.push("control failed: the NSPopover check does not fire on a real use");
}
if (/\bNSPopover\b/.test(stripComments("// NSPopover draws its own frame and gives no way to set the radius"))) {
  failures.push("control failed: the NSPopover check fires on a comment");
}

// §8.1 status bar item.
require(
  allSource.includes("NSStatusItem.squareLength"),
  "§8.1 status item does not use squareLength"
);
require(allSource.includes("image.isTemplate = true"), "§8.1 status bar icon is not a template image");

// §9.1 header is the app name with no trailing controls, §9.2 footer order.
const popover = sources.get("Sources/DefaultBrowser/Views/PopoverContentView.swift") ?? "";
require(
  popover.includes('Text("Imperator DefaultBrowser")') && popover.includes(".font(.headline)"),
  "§9.1 popover header does not show the app name as .headline"
);
require(
  popover.indexOf("LaunchAtLoginToggle()") < popover.indexOf('Text("Quit")'),
  "§9.2 footer does not put Open at Login left of the actions"
);
require(
  popover.includes(".padding(.horizontal, 16)") && popover.includes(".padding(.vertical, 12)"),
  "§4.1 header padding is not H:16 V:12"
);
require(popover.includes(".padding(.vertical, 12)") && !popover.includes(".padding(.vertical, 10)"), "§4.1 footer padding is not V:12 (every band is 16 by 12)");

// §7.5 rows. The switch is the only marker of the default browser: no fill
// behind the active row, and no hover fill on any row. The rules these replaced
// required a brand red fill and a red-tinted hover, which is three signals for
// one fact on a list of three rows.
//
// The fill itself is asserted by measurement in verify-row-layout.mjs, which
// renders the row and samples what is painted. These checks keep the shapes
// that produce it from coming back, because a reinstated .background would be
// a passing diff against that gate only until someone also edited the probe.
const row = stripComments(sources.get("Sources/DefaultBrowser/Views/BrowserRow.swift") ?? "");
require(row.length > 0, "BrowserRow.swift is missing");
require(
  !/\.background\s*\(/.test(row),
  "§7.5 a row carries a background again: the switch is the only default marker"
);
require(
  !row.includes("onHover"),
  "§7.5 a row has a hover state again: rows do not light up under the pointer"
);
require(
  !row.includes("AppColors.brand"),
  "§7.5 a row paints itself brand red again"
);

// Controls for those three negative assertions: each has to fire on the shape
// it forbids, or all three would pass on any file at all.
for (const [shape, label] of [
  [".background(\n RoundedRectangle(cornerRadius: 6)\n .fill(AppColors.brand)\n)", "background"],
  [".onHover { isHovered = $0 }", "onHover"],
  ["AppColors.brand.opacity(0.1)", "AppColors.brand"],
]) {
  const fires =
    (label === "background" && /\.background\s*\(/.test(shape)) ||
    (label === "onHover" && shape.includes("onHover")) ||
    (label === "AppColors.brand" && shape.includes("AppColors.brand"));
  if (!fires) {
    failures.push(`control failed: the ${label} check does not fire on the shape it forbids`);
  }
}

// Every switch carries an accessible name. It was Toggle("") for several
// releases, so a switch that is the only actionable control in a row reached
// VoiceOver as one unnamed "switch" per browser. Checked on every construction in
// the app, not on the two files that happened to hold one then.
const switchUses = [...sources.entries()]
  .filter(([path]) => path !== "Sources/DefaultBrowser/Services/LayoutProbe.swift")
  .flatMap(([path, text]) =>
    [...stripComments(text).matchAll(/BrandSwitch\(([^)]*)/g)].map((m) => ({ path, args: m[1] }))
  );
require(switchUses.length >= 3, `expected at least 3 BrandSwitch uses (row, footer, updates), found ${switchUses.length}`);
for (const use of switchUses) {
  require(/^\s*label:/.test(use.args), `§7.2 a BrandSwitch in ${use.path} is built without an accessible label`);
}
if (/^\s*label:/.test("isOn: $x")) {
  failures.push("control failed: the label check accepts a switch built without one");
}

// §9.1 the header carries the app's own glyph at 16pt, template rendered, left of
// the name. It was 14pt, and the brandbook once said the header had no icon at all.
const headerCode = stripComments(popover);
require(
  headerCode.includes("GlobeIcon.statusBarImage(size: 16)") &&
    headerCode.includes(".renderingMode(.template)") &&
    headerCode.includes(".frame(width: 16, height: 16)"),
  "§9.1 the header glyph is not the app's own at 16pt, template rendered"
);

// §9.2 the footer: Open at Login on the left, the actions on the right, 16 by 10.
// Settings is not one of them: this app has no settings window.
const footerCode = headerCode.slice(headerCode.indexOf("struct PanelFooter"));
require(
  footerCode.indexOf("LaunchAtLoginToggle()") < footerCode.indexOf("Spacer()") &&
    footerCode.indexOf("Spacer()") < footerCode.indexOf('Text("About")') &&
    footerCode.indexOf('Text("About")') < footerCode.indexOf('Text("Quit")'),
  "§9.2 the footer is not Open at Login, a Spacer, then the actions"
);
require(
  footerCode.includes(".padding(.horizontal, 16)") && footerCode.includes(".padding(.vertical, 12)"),
  "§9.2 the footer padding is not 16 across and 12 above and below"
);
require(!footerCode.includes("Settings"), "§9.2 a Settings button is back in a footer with no settings window to open");

// §7.2 toggle spec. One switch type, used by both the row and the footer, so
// the two cannot drift apart.
const components = sources.get("Sources/DefaultBrowser/Views/Components.swift") ?? "";
require(
  components.includes(".toggleStyle(.switch)") &&
    components.includes("static let scale: CGFloat = 0.55") &&
    components.includes(".scaleEffect(Self.scale, anchor: anchor)") &&
    components.includes("var tint: Color = AppColors.brand") &&
    components.includes(".tint(tint)"),
  "§7.2 BrandSwitch does not follow the switch spec"
);

// Every switch in the app is that one type. A second raw `.switch` Toggle
// somewhere else is how the row and the footer drifted apart before.
const rawSwitches = Object.entries(Object.fromEntries(sources))
  .filter(([path, text]) =>
    path !== "Sources/DefaultBrowser/Views/Components.swift" &&
    // LayoutProbe copies the brandbook's own footer literally, raw Toggle
    // included, to measure ours against it. That copy is the reference, not a
    // second switch of the app's.
    path !== "Sources/DefaultBrowser/Services/LayoutProbe.swift" &&
    stripComments(text).includes(".toggleStyle(.switch)")
  )
  .map(([path]) => path);
require(
  rawSwitches.length === 0,
  `§7.2 a switch is built outside BrandSwitch: ${rawSwitches.join(", ")}`
);

// §7.2 the layout box. scaleEffect scales only what is drawn, and the switch
// claims 54x24 in layout, so it keeps a box wider and taller than its drawing.
// Brandbook: "Toggles carry no .frame". What fixes the row, where the switch is
// the last thing, is negative padding by the empty margin (`bleed`), which moves
// the layout box and leaves the hit area alone, the way Imperator MenuBarFolders
// does it. The footer takes no bleed: it keeps the full 24pt box, held to 16pt by
// LaunchAtLoginToggle, which makes every Imperator footer 40pt, and it scales from
// its leading edge so the gap to its label is 8pt as drawn. This app once framed the switch instead,
// shrinking its footer to 35pt, so both halves are pinned.
//
// The bearings are derived from the claimed size and the scale rather than typed
// in, so a literal cannot drift from the scale it is meant to match. The geometry
// itself is asserted by measurement in verify-row-layout.mjs and
// verify-panel-layout.mjs.
const switchBody = components.slice(
  components.indexOf("struct BrandSwitch"),
  components.indexOf("struct LaunchAtLoginToggle")
);
const switchCode = stripComments(switchBody);
require(
  switchCode.includes("static let unscaled = CGSize(width: 54, height: 24)") &&
    /static let sideBearing: CGFloat = \(unscaled\.width - unscaled\.width \* scale\) \/ 2/.test(switchCode) &&
    /static let verticalBearing: CGFloat = \(unscaled\.height - unscaled\.height \* scale\) \/ 2/.test(switchCode) &&
    switchCode.includes(".padding(.trailing, bleed ? -Self.sideBearing : 0)") &&
    switchCode.includes(".padding(.vertical, bleed ? -Self.verticalBearing : 0)"),
  "§7.2 BrandSwitch does not pull its layout box back by derived bearings"
);
require(
  !/\.frame\s*\(/.test(switchCode),
  "§7.2 BrandSwitch carries a .frame: toggles carry none, and a frame clips the hit area"
);
require(
  /BrandSwitch\(label: "Open at Login", isOn: \$isEnabled, bleed: false, anchor: \.leading\)/.test(stripComments(components)),
  "§9.2 the footer switch bleeds: it must keep the full 24pt box so the footer is 44pt"
);

// Controls for the three assertions above: each has to fire on the shape it forbids.
if (/\.frame\s*\(/.test("Toggle(\"\", isOn: $x).frame(width: 36, height: 20)") === false) {
  failures.push("control failed: the no-frame check does not fire on a framed toggle");
}
if (
  /BrandSwitch\(label: "Open at Login", isOn: \$isEnabled, bleed: false\)/.test(
    'BrandSwitch(label: "Open at Login", isOn: $isEnabled)'
  )
) {
  failures.push("control failed: the footer-bleed check accepts a footer switch that bleeds");
}

// §10 About panel.
const about = sources.get("Sources/DefaultBrowser/Views/AboutPanel.swift") ?? "";
require(
  about.includes("width: 300, height: 260"),
  "§10.2 About panel is not 300x260pt"
);
require(
  about.includes("Calendar.current.component(.year, from: Date())"),
  "§10.4 About panel hardcodes the copyright end year"
);

// §15 identity, §17.2 app type.
require(plistValue("CFBundleName") === "Imperator DefaultBrowser", "§15.2 CFBundleName is wrong");
require(
  plistValue("CFBundleDisplayName") === "Imperator DefaultBrowser",
  "§15.2 CFBundleDisplayName is wrong"
);
require(
  plistValue("CFBundleIdentifier") === "com.goranimperator.ImperatorDefaultBrowser",
  "§15.3 bundle identifier does not follow com.goranimperator.Imperator[AppName]"
);
require(plistValue("LSUIElement") === "true", "§17.2 LSUIElement is not true");
require(plistValue("LSMinimumSystemVersion") === "14.0", "§17.2 minimum system version is not 14.0");
require(
  plistValue("NSHumanReadableCopyright").includes("Goran Imperator"),
  "§10.4 NSHumanReadableCopyright is missing"
);
require(
  allSource.includes('ProcessInfo.processInfo.setValue("Imperator DefaultBrowser", forKey: "processName")'),
  "§15.2 process name is not set"
);

if (failures.length > 0) {
  for (const failure of failures) console.error(`FAIL ${failure}`);
  process.exit(1);
}

console.log(`checked ${sources.size} Swift files and Info.plist against the brand book`);
console.log("BRAND_OK");
