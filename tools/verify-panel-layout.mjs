#!/usr/bin/env node
// The menu bar panel is laid out the way every Imperator panel is.
//
// Two claims, both measured on the real views through `--measure-panel`, which
// renders them in an NSHostingView:
//
//  1. The footer is as tall as the brandbook's own footer. The probe renders this
//     app's footer next to a literal copy of the template from sections 7.2, 9.2
//     and 18.3, so "the footer looks wrong" is checked against what every other
//     panel shares and not against a number typed into this app. This is the
//     defect that prompted the gate: framing the switch shrank the footer from
//     44pt to 35pt, and the switch sat 6pt from its label where every sibling
//     has about 18pt.
//  2. The height the app computes for the panel is the height SwiftUI lays out,
//     in every state that changes it: one row to twelve (twelve scrolls), UPDATES
//     open or closed, an error banner, and each update status. The panel window
//     is sized from constants, so a constant that drifts from the layout opens
//     the panel clipped, or with an empty gap below the footer.
//
// Measure the BUNDLED binary. AppKit draws the control generation named by the
// sdk field in LC_BUILD_VERSION, and a plain `swift build` stamps the deployment
// target, so the switch, and with it the footer, is a different height there.

import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import path from "node:path";

const repoRoot = path.resolve(import.meta.dirname, "..");
const binary = path.join(
  repoRoot,
  "build",
  "Imperator DefaultBrowser.app",
  "Contents",
  "MacOS",
  "DefaultBrowser"
);

if (!existsSync(binary)) {
  console.error("FAIL the bundled binary is missing -- run make build");
  process.exit(1);
}

let stamp;
try {
  stamp = execFileSync("vtool", ["-show-build-version", binary], { encoding: "utf8" });
} catch (error) {
  console.error(`FAIL could not read LC_BUILD_VERSION: ${error.message}`);
  process.exit(1);
}
const minos = stamp.match(/minos\s+([\d.]+)/)?.[1];
const sdk = stamp.match(/sdk\s+([\d.]+)/)?.[1];
// The bundle has to carry the installed SDK: with a minimum at that same version
// (27.3 on Xcode 27.3) sdk and minos are rightly equal, so they are not compared.
const installedSdk = execFileSync("/usr/bin/xcrun", ["--sdk", "macosx", "--show-sdk-version"], { encoding: "utf8" }).trim();
if (!minos || !sdk || sdk !== installedSdk) {
  console.error(
    `FAIL the bundled binary is stamped sdk ${sdk}, not the installed SDK ${installedSdk}, so AppKit may draw ` +
      "an older generation of controls and the footer measured here is not the one that ships. Build with make build."
  );
  process.exit(1);
}

let output;
try {
  output = execFileSync(binary, ["--measure-panel"], { encoding: "utf8" });
} catch (error) {
  console.error(`FAIL --measure-panel did not run: ${error.message}`);
  process.exit(1);
}
if (!output.includes("MEASURE_PANEL_OK")) {
  console.error("FAIL --measure-panel did not complete");
  console.error(output);
  process.exit(1);
}

function number(label) {
  const match = output.match(new RegExp(`^${label}:\\s*(-?[\\d.]+)`, "m"));
  return match ? Number(match[1]) : NaN;
}

/// Half a point: under one device pixel at 2x, which is all a layout can differ
/// by before it is a different layout.
const TOLERANCE = 0.5;
const failures = [];

const footer = number("footer height");
const reference = number("brandbook footer height");
const constant = number("footerHeight constant");

const cases = [...output.matchAll(
  /^panel case browsers=(\d+) expanded=(\d) error=(\d) status=(\w+) computed=([\d.]+) laid=([\d.]+)$/gm
)].map((m) => ({
  browsers: Number(m[1]),
  expanded: m[2] === "1",
  error: m[3] === "1",
  status: m[4],
  computed: Number(m[5]),
  laid: Number(m[6]),
}));

for (const [name, value] of Object.entries({ footer, reference, constant })) {
  if (!Number.isFinite(value)) failures.push(`could not read ${name} from --measure-panel`);
}

if (failures.length === 0) {
  if (Math.abs(footer - reference) > TOLERANCE) {
    failures.push(
      `the footer is ${footer}pt tall and the brandbook's is ${reference}pt. The family footer keeps ` +
        "the switch's full 24pt box, which with 10pt of padding twice is 44pt."
    );
  }
  if (Math.abs(constant - footer) > TOLERANCE) {
    failures.push(
      `PopoverContentView.footerHeight is ${constant} but the footer lays out at ${footer}pt, so the ` +
        "panel window is sized for a footer it does not have"
    );
  }

  for (const c of cases) {
    if (Math.abs(c.computed - c.laid) > TOLERANCE) {
      failures.push(
        `with ${c.browsers} browsers, UPDATES ${c.expanded ? "open" : "closed"}` +
          `${c.error ? ", an error banner" : ""}, status ${c.status}: the panel computes ${c.computed}pt ` +
          `and lays out at ${c.laid}pt, so ` +
          (c.computed < c.laid ? "it opens clipped" : "it opens with an empty gap below the footer")
      );
    }
  }

  // The states have to be there, or the loop above proves nothing about them.
  const need = [
    ["a list long enough to scroll", (c) => c.browsers >= 10],
    ["UPDATES open", (c) => c.expanded],
    ["UPDATES closed", (c) => !c.expanded],
    ["an error banner", (c) => c.error],
    ["an available update", (c) => c.status === "available"],
  ];
  for (const [label, test] of need) {
    if (!cases.some(test)) failures.push(`--measure-panel measured no case with ${label}`);
  }
}

// Control: the footer this gate was written against must fail it, or the
// comparison would pass on the defect it exists to catch.
if (Number.isFinite(reference) && Math.abs(35 - reference) <= TOLERANCE) {
  failures.push("control failed: the footer check accepts 35pt, the framed footer this gate was written against");
}

if (failures.length > 0) {
  for (const failure of failures) console.error(`FAIL ${failure}`);
  process.exit(1);
}

console.log(
  `footer ${footer}pt matches the brandbook's ${reference}pt; the computed panel height equals the laid-out ` +
    `height in all ${cases.length} states, measured on the sdk ${sdk} bundle`
);
console.log("PANEL_LAYOUT_OK");
