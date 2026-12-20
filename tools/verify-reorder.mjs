#!/usr/bin/env node
// Brand book 7.18. The browser list in the panel reorders with Apple's own drag to
// reorder, `.reorderable()` with `.reorderContainer(for:)` (macOS 27), and the
// Settings window that used to hold the reorder is gone.
//
// This is a shape check on the source, not a behaviour check: how a reorder
// feels cannot be read off a file, and the real drag is driven by
// tools/verify-panel-drag.mjs. What this catches is the regression that matters:
// someone reaching for `List` + `.onMove` again, or rebuilding the gesture by
// hand, which Goran ruled out on 2026-12-20.
//
// The arithmetic of the keyboard moves is asserted for real by `--self-test`
// (tools/verify-selftest.mjs).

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

// The required shapes: Apple's reorder on the rows and the stack, the move applied
// to the list, and the keyboard path beside it.
const required = [
  [".reorderable()", "7.18 the rows are not marked .reorderable()"],
  [".reorderContainer(for: Browser.self", "7.18 the stack is not a .reorderContainer(for: Browser.self)"],
  ["difference.apply(to:", "7.18 the dropped move is not applied to the list"],
  ['accessibilityAction(named: "Move Up")', "7.18 no Move Up accessibility action"],
  ['accessibilityAction(named: "Move Down")', "7.18 no Move Down accessibility action"],
];
for (const [shape, message] of required) {
  require(listCode.includes(shape), message);
}
require(
  stripComments(read("Sources/DefaultBrowser/Services/ReorderMath.swift")).includes("extension ReorderDifference"),
  "7.18 no ReorderDifference apply for the dropped move"
);

// Not rebuilt by hand: no drag gesture, no lifted row, no slot arithmetic.
for (const [shape, label] of [
  ["DragGesture(", "a hand-built DragGesture"],
  ["lifted", "a hand-built lifted row"],
  ["ReorderMath.slot(", "hand-built slot arithmetic"],
]) {
  require(!listCode.includes(shape), `7.18 ${listPath} reorders with ${label} instead of Apple's own`);
}

// One write per drop. SwiftUI calls the container's closure once, when the row is
// dropped; the write sits there, and a drop that changed nothing writes nothing.
const containerBody = listCode.slice(listCode.indexOf(".reorderContainer("), listCode.indexOf(".contextMenu"));
require(
  containerBody.includes("store.reorder(to: next)") && containerBody.includes("guard next != browsers else { return }"),
  "7.18 the drop does not write the order once, or writes a drop that changed nothing"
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
  ["hand-built drag", "DragGesture(minimumDistance: 3)", /DragGesture\(/],
]) {
  if (!pattern.test(sample)) failures.push(`control failed: the ${name} check does not fire on its own shape`);
}

if (failures.length > 0) {
  for (const failure of failures) console.error(`FAIL ${failure}`);
  process.exit(1);
}

console.log(
  "The panel list reorders with Apple's .reorderable() and .reorderContainer(for:), nothing rebuilt by hand, " +
    "one write per drop, keyboard actions, Reset Order in a context menu, no Settings window"
);
console.log("REORDER_OK");
