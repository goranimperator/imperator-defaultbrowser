#!/usr/bin/env node
// Brand book 7.18. The browser list in the panel reorders with the house
// lift-and-slide gesture, not with a system drag session, and the Settings
// window that used to hold the reorder is gone.
//
// This is a shape check on the source, not a behaviour check: how a reorder
// feels cannot be read off a file. What it can catch is the regression that
// matters, someone reaching for `List` + `.onMove` again because it is three
// lines. That swap is invisible in review and only shows up when you drag a row
// and nothing moves until you let go.
//
// The arithmetic of where a dragged row lands is asserted for real by
// `--self-test` (tools/verify-selftest.mjs).

import { readFileSync, existsSync } from "node:fs";
import path from "node:path";

const repoRoot = path.resolve(import.meta.dirname, "..");

function read(relative) {
  const file = path.join(repoRoot, relative);
  return existsSync(file) ? readFileSync(file, "utf8") : "";
}

/// Line comments are where the forbidden shapes are named and explained, so a
/// naive `includes` on the source would match the prose that says not to use
/// them. Block comments carry the same risk.
function stripComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
}

const listPath = "Sources/DefaultBrowser/Views/BrowserList.swift";
const rowPath = "Sources/DefaultBrowser/Views/BrowserRow.swift";
const gripPath = "Sources/DefaultBrowser/Views/DragGrip.swift";
const list = read(listPath);
const listCode = stripComments(list);
const row = stripComments(read(rowPath));
const grip = read(gripPath);

const failures = [];

function require(condition, message) {
  if (!condition) failures.push(message);
}

require(list.length > 0, `${listPath} is missing`);
require(grip.length > 0, `${gripPath} is missing`);

// The forbidden shapes. 7.18: reordering inside a window never uses a system
// drag session; onDrag/onDrop/draggable are for moving items between windows.
for (const [shape, label] of [
  [".onMove", "a List .onMove reorder"],
  [".onDrag(", "an onDrag system drag session"],
  [".onDrop(", "an onDrop system drag session"],
  [".draggable(", "a draggable system drag session"],
  ["List(", "a List"],
]) {
  require(!listCode.includes(shape), `7.18 ${listPath} reorders with ${label}`);
}

// The required shapes, in the order a drag goes through them.
const required = [
  ["DragGesture(minimumDistance: 3", "7.18 rows do not start on a plain 3pt drag"],
  ["coordinateSpace: .named(", "7.18 the drag is not read in the list's own coordinate space"],
  [".simultaneousGesture(", "7.18 the drag is not simultaneous, so a click no longer reaches the row"],
  ["Animation.spring(response: 0.32, dampingFraction: 0.8)", "7.18 the settle spring is not the house value"],
  [".scaleEffect(isLifted ? 1.03 : 1)", "7.18 the lifted row does not scale to 1.03"],
  [".zIndex(isLifted ? 1 : 0)", "7.18 the lifted row is not raised above its neighbours"],
  ["NSHapticFeedbackManager.defaultPerformer.perform(.levelChange", "7.18 no haptic on lift"],
  ["NSHapticFeedbackManager.defaultPerformer.perform(.alignment", "7.18 no haptic on a slot change"],
  ['accessibilityAction(named: "Move Up")', "7.18 no Move Up accessibility action"],
  ['accessibilityAction(named: "Move Down")', "7.18 no Move Down accessibility action"],
  ["ReorderMath.slot(", "the drop slot is not computed by the tested ReorderMath"],
];
for (const [shape, message] of required) {
  require(listCode.includes(shape), message);
}

// The lifted shadow: black 0.45, radius 12, y 6.
require(
  /\.black\.opacity\(isLifted \? 0\.45 : 0\)/.test(listCode) &&
    /radius: isLifted \? 12 : 0/.test(listCode) &&
    /y: isLifted \? 6 : 0/.test(listCode),
  "7.18 the lifted row's shadow is not black 0.45 / radius 12 / y 6"
);

// One write per drop. The commit happens in drop() and move(), never inside the
// drag handler, so dragging across five slots saves once rather than five times.
const dragBody = listCode.slice(
  listCode.indexOf("private func drag("),
  listCode.indexOf("private func drop(")
);
require(dragBody.length > 0, "7.18 no drag handler to check for mid-drag writes");
require(
  !dragBody.includes("commitOrder()") && !dragBody.includes("store.reorder("),
  "7.18 the drag handler writes the order mid-drag instead of once on drop"
);
require(
  listCode.includes("guard order != current.startOrder else { return }"),
  "7.18 a drop that changed nothing still writes"
);

// While a row is lifted, model updates to the order are ignored, or the row
// being carried would be yanked back by a refresh landing mid-drag.
require(
  /guard lifted == nil, ids != order else \{ return \}/.test(listCode),
  "7.18 a model update can reorder the list while a row is lifted"
);

// A drag must never also switch the default browser. The row's tap gesture can
// still fire at the end of a drag, and a tap here changes a system setting, so
// taps are ignored from the lift until just after the drop.
require(
  listCode.includes("ignoreTapsUntil = .distantFuture") &&
    /ignoreTapsUntil = Date\(\)\.addingTimeInterval\(/.test(listCode) &&
    /guard Date\(\) >= ignoreTapsUntil else \{ return \}/.test(listCode),
  "a lifted row can still switch the default browser: taps are not ignored across a drag"
);

// The panel closing under a lifted row must not leave it lifted.
require(
  /\.onChange\(of: panelState\.openCount\)/.test(listCode) && /lifted = nil/.test(listCode),
  "a panel closed mid-drag reopens with the row still lifted"
);

// 7.18's drag grip: the drawn dot grip, not a stock hamburger symbol, with no hover state.
require(row.includes("DragGrip()"), "7.18 the row has no DragGrip");
require(!row.includes("line.3.horizontal"), "7.18 the row uses the line.3.horizontal stock symbol as its grip");
const gripCode = stripComments(grip);
require(
  gripCode.includes("let dot: CGFloat = 3.5") &&
    gripCode.includes("let columnGap: CGFloat = 1.5") &&
    gripCode.includes("let rowGap: CGFloat = 2.5"),
  "7.18 the grip's dots are not the half-point sizes that land on whole pixels at 2x"
);
require(
  !gripCode.includes("hovered") && !gripCode.includes(".onHover"),
  "the drag grip has a hover state again: it is one weight, set by the caller"
);

// Reset Order is the one thing the Settings window did that the panel cannot lose.
require(
  /\.contextMenu \{[\s\S]*Reset Order/.test(listCode),
  "Reset Order has no home: the Settings window that held it is gone"
);

// No Settings window. The brandbook puts the update rows in the panel only for an
// app without one, so the two are one decision.
require(
  !existsSync(path.join(repoRoot, "Sources/DefaultBrowser/Views/SettingsView.swift")),
  "SettingsView.swift is back: this app has no settings window, and UPDATES lives in the panel"
);
const delegate = stripComments(read("Sources/DefaultBrowser/AppDelegate.swift"));
const popover = stripComments(read("Sources/DefaultBrowser/Views/PopoverContentView.swift"));
require(
  !/settingsWindow|showSettingsWindow|SettingsView/.test(delegate),
  "AppDelegate still builds a Settings window"
);
require(!/"Settings/.test(delegate + popover), "a Settings menu item or footer button is back");

// Controls: the negative assertions above must fire on the shape they forbid.
for (const [name, sample, pattern] of [
  ["Settings button", 'Text("Settings")', /"Settings/],
  ["Settings window", "settingsWindow = nil", /settingsWindow|showSettingsWindow|SettingsView/],
  ["onMove", ".onMove { }", /\.onMove/],
]) {
  if (!pattern.test(sample)) failures.push(`control failed: the ${name} check does not fire on its own shape`);
}

if (failures.length > 0) {
  for (const failure of failures) console.error(`FAIL ${failure}`);
  process.exit(1);
}

console.log(
  "The panel list reorders with a positioned-row DragGesture: 3pt start, 1.03 lift, house settle spring, haptics, " +
    "one write per drop, taps ignored across a drag, keyboard actions, Reset Order in a context menu, no Settings window"
);
console.log("REORDER_OK");
