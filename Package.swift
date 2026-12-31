// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CapgoCapacitorYoutubePlayer",
    platforms: [.iOS(.v16)],
    products: [
        .library(
            name: "CapgoCapacitorYoutubePlayer",
            targets: ["YoutubePlayerPlugin"])
    ],
    dependencies: [
        .package(url: "https://github.com/ionic-team/capacitor.git", from: "9.0.0"),
        .package(url: "https://github.com/Cap-go/capacitor-native-surface.git", from: "9.1.0"), // native-surface (configured by sync hook)
    ],
    targets: [
        .target(
            name: "YoutubePlayerPlugin",
            dependencies: [
                .product(name: "Capacitor", package: "capacitor"),
                .product(name: "CapgoNativeSurfaceCore", package: "capacitor-native-surface"), // native-surface (configured by sync hook)
                .product(name: "CapgoCapacitorNativeSurface", package: "capacitor-native-surface"), // native-surface (configured by sync hook)
            ],
            path: "ios/Sources/YoutubePlayerPlugin"),
        .testTarget(
            name: "YoutubePlayerPluginTests",
            dependencies: ["YoutubePlayerPlugin"],
            path: "ios/Tests/YoutubePlayerPluginTests")
    ]
)
