// swift-tools-version:6.0
// The app's rules, tested without a Mac: `cd linux && swift test`. App/ holds links to the real files, StandIns/ the few pieces of Apple's kits they touch.
import PackageDescription

let kits = ["CoreGraphics", "SwiftUI", "UIKit", "StoreKit", "Photos", "AVFoundation"]
let package = Package(
    name: "PoseStencilRules",
    targets: kits.map { .target(name: $0, dependencies: $0 == "CoreGraphics" ? [] : $0 == "SwiftUI" ? ["CoreGraphics"] : ["SwiftUI"], path: "StandIns/" + $0) } + [
        .target(name: "PoseStencil", dependencies: kits.map { .init(stringLiteral: $0) }, path: "App"),
        .testTarget(name: "RuleTests", dependencies: ["PoseStencil"], path: "Tests"),
    ],
    swiftLanguageModes: [.v5]
)
