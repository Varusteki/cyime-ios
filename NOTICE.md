# NOTICE / 第三方组件与许可

本仓库（CyIME iOS）是 [CyIME](https://github.com/Cyletix/CyIME) 的 iOS 移植工程，整体以
**GPL-3.0** 许可发布（见 `LICENSE`）。除本仓库新增代码外，运行与构建还涉及以下第三方组件：

| 组件 | 用途 | 许可 | 获取方式 |
|---|---|---|---|
| [CyIME](https://github.com/Cyletix/CyIME)（及上游 Xime） | 布局/主题规则、产品设计来源 | GPL-3.0 | 源码参考 |
| [librime](https://github.com/rime/librime) | Rime 输入法引擎 | BSD-3-Clause | 预编译 xcframework（由脚本从 Hamster 仓库拉取，不随本仓库分发） |
| [Hamster](https://github.com/imfuxiao/Hamster) | Frameworks 预编译二进制来源（MIT 仓库） | MIT（仓库）；各二进制遵循其上游许可 | 固定 commit sparse checkout |
| [Boost](https://www.boost.org/)（filesystem） | librime 依赖 | BSL-1.0 | 同上 |
| [glog](https://github.com/google/glog) | librime 日志 | BSD-3-Clause | 同上 |
| [LevelDB](https://github.com/google/leveldb) | librime 用户词典存储 | BSD-3-Clause | 同上 |
| [marisa-trie](https://github.com/s-yata/marisa-trie) | librime 字典压缩 | BSD-2-Clause / LGPL-2.1（双许可） | 同上 |
| [OpenCC](https://github.com/BYVoid/OpenCC) | 简繁转换（librime 可选依赖） | Apache-2.0 | 同上 |
| [yaml-cpp](https://github.com/jbeder/yaml-cpp) | Rime 配置解析 | MIT | 同上 |

说明：

- `Packages/RimeKit/Sources/CRimeBridge/private_include/rime_api.h` 来自 librime 1.16.1（BSD-3-Clause，保留原版权头）。
- 预编译 xcframework 不提交到本仓库；`Scripts/fetch-librime-ios.sh` 按固定 commit sparse checkout 拉取。
  后续版本会改为从源码构建（见 `README.md`）。
- 测试用 `cyime_test` 方案与词典为自写示例，不含任何第三方词库；雾凇拼音等正式 Rime 方案在其各自许可下另行引入。
- 本仓库不包含、也不分发 CyIME Android 端的模型文件（含训练数据为 CC BY-NC-SA 4.0 的公式手写模型）。
