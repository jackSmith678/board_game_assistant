# 阶段 01 测试报告

2026-12-23，`main` 分支 `2ffa164` 加本轮工作区变更。房主 `0.1.0+1`，网页 `0.1.0`。本轮围绕 AC-08 验证内置页面、自检和构建边界。

## 如何验收本阶段

1. 通过 [仓库说明](../../../README.md) 安装“同桌”。原型“同桌联机测试”仍可独立使用，两个应用的图标相似，请按名称区分。
2. 首次打开“同桌”应显示“玩家页面已就绪”和已读取 4 个文件。关闭 Wi-Fi 和移动数据，完全退出再打开，点“检查玩家页面”。确认仍能读取 4 个文件。参考 [Android 截图](evidence/android.png)。
3. 如需核对玩家页面，运行仓库首页的本机预览命令。检查 [图标、两枚骰子和文字](evidence/browser.png)，展开“如何检查离线显示？”后刷新。阶段 01 无局域网监听、扫码和建房入口。
4. 反馈时请注明系统版本、安装方式、断网前后提示和任何异常截图。不要附个人签名、序列号或凭证。

## 测试环境

| 批次 | 环境 | 网络与方式 |
|---|---|---|
| F01、F02、F03 | macOS 27.0.1 arm64，Flutter 3.47.7，Dart 3.13.5，JDK 17，Android SDK 36，Xcode 27.1，Python 3.9.6 | Node.js 24.22.3，pnpm 11.25.0。使用现有 SDK 和机器级依赖缓存，新源码副本不带仓库内生成物 |
| F04 Android | Medium Phone API 37 模拟器 | debug 集成测试。另安装 release APK，关闭模拟器 Wi-Fi 与移动数据，冷启动后点击自检 |
| F04 iOS | iPhone 18 Pro 模拟器，iOS 27.0 | debug 集成测试。通过进程内处理器读真实打包文件，无本地网络授权操作 |
| F05 | 桌面 Chrome 158.0.8127.108，320、390、844 像素宽 | 从 APK 解出页面文件，由临时本机静态服务器提供。只允许本机来源，记录页面请求和错误 |
| F06 | 工作流静态检查及本机 CI 模式 | 托管 Ubuntu、macOS 作业未触发 |

## 用例与结果

| 用例 | 操作与预期 | 实际结果 | 结论 | 证据 |
|---|---|---|---|---|
| F01 构建复现 | 原工作区和干净源码副本各运行全量脚本，对照锁文件、产物和包内文件 | 均退出 0。APK 45.1 MB，未签名 Runner.app 14.7 MB。4 个文件内容及两份锁文件一致 | 通过 | [工作区](evidence/workspace.txt) · [干净构建](evidence/clean-build.txt) · [摘要](evidence/checks.txt) |
| F02 本地检查 | 验证版本、环境、日志、依赖、静态路由、失败重试、资源读取和缺失文件 | Node 16、Dart 4、Python 2、Flutter 6 项均通过 | 通过 | [测试日志](evidence/clean-build.txt) |
| F03 反向验证 | 在临时源码副本分别加入外部 CSS 图片与来自 host_app 的脚本。两次构建都应拒绝且不得覆盖已校验资源 | 分别在离线扫描与 Vite 模块检查处非零退出。每次比较原有资源目录均无差异 | 通过 | [拦截信息](evidence/checks.txt) |
| F04 双平台启动 | 从两端资源清单读取页面，首页自检后再次点击检查 | 每个平台各通过 1 次。Android 在关闭无线网和移动数据后冷启动、再次检查均显示 4 个文件 | 通过 | [集成日志](evidence/integration.txt) · [Android 截图](evidence/android.png) |
| F05 浏览器 | 加载 APK 内的静态网页，展开说明，核对图标、请求和页面宽度 | 3 种宽度均无横向溢出、无页面报错、无外部请求 | 通过 | [网页截图](evidence/browser.png) · [请求记录](evidence/browser.txt) |
| F06 托管 CI | 远端按矩阵执行平台作业并检查锁文件 | 本地已验证 YAML、触发事件、矩阵和共享脚本。未推送远端 | 未执行 | [工作流](../../../.github/workflows/foundation.yml) |

按 F01 至 F06 计，通过 5、未通过 0、未执行 1、不适用 0。按本地测试执行数计，通过 30、未通过 0、未执行 0、不适用 0。未将重复构建、额外浏览器检查或预期被拒绝的构建重复计入本地测试数。

## 命令与退出状态

命令以仓库根目录为起点。完整执行顺序见 [构建脚本](../../../tool/build.sh)，两次日志见 [工作区](evidence/workspace.txt) 与 [干净副本](evidence/clean-build.txt)。设备 ID 用占位符表示。

| 位置 | 命令 | 状态 |
|---|---|---|
| 根目录 | `CI=true ./tool/build.sh all` | 两次 0 |
| apps/player_web | `pnpm install --frozen-lockfile`、`pnpm format`、`pnpm test`、`pnpm build` | 均为 0，含 vue-tsc、Vite 和离线扫描 |
| apps/host_app | `flutter pub get --enforce-lockfile`、`flutter test --no-pub --reporter expanded` | 均为 0 |
| 根目录 | `dart format --output=none --set-exit-if-changed test packages apps/host_app/lib apps/host_app/test apps/host_app/integration_test`、`flutter analyze --no-pub` | 均为 0，13 个 Dart 文件未改动，无分析问题 |
| 根目录 | `dart test --reporter expanded`、`python3 -B -m unittest discover -s tool -p 'test_*.py'` | 均为 0 |
| apps/host_app | `flutter build apk --release --dart-define=APP_ENV=production`、`flutter build ios --release --no-codesign --dart-define=APP_ENV=production` | 均为 0 |
| 根目录 | `python3 tool/verify_bundle.py 产物路径` | APK 与 Runner.app 分别为 0 |
| apps/host_app | `flutter test --no-pub integration_test/bundle_test.dart -d 设备ID -r expanded` | Android 与 iOS 模拟器分别为 0 |
| 负例副本 apps/player_web | 分别注入单个拒绝样例后执行 `pnpm build` | 均按预期非零退出，未改动工作区 |

## 缺陷与复测

| 用例 | 发现与处理 | 阻塞情况 | 复测 |
|---|---|---|---|
| F01、F03 | 开发环境里 Node 与 pnpm 使用不同运行时，Rollup 原生模块加载失败。网页脚本改为优先使用 pnpm 的 Node | 已解除 | Codex，2026-12-23，默认终端环境全量脚本通过 |
| F03 | 公共图标的绝对路径触发模块边界检查。移入 src 由 Vite 生成文件名，保留跨目录拒绝规则 | 已解除 | Codex，同日构建和跨目录负例通过 |
| F03 | 初版命名空间例外会放行相同 URL 的 fetch 和 CSS 引用。已限定例外所在的声明上下文 | 已解除 | Codex，同日补充两个负例，16 项 Node 测试通过 |
| F06 | 无远端运行记录。后续正常推送或拉取请求触发时核对两平台作业 | 待远端核实 | 保留未执行状态 |

本轮不涉及真实玩家身份、令牌、房间或游戏状态。静态扫描和本机浏览器检查无法证明真实手机在复杂网络下的运行情况，相关测试仍按 [验收矩阵](../../TEST_STRATEGY.md) 继续。

## 2026-12-23 补测 · 直接启动缺少玩家页面

基线为 `58b8902` 加本次修复。首轮干净构建使用统一脚本，漏测了未执行准备步骤时从 IDE 或 Flutter 直接启动的路径。

| 场景 | 观察结果 |
|---|---|
| 修复前，从干净检出直接构建 Android 调试包 | Flutter 提示目录不存在仍生成 APK。资源清单仅 2 字节，首页显示“无法读取玩家页面”。再次点击触发未捕获的 `AppFailure(invalidBundle)` |
| 只更新错误处理，刻意保留缺页的调试包 | Android API 37 模拟器显示重新构建并安装的提示，连续重试未出现未捕获异常 |
| 全新源码直接运行 `flutter run --no-resident` 或 `flutter build apk --debug` | 自动准备页面，调试包中的 4 个文件均与 dist 一致。已将直接调试构建加入 Android CI，远端未运行 |
| 全新源码执行 `flutter build ios --release --no-codesign` | 生成含 4 个文件的未签名应用，文件比对通过 |
| `CI=true ./tool/build.sh all` | 本轮 30 项测试通过，静态分析与双端构建通过。Android 调试包与 release 测试包均在关闭 Wi-Fi 和移动数据后冷启动、重复检查成功 |

见 [复测记录](evidence/entry-regression.txt) 和 [离线截图](evidence/android-offline-recheck.png)。本轮使用模拟器，用户原手机上的安装包仍需更新。
