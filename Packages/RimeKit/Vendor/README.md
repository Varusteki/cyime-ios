# RimeKit/Vendor

预编译 xcframework 存放目录（**不提交仓库**，由 `Scripts/fetch-librime-ios.sh` 按固定 sha256 下载）。

需要以下 9 个目录：

- `librime.xcframework`
- `boost_atomic.xcframework`
- `boost_filesystem.xcframework`
- `boost_regex.xcframework`
- `boost_system.xcframework`
- `libleveldb.xcframework`
- `libmarisa.xcframework`
- `libopencc.xcframework`
- `libyaml-cpp.xcframework`

来源与版本：`zhanggenlove/LibrimeKit` v0.1.0（BSD-3-Clause 打包仓库），内含 librime 1.16.1
（`-DENABLE_LOGGING=OFF`）、Boost、LevelDB、Marisa、OpenCC、yaml-cpp 的 iOS 静态库切片
（`ios-arm64` + `ios-arm64-simulator`）。各上游组件的许可证见其各自仓库；librime 为 BSD。
