# RimeKit/Vendor

预编译 xcframework 存放目录（**不提交仓库**，由 `Scripts/fetch-librime-ios.sh` 拉取）。

需要以下 7 个目录：

- `librime.xcframework`
- `boost_filesystem.xcframework`
- `libglog.xcframework`
- `libleveldb.xcframework`
- `libmarisa.xcframework`
- `libopencc.xcframework`
- `libyaml-cpp.xcframework`

来源：`imfuxiao/Hamster`（MIT）仓库 `Frameworks/` 目录，固定 commit
`6fdc80b2bec64dd2f15d29f60e44c78f2b27b571`。切片：`ios-arm64`（真机）+
`ios-arm64_x86_64-simulator`（模拟器）。各上游组件许可证见仓库根目录 `NOTICE.md`。
