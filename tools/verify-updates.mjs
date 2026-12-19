#!/usr/bin/env node
// The update checker keeps the promises the brandbook's recipe makes, and the
// README and CLAUDE.md say what it does.
//
// The check is deliberate network code. Its whole justification is that it is
// small and constrained: one GET a day, nothing sent but the app's name and
// version, a permission asked only when there is news, links opened only on
// github.com. Each of those is a one-line edit away from being false, and nobody
// reviewing a diff would see it. So each is pinned here, and the README's account
// of it is checked against the same source.
//
// What this cannot do is prove the request works. That is done once, by hand,
// against the real GitHub release, and recorded in GATES.md. The version
// comparison is asserted for real by `--self-test`.

import { execFileSync } from "node:child_process";
import { readdirSync, readFileSync, statSync, existsSync } from "node:fs";
import path from "node:path";

const repoRoot = path.resolve(import.meta.dirname, "..");

function read(relative) {
  const file = path.join(repoRoot, relative);
  return existsSync(file) ? readFileSync(file, "utf8") : "";
}

function stripComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/^\s*\/\/.*$/gm, "");
}

function swiftFiles(dir) {
  const found = [];
  for (const entry of readdirSync(dir)) {
    const full = path.join(dir, entry);
    if (statSync(full).isDirectory()) found.push(...swiftFiles(full));
    else if (entry.endsWith(".swift")) found.push(full);
  }
  return found;
}

const failures = [];
function require(condition, message) {
  if (!condition) failures.push(message);
}

const checkerPath = "Sources/DefaultBrowser/Services/UpdateChecker.swift";
const checkerRaw = read(checkerPath);
const checker = stripComments(checkerRaw);
require(checkerRaw.length > 0, `${checkerPath} is missing`);

// 1. The request is to this repo, on GitHub's API, and nothing else.
let remote = "";
try {
  remote = execFileSync("git", ["-C", repoRoot, "remote", "get-url", "origin"], { encoding: "utf8" }).trim();
} catch {
  remote = "";
}
const slug = remote.match(/github\.com[:/](.+?)(?:\.git)?$/)?.[1];
const declared = checker.match(/repoSlug = "([^"]+)"/)?.[1];
require(Boolean(declared), "no repoSlug in UpdateChecker");
if (slug && declared) {
  require(
    declared.toLowerCase() === slug.toLowerCase(),
    `repoSlug is ${declared} but origin is ${slug}: the check would ask about a different repo`
  );
}
require(
  checker.includes('"https://api.github.com/repos/\\(repoSlug)/releases/latest"'),
  "the request is not an https GET to api.github.com/repos/<slug>/releases/latest"
);

// 2. Nothing goes with it but the app's name and version.
const headers = [...checker.matchAll(/setValue\([^,]+,\s*forHTTPHeaderField:\s*"([^"]+)"\)/g)].map((m) => m[1]);
require(
  headers.length === 2 && headers.includes("Accept") && headers.includes("User-Agent"),
  `the request carries headers other than Accept and User-Agent: ${headers.join(", ")}`
);
require(
  /"\\\(Self\.userAgentName\)\/\\\(Self\.currentVersion\)"/.test(checker),
  "the User-Agent is not the app's name and version"
);
require(
  !/httpBody|httpMethod\s*=\s*"(POST|PUT|PATCH)"|URLQueryItem|\.query\b/.test(checker),
  "the request sends a body or a query: it must be a bare GET"
);

// 3. It is the only network code in the app.
const offenders = swiftFiles(path.join(repoRoot, "Sources"))
  .filter((file) => file !== path.join(repoRoot, checkerPath))
  .filter((file) => /URLSession|URLRequest|NWConnection|CFNetwork|URLSessionWebSocketTask/.test(stripComments(readFileSync(file, "utf8"))))
  .map((file) => path.relative(repoRoot, file));
require(offenders.length === 0, `network code outside UpdateChecker: ${offenders.join(", ")}`);

// 4. A link from the response opens only if it is a github.com page over https.
require(
  /guard url\.scheme == "https", url\.host == "github\.com" else \{ return \}/.test(checker),
  "UpdateChecker.open does not restrict links to https://github.com"
);

// 5. The permission is asked only when there is news, never at launch.
const authorisations = checker.match(/requestAuthorization/g)?.length ?? 0;
require(authorisations === 1, `requestAuthorization appears ${authorisations} times, expected exactly 1`);
const notifyBody = checker.slice(checker.indexOf("private func notifyOnce"));
require(
  notifyBody.includes("requestAuthorization"),
  "the notification permission is asked outside notifyOnce, so possibly at launch"
);
const delegate = stripComments(read("Sources/DefaultBrowser/AppDelegate.swift"));
require(!delegate.includes("requestAuthorization"), "AppDelegate asks for notification permission at launch");

// 6. One notification per version, and only a successful check counts toward the day.
require(
  /guard UserDefaults\.standard\.string\(forKey: Self\.notifiedKey\) != release\.version else \{ return \}/.test(checker) &&
    /set\(release\.version, forKey: Self\.notifiedKey\)/.test(checker),
  "a version can be notified about more than once"
);
const okAt = checker.indexOf("statusCode == 200");
const stampAt = checker.indexOf("forKey: Self.lastCheckKey)", checker.indexOf("func check()"));
require(okAt > 0 && stampAt > okAt, "the daily timestamp is written before the response is known to be good");
require(/Self\.isNewer\(version, than: Self\.currentVersion\)/.test(checker), "the release is not compared numerically");

// 7. On by default, with a switch, and Check Now runs even when it is off.
require(
  /object\(forKey: Self\.enabledKey\) as\? Bool \?\? true/.test(checker),
  "the daily check is not on by default (bool(forKey:) reads an unset key as off)"
);
const checkIfDue = checker.slice(checker.indexOf("func checkIfDue"), checker.indexOf("func check() async"));
require(checkIfDue.includes("guard isEnabled else { return }"), "the daily check ignores its own switch");
const checkBody = checker.slice(checker.indexOf("func check() async"), checker.indexOf("static func open"));
require(!checkBody.includes("isEnabled"), "Check Now is blocked by the switch: pressing it is an explicit request");
require(/withTimeInterval: 60 \* 60/.test(checker) && /interval: TimeInterval = 24 \* 60 \* 60/.test(checker), "the tick or the daily interval changed");

// 8. The UPDATES accordion (brandbook 7.4): last band above the footer, collapsed,
// opens itself once, and never animates.
const bandRaw = read("Sources/DefaultBrowser/Views/UpdatesBand.swift");
const band = stripComments(bandRaw);
const popover = stripComments(read("Sources/DefaultBrowser/Views/PopoverContentView.swift"));
const state = stripComments(read("Sources/DefaultBrowser/Views/PanelState.swift"));
require(bandRaw.length > 0, "UpdatesBand.swift is missing");
require(band.includes('Text("Updates".uppercased())'), "the accordion header is not UPDATES");
require(!/withAnimation|\.animation\(/.test(band), "the UPDATES accordion animates: in a MenuBarPanel that opens the panel around an empty gap");
require(/var updatesExpanded = false/.test(state), "UPDATES is not collapsed by default");
require(
  /if case \.available = status, !panelState\.autoExpanded/.test(band) &&
    /panelState\.autoExpanded = true/.test(band) &&
    /panelState\.updatesExpanded = true/.test(band),
  "UPDATES does not open itself, once, when an update appears: with notifications denied it is the only place the update shows"
);
// A deliberate deviation from brandbook 7.4, which turns the label brand red while an
// update waits: brand red is about 1.7:1 on this surface, and the owner asked for it neutral.
require(
  !/AppColors\.brand/.test(band),
  "the UPDATES band uses brand red again: the label is .secondary always, which deviates from brandbook 7.4 on purpose"
);
const order = ["content", "Divider()", "UpdatesBand(", "Divider()", "PanelFooter()"];
let at = popover.indexOf("var body: some View");
let ordered = at >= 0;
for (const token of order) {
  const next = popover.indexOf(token, at);
  if (next < 0) { ordered = false; break; }
  at = next + token.length;
}
require(ordered, "UPDATES is not the last band of the body, between the content and the footer's divider");
require(
  /\.onChange\(of: status\)/.test(band) && /onLayoutChanged\(\)/.test(band),
  "the panel is not told to re-measure when the status changes"
);
// Brand book 7.1: no hover state on a button; the plain pressed style instead.
const pressedUses = (band.match(/PressedButtonStyle\(\)/g) ?? []).length;
require(pressedUses >= 2 && !band.includes("HoverButton"), "the Download and Check Now buttons are not plain PressedButtonStyle buttons");
require(/\.foregroundStyle\(\.secondary\)/.test(band), "the status line is not .secondary");

// 9. The README and CLAUDE.md say what the app does.
const readme = read("README.md");
require(
  readme.includes("api.github.com/repos/goranimperator/imperator-defaultbrowser/releases/latest"),
  "README does not state the exact request the update check makes"
);
require(/one request a day/i.test(readme), "README does not say the network traffic is one request a day");
require(/nothing\s+but\s+the\s+app's\s+name\s+and\s+version/i.test(readme), "README does not say what the request sends");
require(/Notifications/.test(readme) && /never at\s+launch/.test(readme), "README does not say when notification permission is asked");
require(/UPDATES/.test(readme), "README does not mention the UPDATES band");
require(
  /meets Gatekeeper exactly\s+like the first install/.test(readme) && /xattr/.test(readme),
  "README does not say a downloaded update meets Gatekeeper again"
);
require(
  !/makes no network requests|no network|requests no network/i.test(readme),
  "README still says the app makes no network requests"
);
const claude = read("CLAUDE.md");
require(
  /update check is deliberate network code/i.test(claude),
  "CLAUDE.md does not warn the next session off removing the update check as unrequested network code"
);

// Controls for the negative assertions: each has to fire on the shape it forbids.
for (const [name, sample, pattern] of [
  ["extra header", 'request.setValue("secret", forHTTPHeaderField: "X-Id")', /setValue\([^,]+,\s*forHTTPHeaderField:\s*"([^"]+)"\)/],
  ["request body", "request.httpBody = data", /httpBody/],
  ["network outside the checker", "URLSession.shared.data(for: r)", /URLSession|URLRequest/],
  ["animation in the band", "withAnimation { x.toggle() }", /withAnimation|\.animation\(/],
]) {
  if (!pattern.test(sample)) failures.push(`control failed: the ${name} check does not fire on its own shape`);
}
if (headers.length < 2) failures.push("control failed: the header check found fewer than the two it should");

if (failures.length > 0) {
  for (const failure of failures) console.error(`FAIL ${failure}`);
  process.exit(1);
}

console.log(
  "one https GET a day to api.github.com for this repo, sending only the app's name and version, the only network code in the app; " +
    "permission asked only on news; links limited to github.com; UPDATES collapsed, unanimated, opens itself once; README and CLAUDE.md agree"
);
console.log("UPDATES_OK");
