APP_NAME    = Imperator DefaultBrowser
BINARY_NAME = DefaultBrowser
BUNDLE      = build/$(APP_NAME).app
# The probe build: the same app with `--drag-probe` compiled in. It has a bundle
# and a SwiftPM scratch directory of its own, so it never becomes the release.
PROBE_DIR    = build/probes
PROBE_BUNDLE = $(PROBE_DIR)/$(APP_NAME).app
DIST        = dist
ZIP         = $(DIST)/Imperator-DefaultBrowser-$(VERSION).zip
# The GitHub release notes. check-version, release, the build numbers and the
# release branch (main) come from imperator.mk, the release part every Imperator
# app shares (brandbook).
RELEASE_NOTES = Switch the default web browser from the menu bar. Every installed browser gets its own row; click one and it becomes the default handler for http and https. Drag a row to reorder the list. The app checks once a day whether a newer release is out and tells you in the UPDATES section of the panel; updating is still by hand. New in 1.2.0.0: switching to another app, for example with Cmd-Tab, closes the panel until you click the globe again. The panel opens and closes at once, with no animation. A row you drag glides into its new place when you let go. The copyright line in the About window is easier to read. Requires macOS 27.3. Signed with a self-signed certificate and not notarized, so Gatekeeper blocks the first launch, and again after every update you download. To open the app, run \`xattr -dr com.apple.quarantine \"/Applications/$(APP_NAME).app\"\`. Or open it once, choose Done, and then choose Open Anyway in System Settings > Privacy & Security.

# Self-signed identity, not ad-hoc. The app registers a login item through
# SMAppService, and that registration is keyed to the bundle's designated
# requirement. Ad-hoc signing mints a new cdhash on every build, so every
# update would look like a different app and drop the login item. The
# Imperator Dev cert keeps the requirement stable across releases.
CODESIGN_IDENTITY ?= Imperator Dev

# AppKit picks which generation of controls to draw from the sdk field in
# LC_BUILD_VERSION, not from the macOS it is running on. SwiftPM stamps that
# field with the deployment target from Package.swift, so a build pinned to an
# older macOS draws that macOS's controls on any system, forever: a narrow switch
# with a round knob instead of the wide capsule macOS 27 draws.
#
# These linker flags stamp the installed SDK separately from the minimum, so the
# stamp follows each Xcode upgrade rather than the minimum (brandbook, Toolchain
# and SDK). The minimum is macOS 27.3, as for every Imperator app.
MIN_MACOS = 27.3
SDK_VERSION = $(shell xcrun --sdk macosx --show-sdk-version)
PLATFORM_VERSION = -Xlinker -platform_version -Xlinker macos \
	-Xlinker $(MIN_MACOS) -Xlinker $(SDK_VERSION)

.PHONY: all build probes clean run install verify dist icon readme-screenshot

all: build

build:
	swift build -c release $(PLATFORM_VERSION)
	@rm -rf "$(BUNDLE)"
	@mkdir -p "$(BUNDLE)/Contents/MacOS" "$(BUNDLE)/Contents/Resources"
	cp ".build/release/$(BINARY_NAME)" "$(BUNDLE)/Contents/MacOS/$(BINARY_NAME)"
	cp Resources/Info.plist "$(BUNDLE)/Contents/Info.plist"
	cp Resources/AppIcon.icns "$(BUNDLE)/Contents/Resources/AppIcon.icns"
	codesign --force --sign "$(CODESIGN_IDENTITY)" "$(BUNDLE)"
	@echo "Built: $(BUNDLE)"

# `--drag-probe` drives the real pointer through the window server, so it exists
# only in this build, never in a release (brandbook 7.18). The bundle holds three
# files, and each is copied over on every build. tools/verify-panel-drag.mjs builds
# and runs it.
probes:
	swift build -c release --scratch-path $(PROBE_DIR)/.build -Xswiftc -DPROBES $(PLATFORM_VERSION)
	@mkdir -p "$(PROBE_BUNDLE)/Contents/MacOS" "$(PROBE_BUNDLE)/Contents/Resources"
	cp "$(PROBE_DIR)/.build/release/$(BINARY_NAME)" "$(PROBE_BUNDLE)/Contents/MacOS/$(BINARY_NAME)"
	cp Resources/Info.plist "$(PROBE_BUNDLE)/Contents/Info.plist"
	cp Resources/AppIcon.icns "$(PROBE_BUNDLE)/Contents/Resources/AppIcon.icns"
	codesign --force --sign "$(CODESIGN_IDENTITY)" "$(PROBE_BUNDLE)"
	@echo "Built: $(PROBE_BUNDLE)"

install: build
	@pkill -x $(BINARY_NAME) 2>/dev/null || true
	@sleep 0.5
	rm -rf "/Applications/$(APP_NAME).app"
	cp -R "$(BUNDLE)" "/Applications/$(APP_NAME).app"
	@echo "Installed: /Applications/$(APP_NAME).app"
	open "/Applications/$(APP_NAME).app"

run: build
	open "$(BUNDLE)"

# Replace the README screenshot with the real panel, captured from its own window
# (material and corners included, not a render). The panel opens through
# --open-panel; nothing is switched or saved. The terminal that runs it needs
# Screen Recording, because screencapture -l does the capture.
readme-screenshot: build
	@"$(BUNDLE)/Contents/MacOS/$(BINARY_NAME)" --open-panel > build/readme-shot.log & \
	pid=$$!; \
	for i in 1 2 3 4 5 6 7 8 9 10; do sleep 0.5; grep -q panel-window build/readme-shot.log && break; done; \
	win=$$(sed -n 's/^panel-window //p' build/readme-shot.log); \
	if [ -z "$$win" ]; then kill $$pid; echo "no panel window reported"; exit 1; fi; \
	screencapture -x -o -l $$win Resources/Screenshot.png; \
	kill $$pid; \
	echo "Saved: Resources/Screenshot.png (window $$win)"

# Every runnable acceptance gate, in the order GATES.md lists them. Not a
# dependency of release: verify-launch needs no instance of the app running, and
# failing a release because the app happens to be open would be its own trap.
# Run this first, by hand, then cut the release.
verify: build
	@pkill -x $(BINARY_NAME) 2>/dev/null || true
	@sleep 0.5
	codesign --verify --strict "$(BUNDLE)"
	node tools/verify-discovery.mjs
	node tools/verify-default-detection.mjs
	node tools/verify-order.mjs
	node tools/verify-brand.mjs
	node tools/verify-launch.mjs
	node tools/verify-icon.mjs
	node tools/verify-selftest.mjs
	node tools/verify-hygiene.mjs
	node tools/verify-release.mjs
	node tools/verify-sdk-stamp.mjs
	node tools/verify-reorder.mjs
	node tools/verify-row-layout.mjs
	node tools/verify-panel-layout.mjs
	node tools/verify-panel-drag.mjs
	node tools/verify-updates.mjs
	node tools/verify-modern.mjs
	node tools/verify-clean-build.mjs
	@echo "All runnable gates passed. GATES.md G9, G10 and G22 are manual."

# Resources/AppIcon.icns is the artwork itself and is checked in, so there is
# nothing to generate it from. This target only re-cuts the README preview from
# it, which is what keeps the two in sync after the artwork is replaced.
#
# The 256px slice goes in whole rather than being scaled to 128. The README
# renders it at width 128, which is 256 physical pixels on every Mac Goran owns,
# so a 128px source ships visibly soft.
icon:
	@mkdir -p build/icon
	iconutil -c iconset Resources/AppIcon.icns -o build/icon/AppIcon.iconset
	cp build/icon/AppIcon.iconset/icon_256x256.png Resources/AppIcon.png
	@rm -rf build/icon
	@echo "Re-cut Resources/AppIcon.png from Resources/AppIcon.icns"

clean:
	rm -rf build dist

# Build a distributable zip. Safe: touches nothing in git, nothing on the remote.
#
# The version is stamped into the BUILT bundle rather than the source, so a test
# zip reports the version it would ship as without dirtying the working tree.
# Editing Info.plist breaks the signature, hence the re-sign.
dist: check-version build
	@mkdir -p $(DIST)
	rm -f "$(ZIP)"
	/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $(VERSION)" "$(BUNDLE)/Contents/Info.plist"
	/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $(BUILD_NUMBER)" "$(BUNDLE)/Contents/Info.plist"
	codesign --force --sign "$(CODESIGN_IDENTITY)" "$(BUNDLE)"
	ditto -c -k --sequesterRsrc --keepParent "$(BUNDLE)" "$(ZIP)"
	@echo "Packaged: $(ZIP)"

include imperator.mk
