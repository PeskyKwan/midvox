// swift-tools-version: 5.9
import PackageDescription

// NOTE: SPM platform granularity is the major version only (.v14). The real
// macOS 14.4 floor is enforced at runtime (#available in AudioEngine.start)
// and by LSMinimumSystemVersion in Info.plist.
//
// No `resources:` entry — the old `.copy("../../Resources")` escaped the target
// directory and is invalid. Info.plist, entitlements, and AppIcon.icns are
// applied by build.sh when it assembles the .app bundle, not bundled as SPM
// resources.

let package = Package(
    name: "Midvox",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Midvox",
            path: "Sources/Midvox"
        )
    ]
)
