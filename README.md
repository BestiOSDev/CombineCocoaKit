# CombineCocoaKit

[![CI Status](https://img.shields.io/travis/fmdb/CombineCocoaKit.svg?style=flat)](https://travis-ci.org/fmdb/CombineCocoaKit)
[![Version](https://img.shields.io/cocoapods/v/CombineCocoaKit.svg?style=flat)](https://cocoapods.org/pods/CombineCocoaKit)
[![License](https://img.shields.io/cocoapods/l/CombineCocoaKit.svg?style=flat)](https://cocoapods.org/pods/CombineCocoaKit)
[![Platform](https://img.shields.io/cocoapods/p/CombineCocoaKit.svg?style=flat)](https://cocoapods.org/pods/CombineCocoaKit)

核心代码取自CombineCocoa, CombineExt，并对其bug进行修复。

CombineCocoa：https://github.com/CombineCommunity/CombineCocoa

CombineExt: https://github.com/CombineCommunity/CombineExt
此外还参考了CombineX的方法实现
## Example

用 Xcode 打开 `Example/CombineCocoaKit.xcworkspace`。示例通过 Swift Package Manager 引用仓库根目录的本地包，并依赖 [SnapKit](https://github.com/SnapKit/SnapKit)。

第一次打开时 Xcode 会解析依赖，需要联网下载 SnapKit。

## Requirements

- iOS 13.0+
- Swift 5.9+
- Xcode 15+

## Installation

通过 Swift Package Manager 集成。

在 Xcode 中选择 File → Add Package Dependencies…，仓库地址：

```
https://github.com/BestiOSDev/CombineCocoaKit.git
```

或者在 `Package.swift` 里写：

```swift
dependencies: [
    .package(url: "https://github.com/BestiOSDev/CombineCocoaKit.git", from: "0.1.0"),
],
targets: [
    .target(
        name: "YourTarget",
        dependencies: ["CombineCocoaKit"]
    ),
]
```

## Author

fmdb, dzb8818082@163.com

## License

CombineCocoaKit is available under the MIT license. See the LICENSE file for more info.
