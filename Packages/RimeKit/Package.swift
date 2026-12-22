// swift-tools-version: 5.9
import PackageDescription

// RimeKit：librime 1.16.1 的 Objective-C++ 桥接 + Swift 包装。
//
// 二进制依赖：运行 `Scripts/fetch-librime-ios.sh` 后，`Vendor/` 下应存在以下 9 个 xcframework
// （预编译产物来自 LibrimeKit v0.1.0，librime 1.16.1，`-DENABLE_LOGGING=OFF`）：
//   librime, boost_atomic, boost_filesystem, boost_regex, boost_system,
//   libleveldb, libmarisa, libopencc, libyaml-cpp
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
        .binaryTarget(name: "boost_atomic", path: "Vendor/boost_atomic.xcframework"),
        .binaryTarget(name: "boost_filesystem", path: "Vendor/boost_filesystem.xcframework"),
        .binaryTarget(name: "boost_regex", path: "Vendor/boost_regex.xcframework"),
        .binaryTarget(name: "boost_system", path: "Vendor/boost_system.xcframework"),
        .binaryTarget(name: "libleveldb", path: "Vendor/libleveldb.xcframework"),
        .binaryTarget(name: "libmarisa", path: "Vendor/libmarisa.xcframework"),
        .binaryTarget(name: "libopencc", path: "Vendor/libopencc.xcframework"),
        .binaryTarget(name: "libyaml-cpp", path: "Vendor/libyaml-cpp.xcframework"),
        .target(
            name: "CRimeBridge",
            dependencies: [
                "librime",
                "boost_atomic",
                "boost_filesystem",
                "boost_regex",
                "boost_system",
                "libleveldb",
                "libmarisa",
                "libopencc",
                "libyaml-cpp",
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
