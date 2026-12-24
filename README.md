# 同桌 · 多人离线桌游平台

房主用 Android 或 iPhone 提供页面和游戏服务，玩家用浏览器加入。运行时无需互联网、账号或额外安装玩家应用。

**阶段 03 已支持 6 位数字凭证和断线自动恢复，待真机验收。** 房主请运行 [apps/host_app](apps/host_app/)。玩家用手机浏览器访问房主提供的页面，无需运行 [apps/player_web](apps/player_web/)。[poc](poc/README.md) 仅保留阶段 00 的原型。当前版本可准备、取消、锁房、移除和关闭房间，尚未开放游戏。

[文档索引](docs/README.md) · [项目进度](docs/reports/PROGRESS.md) · [阶段报告](docs/reports/phase-03/PHASE_REPORT.md) · [真机验收清单](docs/reports/phase-03/TEST_REPORT.md)

## 快速运行

本机通过的环境为 macOS 27.0.1 arm64、Flutter 3.47.7（Dart 3.13.5）、Node.js 24.22.3、pnpm 11.25.0、Python 3.9.6、JDK 17、Android SDK 36、Xcode 27.1。构建脚本使用 POSIX shell。安装依赖时需要联网或完整本地缓存。先运行 `flutter doctor -v` 检查目标平台。

推荐在仓库根目录执行以下命令。`prepare` 会先校验并复制玩家页面。在全新检出中直接运行 Flutter 时，Android 和 iOS 构建也会在缺少 `index.html` 时调用 pnpm 自动准备页面。该步骤需要构建环境能找到 Node.js 和 pnpm。修改 Web 后请再次执行 `prepare` 并完整重建应用。

```sh
./tool/build.sh prepare
cd apps/host_app
flutter devices
flutter run --dart-define=APP_ENV=development
```

多台设备可用 `-d 设备ID` 指定目标。启动“同桌”后，首页应显示“玩家页面已就绪”。“检查玩家页面”可以离线检查内置文件。点击“创建房间”后才会打开局域网服务。

### 两位玩家加入

1. 让房主和两位玩家连上同一个可互访的可信 Wi-Fi 或个人热点。房主保持在前台，iPhone 可先点“检查本地网络权限”，允许本地网络访问。
2. 房主选择“参与游戏”并设置至少 3 席，或选择“仅主持”并设置至少 2 席。点“创建房间”。如有多个地址，请选择与玩家处于同一网络的地址。
3. 玩家 A 扫码，用系统浏览器打开。玩家 B 在浏览器中输入二维码下方的完整地址，含 `http://` 和实际端口，再输入二维码下方醒目标出的 **6 位数字凭证**，保留开头的 0。也可粘贴本站邀请链接。房间号同为 6 位，仅供核对。
4. 两人分别选头像、输入不同昵称并加入。确认席位后，尝试准备和取消准备。房主切换身份会重置全员准备状态。锁房限制新加入，已入座玩家即使在锁房后也可以在原标签页恢复。
5. 玩家 B 关闭 Wi-Fi 和移动数据，玩家 A 修改准备状态。B 锁屏或离线满 2 小时后，连回原网络并打开原标签页，应自动回到原席位并看到最新状态。刷新同一标签页也应保留身份。
6. 房主关闭房间后，在线玩家收到提示，原链接和会话失效。重新建房需使用新邀请。测试时请遮挡二维码和凭证，HTTP 与 WebSocket 流量没有加密。

仅调试静态页面时，在仓库根目录运行以下命令，打开 [本机预览](http://127.0.0.1:4173/)。预览不提供房间接口。按 Ctrl+C 停止。

```sh
python3 -m http.server 4173 --bind 127.0.0.1 --directory apps/player_web/dist
```

## 构建与测试

所有命令均在仓库根目录执行。准备、检查与打包入口为 [tool/build.sh](tool/build.sh)。

| 命令 | 结果 |
|---|---|
| `./tool/build.sh prepare` | 锁定安装，Vue 类型检查，Vite 构建，离线校验及复制，Flutter 依赖解析 |
| `./tool/build.sh check` | 完成准备，另做格式化检查、分析、Web、Dart、Python 和 Flutter 测试 |
| `./tool/build.sh android` | 完成检查，生成 `apps/host_app/build/app/outputs/flutter-apk/app-release.apk` 并核对内置资源 |
| `./tool/build.sh ios` | 在 Mac 完成检查，生成 `apps/host_app/build/ios/iphoneos/Runner.app` 并核对内置资源，未签名 |
| `./tool/build.sh all` | 在配置了两端工具链的 Mac 上检查一次，依次构建两个平台 |

Android 测试包使用调试密钥，不能作为商店发布包。iPhone 真机需先执行 `prepare`，用 Xcode 打开 `apps/host_app/ios/Runner.xcworkspace`，选 Runner 应用目标，在 Signing & Capabilities 选择自己的 Team。若应用标识冲突，改为自己的唯一标识。连接并信任设备后，在 `apps/host_app` 执行 `flutter run --release -d 设备ID`。不要提交个人签名配置。

以下命令用于单独复测。最后两条在指定设备安装集成测试应用，体验普通应用时重新运行 `flutter run`。

```sh
./tool/build.sh prepare
(cd apps/player_web && pnpm format && pnpm test)
dart format --output=none --set-exit-if-changed packages test apps/host_app/lib apps/host_app/test apps/host_app/integration_test
flutter analyze --no-pub
dart test
python3 -B -m unittest discover -s tool -p 'test_*.py'
(cd apps/host_app && flutter test --no-pub)
cd apps/host_app
flutter test --no-pub integration_test/bundle_test.dart -d 设备ID
flutter test --no-pub integration_test/room_test.dart -d 设备ID
```

[GitHub Actions](.github/workflows/foundation.yml) 在 push、拉取请求及手动触发时运行 Android 与 iOS 两个任务。Android 先验证未准备网页时直接构建的调试包，随后两端共用本地脚本，并检查两个锁文件未发生漂移。工作流不上传安装包或签名凭据。

## 代码边界与约定

| 位置 | 用途 |
|---|---|
| [apps/host_app](apps/host_app/) | Flutter 房主控制台、房间协调器、内置网页、HTTP 和 WebSocket 服务 |
| [apps/player_web](apps/player_web/) | Vue 3、TypeScript、Vite 玩家页面。构建拒绝引用工程外的业务代码 |
| [packages](packages/) | Dart 工作区。`game_common` 管理环境、错误与日志，`game_protocol` 声明协议版本与错误码，`game_models` 保存共享类型。`game_core` 与 `game_plugins` 预留引擎和注册表入口 |
| [test](test/) · [tool](tool/) | 版本、模块边界、流水线与安装包核对 |
| [poc](poc/) | 保留已验证的联机原型，单独维护依赖和安装标识 |

- Dart 包、文件和目录使用 `snake_case`，类型使用 `UpperCamelCase`，成员和 JSON 字段使用 `lowerCamelCase`。Vue 组件文件用 `PascalCase.vue`。
- Flutter 的 `version` 为 `主.次.修订+构建号`，Web 的 `version` 与前三段同步。整数 `protocolVersion` 独立维护。`APP_ENV` 可取 `development` 或 `production`，默认后者。环境只影响诊断输出。
- 内部异常使用 `AppFailure` 和 `FailureCode`。仅允许通过 `AppLogger` 写入预定义的 `AppEvent`，不输出原始异常、地址、令牌和玩家数据。正式网络错误码见 [协议](docs/NETWORK_PROTOCOL.md)。
- 依赖与许可证见 [工程骨架](docs/adr/005-foundation.md)、[房间系统](docs/adr/006-lobby.md) 和 [断线恢复](docs/adr/007-realtime.md)。工作区使用根 `pubspec.lock` 和 `apps/player_web/pnpm-lock.yaml`。Web 产物与 Flutter 资源副本不入库。

## 常见故障

| 现象 | 处理 |
|---|---|
| 建房后手机打不开网页 | 保持房主应用在前台，检查 iOS 本地网络权限、访客隔离、VPN 和浏览器是否使用 HTTP。点“刷新地址”，按屏幕显示的 IP 和端口重试。本机健康检查只能说明服务正在运行 |
| 加入时提示操作太快 | 手动凭证每来源每分钟允许失败 5 次，全房 30 次。可扫码加入或等到下一窗口再试。房间号无法用于加入 |
| 玩家显示连接中断 | 保留原标签页，恢复到相同网络，等待自动重连或点“立即重试”。完成首次连接后，房主服务从检测到断线起默认保留席位 2 小时 5 分钟，其中 5 分钟用于解锁和联网。过期后重新扫码或输入凭证 |
| 显示“无法读取玩家页面”、`AppFailure(invalidBundle)` 或网页仍是旧版 | 停止当前运行，在仓库根目录执行 `./tool/build.sh prepare`，然后进入 `apps/host_app` 执行 `flutter run` 重新安装。旧包缺少的文件无法通过重试或热重载补齐 |
| IDE 或 Xcode 提示找不到 pnpm | 在可使用 Node.js 和 pnpm 的终端运行 `./tool/build.sh prepare`，再回到 IDE 重新构建 |
| 扫描报外部地址、缺失文件或不支持的文件 | 检查报错的产物，改为打包的本地资源。新增格式同时更新扫描和服务白名单并补测试 |
| Rollup 本地模块加载失败 | 确认 Node 24 与机器架构一致，使用 `pnpm build` 或根脚本。网页脚本使用 pnpm 所在的 Node 运行时 |
| 锁文件不一致 | 先核对 Flutter 与 pnpm 版本。主动升级时审查依赖、许可和锁文件变更，再从干净源码复测 |
| 集成测试后 Android 构建找不到测试插件 | 用根脚本重建发布包，保留默认的 Flutter 依赖解析步骤 |
| iPhone 安装或签名失败 | 验证 Team、应用标识、信任与开发者模式。未签名的 Runner.app 仅用于构建检查 |
