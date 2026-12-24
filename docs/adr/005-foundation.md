# ADR 005 正式工程与离线资源构建

2026-12-23。阶段 01 已按项目技术基线实现，待负责人验收。依据为 [阶段 01 任务](../PHASES/PHASE_01_FOUNDATION.md) 和负责人确认阶段 00 双平台连接通过后启动下一步的指示。本记录不改变房间、会话或游戏设计。

## 问题、选项与决定

原型直接把产物输出到 Flutter 目录，无法在写入前验证全部文件，且混有端口测试等诊断能力。正式工程保留独立 Vite `dist`，先扫描再复制。阶段 01 最初仅在本地生成 Flutter 副本，以避免源文件与发布页不一致。

2026-12-24 更新。新设备拉取代码后可能缺少 pnpm，IDE 也可能无法访问终端中的工具路径。将已校验的 [Flutter 网页副本](../../apps/host_app/assets/player_web/) 随源码分发，继续忽略 `dist` 和 `node_modules`。Gradle 和 Xcode 直接打包该副本。修改网页时需重新生成副本并同步提交。[持续集成](../../.github/workflows/foundation.yml) 在安装 Web 依赖前验证仓库中的页面，随后从锁定的源码和依赖重建，检查副本有无新增、删除或变更的文件。

Flutter 应用和五个 Dart 包使用原生 Pub workspace，共用根锁文件。Vue 是独立的 pnpm 工程，Vite 构建时检查模块来源。没有引入额外的任务调度框架。游戏核心和插件只建立库入口，实际契约与实现按阶段 04 推进。房间采用哪一种加入和同步方案仍由 ADR 001、002 决定。

## 关键依赖与许可

以下版本从本次锁文件及安装包清单核对，许可取自本地分发包的 LICENSE 或 package.json。记录覆盖直接依赖，完整传递依赖与发布声明在发布阶段复核。

| 工具或依赖 | 锁定或验证版本 | 许可 | 用途 |
|---|---|---|---|
| Flutter SDK、flutter_test、integration_test | 3.47.7，Dart 3.13.5 | BSD-3-Clause | 双端界面、组件和设备测试 |
| shelf | 1.4.3 | BSD-3-Clause | 处理进程内资源请求 |
| lints、flutter_lints、test | 6.1.0、6.0.0、1.31.1 | BSD-3-Clause | 静态规则、工作区测试 |
| yaml | 3.1.4 | MIT | 测试读取包声明和版本 |
| Vue | 3.5.48 | MIT | 玩家端渲染 |
| TypeScript | 5.9.3 | Apache-2.0 | 类型检查 |
| Vite、@vitejs/plugin-vue、vue-tsc | 7.3.8、6.1.2、3.4.4 | MIT | 编译、打包及 Vue 类型检查 |
| Prettier | 3.6.2 | MIT | Web 格式检查，仅开发使用 |

锁文件见 [Pub](../../pubspec.lock) 和 [pnpm](../../apps/player_web/pnpm-lock.yaml)。Node.js、Python 和 shell 只参与开发或构建。发布模式 Android 仍使用测试签名，iOS 只进行无签名构建。

## 影响、验证与回退

- [构建脚本](../../tool/build.sh) 先检查锁文件并编译，验证 [Web 产物](../../apps/player_web/scripts/offline.mjs) 后替换 Flutter 资源目录。每个资源使用单层文件名。拒绝目录、符号链接、缺失引用、未支持格式和可识别的外部 URL。仅允许 Vue 内部命名空间及错误说明等特定常量。
- [资源处理器](../../apps/host_app/lib/infrastructure/asset_web_host.dart) 仅访问资源清单内文件，限定类型和页面导航回退。错误路由与缺失资源不回退首页。使用同源内容安全策略。运行时诊断不创建局域网服务。
- 完整构建对照 `dist` 核对安装包中的路径集合和文件字节。静态扫描不能穷尽动态拼接地址，仍需浏览器请求记录和后续断网测试。测试见 [阶段 01 报告](../reports/phase-01/TEST_REPORT.md)。
- 回退可恢复正式工程和锁文件的上一版本，或独立运行 [阶段 00 原型](../../poc/README.md)。两个应用使用不同标识，本阶段无数据迁移。
