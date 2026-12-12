// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CombineCocoaKit",
    platforms: [
        .iOS(.v13),
    ],
    products: [
        .library(name: "CombineCocoaKit", targets: ["CombineCocoaKit"]),
    ],
    targets: [
        .target(
            name: "CombineCocoaKit",
            path: "CombineCocoaKit/Classes",
            exclude: [
                // CocoaPods umbrella. It imports <CombineCocoaKit/CombineCocoaKit.h>
                // and is not part of the SwiftPM module.
                "Cocoa/Runtime/CombineCocoaKit.h",
            ],
            publicHeadersPath: "include"
        ),
    ]
)
