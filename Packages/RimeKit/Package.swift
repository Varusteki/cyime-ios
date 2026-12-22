// swift-tools-version: 5.9
import PackageDescription

// RimeKit：librime 的 Objective-C++ 桥接 + Swift 包装。
//
// 二进制依赖：运行 `Scripts/fetch-librime-ios.sh` 后，`Vendor/` 下应存在以下 7 个 xcframework
// （来源 imfuxiao/Hamster 固定 commit，MIT；切片含 ios-arm64 + ios-arm64_x86_64-simulator）：
//   librime, boost_filesystem, libglog, libleveldb, libmarisa, libopencc, libyaml-cpp
// 缺少任一 xcframework 时，本包无法被解析。
let package = Package(
    name: "RimeKit",
    platforms: [
        .iOS(.v17),
    ],
    products: [
        .library(name: "RimeKit", targets: ["RimeKit"]),
    ],
    targets: [
        .binaryTarget(name: "librime", path: "Vendor/librime.xcframework"),
        .binaryTarget(name: "boost_filesystem", path: "Vendor/boost_filesystem.xcframework"),
        .binaryTarget(name: "libglog", path: "Vendor/libglog.xcframework"),
        .binaryTarget(name: "libleveldb", path: "Vendor/libleveldb.xcframework"),
        .binaryTarget(name: "libmarisa", path: "Vendor/libmarisa.xcframework"),
        .binaryTarget(name: "libopencc", path: "Vendor/libopencc.xcframework"),
        .binaryTarget(name: "libyamlcpp", path: "Vendor/libyaml-cpp.xcframework"),
        .target(
            name: "CRimeBridge",
            dependencies: [
                "librime",
                "boost_filesystem",
                "libglog",
                "libleveldb",
                "libmarisa",
                "libopencc",
                "libyamlcpp",
            ],
            path: "Sources/CRimeBridge",
            publicHeadersPath: "include",
            cxxSettings: [
                .headerSearchPath("private_include"),
                .unsafeFlags(["-std=c++17", "-fobjc-arc"]),
            ],
            linkerSettings: [
                .linkedLibrary("c++"),
            ]
        ),
        .target(
            name: "RimeKit",
            dependencies: ["CRimeBridge"],
            path: "Sources/RimeKit"
        ),
        .testTarget(
            name: "RimeKitTests",
            dependencies: ["RimeKit"],
            path: "Tests/RimeKitTests",
            resources: [
                .copy("Fixtures"),
            ]
        ),
    ]
)
