#!/usr/bin/env node
// A full release build, from nothing, finishes with no warnings and no errors.
//
// It has to be a build from nothing. SwiftPM prints nothing for a target that is
// already up to date, so "no warnings" counted off an incremental build is true
// whatever the code is: a count of zero over an empty log. This builds into a fresh
// scratch directory, so every file is compiled and every diagnostic is printed.
//
// The control below is why "0" can be trusted: the same counter, pointed at the
// shapes the compiler really prints, must find them.

import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";

const repoRoot = path.resolve(import.meta.dirname, "..");

/// Counts compiler diagnostics in build output, ignoring the colour codes SwiftPM
/// puts around them when it thinks it is talking to a terminal.
function diagnostics(output) {
  const plain = output.replace(/\x1b\[[0-9;]*m/g, "");
  return plain.split("\n").filter((line) => /(^|\s)(warning|error):/.test(line));
}

const failures = [];

// Control: the counter has to see what the compiler writes.
const sample = [
  "/x/Foo.swift:12:5: warning: variable 'a' was never used; consider replacing with '_'",
  "\x1b[1m/x/Bar.swift:3:1: \x1b[31merror: \x1b[0mcannot find 'b' in scope",
  "[3/4] Compiling DefaultBrowser Foo.swift",
  "Build complete! (1.00s)",
].join("\n");
if (diagnostics(sample).length !== 2) {
  failures.push("control failed: the diagnostic counter does not find a warning and an error in a known log");
}

const scratch = mkdtempSync(path.join(tmpdir(), "imperator-clean-build-"));
const result = spawnSync("swift", ["build", "-c", "release", "--scratch-path", scratch], {
  cwd: repoRoot,
  encoding: "utf8",
  timeout: 110_000,
  maxBuffer: 16 * 1024 * 1024,
});
const log = `${result.stdout ?? ""}${result.stderr ?? ""}`;
rmSync(scratch, { recursive: true, force: true });

if (result.error) failures.push(`swift build did not run: ${result.error.message}`);
if (result.status !== 0) failures.push(`swift build exited ${result.status}`);
if (!log.includes("Build complete")) failures.push("swift build never reported Build complete");

const found = diagnostics(log);
if (found.length > 0) {
  failures.push(`the build printed ${found.length} diagnostic(s):\n  ${found.slice(0, 8).join("\n  ")}`);
}

// A build from nothing compiles every file. If this one compiled none, it was not
// from nothing, and a count of zero says nothing.
// SwiftPM writes its progress as "[90 / 91] ...", spaces around the slash, and only
// prints "Compiling" lines to a terminal. The last step number is how many steps a
// build from nothing had to take; an up-to-date build has a handful at most.
const steps = [...log.matchAll(/\[(\d+)\s*\/\s*(\d+)\]/g)].map((m) => Number(m[2]));
const compiled = steps.length === 0 ? 0 : Math.max(...steps);
if (compiled < 25) failures.push(`the build took ${compiled} steps, too few for a build from nothing, so zero diagnostics proves nothing`);

if (failures.length > 0) {
  for (const failure of failures) console.error(`FAIL ${failure}`);
  process.exit(1);
}

console.log(`a from-scratch release build of ${compiled} steps finished with ${found.length} warnings and 0 errors`);
console.log("CLEAN_BUILD_OK");
