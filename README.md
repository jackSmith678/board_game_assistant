# 同桌 · 多人离线桌游平台

房主用 Android 或 iPhone 提供页面和游戏服务，玩家用浏览器加入。运行时无需互联网、账号或额外安装玩家应用。

**0.6.5 已启动运行时游戏包重构**。目前可选「词间暗号」（3 至 10 人）或「五题小赛」（2 至 10 人）。房主运行 [apps/host_app](apps/host_app/)，玩家用手机浏览器加入，无需运行 [apps/player_web](apps/player_web/)。[poc](poc/README.md) 仅保留阶段 00 的原型。数字竞猜按负责人决定暂缓。

[文档索引](docs/README.md) · [项目进度](docs/reports/PROGRESS.md) · [词间暗号](docs/GAME_RULES/UNDERCOVER.md) · [五题小赛](docs/GAME_RULES/QUIZ.md) · [内容导入](docs/DATABASE_SCHEMA.md) · [阶段 06 报告](docs/reports/phase-06/PHASE_REPORT.md) · [对局真机验收](docs/reports/phase-06/TEST_REPORT.md) · [大厅真机验收](docs/reports/phase-03/TEST_REPORT.md)

## 阶段 06.5 · 试用独立游戏包

**开发自己的游戏**，从[独立游戏包开发指南](docs/GAME_DEVELOPMENT_GUIDE.md)（[Word 版](docs/同桌独立游戏包开发指南.docx)）开始。跟着[日月默契](games/sun_moon/)编写规则和双端页面，完成自测、受信签名、导入和两人联机。

建房前打开“游戏详情、内容与历史”，点“安装接力示例”即可离线试用。也可导入[同一个 ZIP](apps/host_app/assets/examples/relay.zip)，或填写返回已签名游戏包的 HTTPS 直链。确认来源后返回首页，房主参与时再加入一人即可按座次击掌。游玩期间无需互联网。首次引入原生依赖，旧版本请停掉后重新运行。

[方案 B 与迁移顺序](docs/PHASES/PHASE_06_5_GAME_RUNTIME.md) · [作者打包与公钥配置](docs/GAME_PACKAGE_SPEC.md) · [示例源码](games/relay/) · [阶段 06.5 报告](docs/reports/phase-06.5/PHASE_REPORT.md) · [本批测试和真机验收](docs/reports/phase-06.5/TEST_REPORT.md)

仅支持受信签名、SDK 1.0 和单文件 Web 页面。独立包由房主本地运行 JavaScript，玩家浏览器仅接收自己的视图。两款正式游戏尚待迁移，原有题库与词库仍使用 JSON。游戏包需另行保存，资料库备份不含游戏脚本。

## 快速运行

**拉取代码后直接运行 [apps/host_app](apps/host_app/)。** 仓库已包含通过离线校验的[玩家页面](apps/host_app/assets/player_web/)。在 Android Studio、VS Code 或终端运行 Flutter 都无需安装 Node.js 或 pnpm。

Android 构建 QuickJS 需要 NDK 和 CMake（本机为 28.2.13676358 与 3.22.1）。本机验证环境为 Flutter 3.47.7（Dart 3.13.5）、JDK 17、Android SDK 36，iOS 使用 macOS 27.0.1 arm64 和 Xcode 27.1。安装依赖时需要联网或完整本地缓存。先用 `flutter doctor -v` 检查目标平台，再从仓库根目录执行以下命令。

```sh
cd apps/host_app
flutter pub get
flutter devices
flutter run --dart-define=APP_ENV=development
```

多台设备可用 `-d 设备ID` 指定目标。启动“同桌”后，首页应显示“玩家页面已就绪”。“检查玩家页面”可以离线检查内置文件。点击“创建房间”后才会打开局域网服务。

### 创建房间并加入

1. 让房主和所有玩家连上同一个可互访的可信 Wi-Fi 或个人热点。房主保持在前台，iPhone 可先点“检查本地网络权限”，允许本地网络访问。
2. 在“选择游戏”下选择玩法，按人数调整席位上限。选“参与游戏”时房主占一席，选“仅主持”时房主不占席。点“创建房间”。如有多个地址，请选择与玩家处于同一网络的地址。
3. 玩家 A 扫码，用系统浏览器打开。玩家 B 在浏览器中输入二维码下方的完整地址，含 `http://` 和实际端口，再输入二维码下方醒目标出的 **6 位数字凭证**，保留开头的 0。也可粘贴本站邀请链接。房间号同为 6 位，仅供核对。
4. 玩家分别选头像、输入不同昵称并加入。确认席位后，尝试准备和取消准备。房主切换身份会重置全员准备状态。锁房限制新加入，已入座玩家即使在锁房后也可以在原标签页恢复。
5. 玩「词间暗号」时房主可在名单下方选择词库。所有玩家在线且点“准备”后，房主点“开始游戏”。参与游戏的房主也要准备。
6. 「五题小赛」每局 5 题，点选即提交，每题 20 秒，答对加 1 分。「词间暗号」点“查看我的暗号”，按座次提交公开线索。每人 45 秒，超时跳过。匿名投票 30 秒，可弃票。平票只加投一次，再平或全弃票则平局。结算后房主点“返回大厅”，全员重新准备可再开局。
7. 玩家离线期间仍会计时。只要房主服务持续运行，已连接过的玩家锁屏或离线 2 小时后，连回原网络并打开原标签页，可恢复原席位并看到最新局面。想保留当前回合请先由房主暂停。主动离开按永久退出处理。
8. 房主关闭房间后，在线玩家收到提示，原链接和会话失效。重新建房需使用新邀请。测试时请遮挡二维码和凭证，HTTP 与 WebSocket 流量没有加密。

### 管理内容与本地历史

建房前点“游戏详情、内容与历史”。在这里启用或停用游戏，逐条编辑当前题库或词库，或先“导出模板”，编辑 UTF-8 JSON 后导入。保存前填写内容来源。可恢复上一版或内置内容，也可将两款游戏的内容和设置备份到文件。[格式、上限与恢复说明](docs/DATABASE_SCHEMA.md)

关房后可在同一入口查看和清除本机匿名历史。记录不含昵称、个人选择或私密牌。终止房主进程后无法续局。

仅调试静态页面时，在仓库根目录运行以下命令，打开 [本机预览](http://127.0.0.1:4173/)。预览不提供房间接口。按 Ctrl+C 停止。

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory apps/host_app/assets/player_web
```

## 验证引擎与对局

在仓库根目录执行以下命令，验证引擎、正式插件、房主界面和两种模式的 10 人 WebSocket 对局。无需安装 Node.js。

```sh
(cd apps/host_app && flutter pub get)
dart test test/game_core_test.dart test/undercover_test.dart test/quiz_test.dart test/content_test.dart
(cd apps/host_app && flutter test test/game_room_test.dart test/lobby_server_test.dart test/undercover_server_test.dart test/undercover_view_test.dart)
```

## 构建与测试

修改玩家网页或执行完整构建时，需要 Node.js 24（本机 24.22.3）和 pnpm 11.25.0。下表在仓库根目录使用 POSIX shell 执行，完整检查还使用 Python 3（本机 3.9.6）。

**修改 `apps/player_web` 后**，运行 `./tool/build.sh prepare`。也可以在 `apps/player_web` 运行 `pnpm run build:host` 单独更新页面。停止并重新运行 Flutter，提交网页源码时一并提交 `apps/host_app/assets/player_web/` 的新增、修改和删除。不要手改生成文件。

| 命令 | 结果 |
|---|---|
| `./tool/build.sh prepare` | 锁定安装，Vue 类型检查，Vite 构建，离线校验及复制，Flutter 依赖解析 |
| `./tool/build.sh check` | 完成准备，另做格式化检查、分析、Web、Dart、Python 和 Flutter 测试 |
| `./tool/build.sh android` | 完成检查，生成 `apps/host_app/build/app/outputs/flutter-apk/app-release.apk` 并核对内置资源 |
| `./tool/build.sh ios` | 在 Mac 完成检查，生成 `apps/host_app/build/ios/iphoneos/Runner.app` 并核对内置资源，未签名 |
| `./tool/build.sh all` | 在配置了两端工具链的 Mac 上检查一次，依次构建两个平台 |

Android 测试包使用调试密钥，不能作为商店发布包。iPhone 真机需先在 `apps/host_app` 执行 `flutter pub get`，用 Xcode 打开 `apps/host_app/ios/Runner.xcworkspace`，选 Runner 应用目标，在 Signing & Capabilities 选择自己的 Team。若应用标识冲突，改为自己的唯一标识。连接并信任设备后，在 `apps/host_app` 执行 `flutter run --release -d 设备ID`。不要提交个人签名配置。

以下命令用于单独复测。最后五条在指定设备安装集成测试应用，体验普通应用时重新运行 `flutter run`。

```sh
./tool/build.sh prepare
(cd apps/player_web && pnpm format && pnpm test)
dart format --output=none --set-exit-if-changed packages test tool/package_game.dart apps/host_app/lib apps/host_app/test apps/host_app/integration_test
flutter analyze --no-pub
dart test
python3 -B -m unittest discover -s tool -p 'test_*.py'
(cd apps/host_app && flutter test --no-pub)
cd apps/host_app
flutter test --no-pub integration_test/bundle_test.dart -d 设备ID
flutter test --no-pub integration_test/room_test.dart -d 设备ID
flutter test --no-pub integration_test/library_test.dart -d 设备ID
flutter test --no-pub integration_test/undercover_test.dart -d 设备ID
flutter test --no-pub integration_test/runtime_test.dart -d 设备ID \
  --dart-define="RELAY_UPDATE=$(openssl base64 -A -in ../../games/relay-1.0.1.zip)"
```

[GitHub Actions](.github/workflows/foundation.yml) 在 push、拉取请求及手动触发时运行 Android 与 iOS 两个任务。安装 Web 依赖前，两端先检查随仓库分发的页面，Android 还会直接构建调试包。随后从源码重建网页，核对锁文件与仓库中的网页副本，并逐字节比对安装包内的玩家页面和签名示例 ZIP。工作流不上传安装包或签名凭据。

## 代码边界与约定

| 位置 | 用途 |
|---|---|
| [apps/host_app](apps/host_app/) | Flutter 房主控制台、房间协调器、内置网页、HTTP 和 WebSocket 服务 |
| [apps/player_web](apps/player_web/) | Vue 3、TypeScript、Vite 玩家页面。构建拒绝引用工程外的业务代码 |
| [packages](packages/) | Dart 工作区。`game_common` 管理环境、错误与日志，`game_protocol` 声明协议版本与错误码，`game_models` 保存共享类型。`game_core` 定义纯 Dart 插件契约和对局协调器，`game_plugins` 按游戏 ID 和版本注册插件 |
| [game_runtime](packages/game_runtime/) · [games](games/) | Dart 运行时适配器与独立游戏源码。房主程序使用 QuickJS 和 WebView，详情见 [ADR 011](docs/adr/011-game-packages.md) |
| [test](test/) · [tool](tool/) | 版本、模块边界、流水线与安装包核对 |
| [poc](poc/) | 保留已验证的联机原型，单独维护依赖和安装标识 |

- Dart 包、文件和目录使用 `snake_case`，类型使用 `UpperCamelCase`，成员和 JSON 字段使用 `lowerCamelCase`。Vue 组件文件用 `PascalCase.vue`。
- Flutter 的 `version` 为 `主.次.修订+构建号`，Web 的 `version` 与前三段同步。整数 `protocolVersion` 独立维护。`APP_ENV` 可取 `development` 或 `production`，默认后者。环境只影响诊断输出。
- 内部异常使用 `AppFailure` 和 `FailureCode`。仅允许通过 `AppLogger` 写入预定义的 `AppEvent`，不输出原始异常、地址、令牌和玩家数据。正式网络错误码见 [协议](docs/NETWORK_PROTOCOL.md)。
- 依赖与许可证见 [工程骨架](docs/adr/005-foundation.md)、[房间系统](docs/adr/006-lobby.md)、[断线恢复](docs/adr/007-realtime.md)、[资料库](docs/adr/010-local-library.md) 和 [独立包](docs/adr/011-game-packages.md)。工作区使用根 `pubspec.lock` 和 `apps/player_web/pnpm-lock.yaml`。只提交经过校验的 Flutter 网页副本，忽略 `dist` 和 `node_modules`。

## 常见故障

| 现象 | 处理 |
|---|---|
| 建房后手机打不开网页 | 保持房主应用在前台，检查 iOS 本地网络权限、访客隔离、VPN 和浏览器是否使用 HTTP。点“刷新地址”，按屏幕显示的 IP 和端口重试。本机健康检查只能说明服务正在运行 |
| 加入时提示操作太快 | 手动凭证每来源每分钟允许失败 5 次，全房 30 次。可扫码加入或等到下一窗口再试。房间号无法用于加入 |
| 玩家显示连接中断 | 保留原标签页，恢复到相同网络，等待自动重连或点“立即重试”。完成首次连接后，房主服务从检测到断线起默认保留席位 2 小时 5 分钟，其中 5 分钟用于解锁和联网。过期后重新扫码或输入凭证 |
| 显示“无法读取玩家页面”、`AppFailure(invalidBundle)` 或网页仍是旧版 | 确认已拉取完整的 `apps/host_app/assets/player_web/`。在 `apps/host_app` 运行 `flutter test test/asset_web_host_test.dart`，通过后停止应用并执行 `flutter run` 重新安装。若本地改了网页，先重新生成 |
| `:app:preparePlayerWeb` 启动 `pnpm` 失败 | 旧版工程会在缺少网页时调用 pnpm。更新到包含内置网页的版本，确认打开的是 `apps/host_app`，停止旧构建后重新运行。暂时无法更新时，在有 Node.js 24 和 pnpm 11.25.0 的终端执行 `./tool/build.sh prepare` |
| 扫描报外部地址、缺失文件或不支持的文件 | 检查报错的产物，改为打包的本地资源。新增格式同时更新扫描和服务白名单并补测试 |
| Rollup 本地模块加载失败 | 确认 Node 24 与机器架构一致，使用 `pnpm build` 或根脚本。网页脚本使用 pnpm 所在的 Node 运行时 |
| 锁文件不一致 | 先核对 Flutter 与 pnpm 版本。主动升级时审查依赖、许可和锁文件变更，再从干净源码复测 |
| 集成测试后 Android 构建找不到测试插件 | 用根脚本重建发布包，保留默认的 Flutter 依赖解析步骤 |
| iPhone 安装或签名失败 | 验证 Team、应用标识、信任与开发者模式。未签名的 Runner.app 仅用于构建检查 |
