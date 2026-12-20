// swift-tools-version:6.4

import PackageDescription

// The deployment target is macOS 27.3, as for every Imperator app (decided by
// Goran on 2026-12-19). The SDK the binary reports is stamped separately in the
// Makefile; see the comment on PLATFORM_VERSION there for why that matters.
//
// The house Swift settings, what Xcode 27 gives a new app, in Swift 6 mode
// (brandbook, Toolchain and SDK): everything is @MainActor unless it says
// otherwise, the two settings behind approachable concurrency, and imports each
// file names itself. What runs off the main thread says so with `nonisolated` or
// `@concurrent`; CLAUDE.md, Concurrency, lists where. Do not drop back to .v5 to
// silence a new diagnostic: in this app a concurrency error has meant a real
// main-thread assumption that was not written down.
let package = Package(
    name: "DefaultBrowser",
    platforms: [
        .macOS("27.3")
    ],
    targets: [
        .executableTarget(
            name: "DefaultBrowser",
            path: "Sources/DefaultBrowser",
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
                .enableUpcomingFeature("MemberImportVisibility"),
            ]
        )
    ]
)
