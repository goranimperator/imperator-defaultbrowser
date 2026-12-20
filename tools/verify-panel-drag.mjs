#!/usr/bin/env node
// A drag in the panel reorders the list, saves it, and never switches the default
// browser; a plain click does. The UPDATES switch, backed by @AppStorage, follows
// two clicks in a row: the brandbook's upgrade runbook (step 3a) asks for that
// twice because a control can repaint once under some SDK stamps and then stop.
//
// Source checks cannot vouch for a gesture. This builds the probe build
// (`make probes`), runs it with `--drag-probe`, and reads what happened. The probe
// drags with real mouse events through the window server, because Apple's drag to
// reorder runs a drag session that events posted into the window do not start, so
// the pointer moves while it runs; its clicks go into the panel window. The worst
// failure is not a list that will not move. It is a drag that also changes the
// system's default browser, because the press that lifts a row can still end in a
// tap.
//
// No data of the user's is touched: the probe runs four fake browsers, a recorder
// in place of the LaunchServices setter, and a scratch directory for the saved
// order. This gate also reads the real default browser before and after, and fails
// if it moved, as the end-to-end proof of that claim. The probe is compiled only
// into the probe build, never into the release (brandbook 7.18).

import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

const repoRoot = path.resolve(import.meta.dirname, "..");

const build = spawnSync("make", ["probes"], { cwd: repoRoot, encoding: "utf8" });
if (build.status !== 0) {
  console.error(`FAIL make probes failed: ${(build.stderr || build.stdout).trim().split("\n").slice(-3).join(" | ")}`);
  process.exit(1);
}

const binary = path.join(
  repoRoot,
  "build",
  "probes",
  "Imperator DefaultBrowser.app",
  "Contents",
  "MacOS",
  "DefaultBrowser"
);

if (!existsSync(binary)) {
  console.error("FAIL the probe build is missing after make probes");
  process.exit(1);
}

// A second instance next to the user's own would put two status items in the menu
// bar and hand the panel's events to the wrong process.
const running = spawnSync("pgrep", ["-x", "DefaultBrowser"], { encoding: "utf8" });
if (running.status === 0) {
  console.error("FAIL Imperator DefaultBrowser is running: quit it first, the probe needs the menu bar clear");
  process.exit(1);
}

function defaultBrowser() {
  const out = execFileSync(binary, ["--list-browsers"], { encoding: "utf8" });
  return out.split("\n").find((line) => line.startsWith("*\t"))?.split("\t")[1] ?? "none";
}

const before = defaultBrowser();

/// The probe needs the panel to be the key window of an active app. It reports a
/// panel it could not get there as unreachable (exit 2), which is the machine
/// being busy and not the gesture being broken, so that alone is retried. A real
/// failure (exit 1) is never retried: retrying a flaky pass would hide a defect.
const ATTEMPTS = 3;
let result;
for (let attempt = 1; attempt <= ATTEMPTS; attempt++) {
  const scratch = mkdtempSync(path.join(tmpdir(), "imperator-drag-probe-"));
  result = spawnSync(binary, ["--drag-probe"], {
    encoding: "utf8",
    timeout: 90_000,
    env: { ...process.env, IMPERATOR_STATE_DIR: scratch },
  });
  rmSync(scratch, { recursive: true, force: true });
  if (result.status !== 2) break;
  spawnSync("pkill", ["-x", "DefaultBrowser"]);
}

const output = `${result.stdout ?? ""}${result.stderr ?? ""}`;
const failures = [];

if (result.status === 2) {
  failures.push(
    `the probe could not reach the panel in ${ATTEMPTS} attempts, so the drag was not tested. ` +
      "Close other windows and run it again."
  );
} else if (result.status !== 0 || !output.includes("DRAG_PROBE_OK")) {
  // The failing checks first, and short: the ledger's checker cuts a failure report
  // to a few hundred characters, and a report that lists the passing checks before
  // the failing one is cut off before the only line that matters.
  const lines = output.split("\n").filter((l) => /^(ok|FAIL)/.test(l));
  const bad = lines.filter((l) => l.startsWith("FAIL")).map((l) => l.slice(0, 160));
  // A re-activation during the run is the one known way a first press is lost.
  const notes = output.split("\n").filter((l) => /^(note|preconditions):/.test(l));
  failures.push(
    `the drag probe failed ${bad.length} of ${lines.length} checks: ${bad.join(" || ")}` +
      (notes.length ? ` (${notes.join("; ")})` : "")
  );
}

// The probe's own checks have to all be there, or a probe gutted to print OK would
// pass this gate.
for (const name of [
  "drag reorders",
  "drag does not switch the default",
  "drag is saved",
  "a drag back to the same slot changes nothing",
  "and still does not switch",
  "the UPDATES switch follows the first click",
  "and the second",
  "a click switches the default",
]) {
  if (result.status !== 2 && !output.includes(`ok   ${name}`)) {
    failures.push(`the probe did not report "${name}" as passing`);
  }
}

const after = defaultBrowser();
if (after !== before) {
  failures.push(`the system default browser moved from ${before} to ${after} during the probe`);
}

if (failures.length > 0) {
  for (const failure of failures) console.error(`FAIL ${failure}`);
  process.exit(1);
}

console.log(
  `a real drag reorders and saves, a real click switches, the @AppStorage switch follows two clicks, ` +
    `and the system default stayed ${after}`
);
console.log("PANEL_DRAG_OK");
