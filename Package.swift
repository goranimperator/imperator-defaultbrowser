// swift-tools-version:6.4

import PackageDescription

// The deployment target is macOS 27.3, as for every Imperator app (decided by
// Goran on 2026-12-19). The SDK the binary reports is stamped separately in the
// Makefile; see the comment on PLATFORM_VERSION there for why that matters.
//
// Swift 6 language mode. The one thing that blocked it was a plain static image
// cache in GlobeIcon, which is main-actor isolated now; everything else in the
// app was already @MainActor. Do not drop back to .v5 to silence a new
// diagnostic: in this app a concurrency error has meant a real main-thread
// assumption that was not written down.
let package = Package(
    name: "DefaultBrowser",
    platforms: [
        .macOS("27.3")
    ],
    targets: [
        .executableTarget(
            name: "DefaultBrowser",
            path: "Sources/DefaultBrowser",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
