# 同桌 · 多人离线桌游平台

房主用 Android 或 iPhone 提供页面和游戏服务，玩家用浏览器加入。运行时无需互联网、账号或额外安装玩家应用。

**当前为阶段 01，工程骨架待验收。** [正式应用](apps/host_app/) 已能从安装包读取 Vue 玩家页面并重复自检。尚未开放房间、扫码或游戏。要复测局域网连接，请打开独立的 [阶段 00 联机原型](poc/README.md)。两款应用可并存。

[文档索引](docs/README.md) · [项目进度](docs/reports/PROGRESS.md) · [阶段报告](docs/reports/phase-01/PHASE_REPORT.md) · [测试与截图](docs/reports/phase-01/TEST_REPORT.md)

## 快速运行

本机通过的环境为 macOS 27.0.1 arm64、Flutter 3.47.7（Dart 3.13.5）、Node.js 24.22.3、pnpm 11.25.0、Python 3.9.6、JDK 17、Android SDK 36、Xcode 27.1。构建脚本使用 POSIX shell。安装依赖时需要联网或完整本地缓存。先运行 `flutter doctor -v` 检查目标平台。

推荐在仓库根目录执行以下命令。`prepare` 会先校验并复制玩家页面。在全新检出中直接运行 Flutter 时，Android 和 iOS 构建也会在缺少 `index.html` 时调用 pnpm 自动准备页面。该步骤需要构建环境能找到 Node.js 和 pnpm。修改 Web 后请再次执行 `prepare` 并完整重建应用。

```sh
./tool/build.sh prepare
cd apps/host_app
flutter devices
flutter run --dart-define=APP_ENV=development
```

多台设备可用 `-d 设备ID` 指定目标。启动“同桌”后，首页应显示“玩家页面已就绪”。关闭无线网络和移动数据，再点“检查玩家页面”，应仍可读取本地文件。这个检查通过应用内部的 shelf 处理器完成，不启动网络监听。

单独查看玩家页面时，完成准备后在仓库根目录运行以下命令，打开 [本机预览](http://127.0.0.1:4173/)。按 Ctrl+C 停止。此预览只提供静态文件。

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

以下命令用于单独复测。最后一条在指定设备安装集成测试应用，体验普通应用时重新运行 `flutter run`。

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
```

[GitHub Actions](.github/workflows/foundation.yml) 在 push、拉取请求及手动触发时运行 Android 与 iOS 两个任务。Android 先验证未准备网页时直接构建的调试包，随后两端共用本地脚本，并检查两个锁文件未发生漂移。工作流不上传安装包或签名凭据。

## 代码边界与约定

| 位置 | 用途 |
|---|---|
| [apps/host_app](apps/host_app/) | Flutter 房主首页与内置资源处理器 |
| [apps/player_web](apps/player_web/) | Vue 3、TypeScript、Vite 玩家页面。构建拒绝引用工程外的业务代码 |
| [packages](packages/) | Dart 工作区。`game_common` 管理环境、错误与日志，`game_protocol` 声明协议版本，`game_models` 保存共享类型。`game_core` 与 `game_plugins` 预留引擎和注册表入口 |
| [test](test/) · [tool](tool/) | 版本、模块边界、流水线与安装包核对 |
| [poc](poc/) | 保留已验证的联机原型，单独维护依赖和安装标识 |

- Dart 包、文件和目录使用 `snake_case`，类型使用 `UpperCamelCase`，成员和 JSON 字段使用 `lowerCamelCase`。Vue 组件文件用 `PascalCase.vue`。
- Flutter 的 `version` 为 `主.次.修订+构建号`，Web 的 `version` 与前三段同步。整数 `protocolVersion` 独立维护。`APP_ENV` 可取 `development` 或 `production`，默认后者。环境只影响诊断输出。
- 内部异常使用 `AppFailure` 和 `FailureCode`。仅允许通过 `AppLogger` 写入预定义的 `AppEvent`，不输出原始异常、地址、令牌和玩家数据。正式网络错误码见 [协议](docs/NETWORK_PROTOCOL.md)。
- 依赖与许可证见 [ADR 005](docs/adr/005-foundation.md)。工作区使用根 `pubspec.lock` 和 `apps/player_web/pnpm-lock.yaml`。Web 产物与 Flutter 资源副本不入库。

## 常见故障

| 现象 | 处理 |
|---|---|
| 显示“无法读取玩家页面”、`AppFailure(invalidBundle)` 或网页仍是旧版 | 停止当前运行，在仓库根目录执行 `./tool/build.sh prepare`，然后进入 `apps/host_app` 执行 `flutter run` 重新安装。旧包缺少的文件无法通过重试或热重载补齐 |
| IDE 或 Xcode 提示找不到 pnpm | 在可使用 Node.js 和 pnpm 的终端运行 `./tool/build.sh prepare`，再回到 IDE 重新构建 |
| 扫描报外部地址、缺失文件或不支持的文件 | 检查报错的产物，改为打包的本地资源。新增格式同时更新扫描和服务白名单并补测试 |
| Rollup 本地模块加载失败 | 确认 Node 24 与机器架构一致，使用 `pnpm build` 或根脚本。网页脚本使用 pnpm 所在的 Node 运行时 |
| 锁文件不一致 | 先核对 Flutter 与 pnpm 版本。主动升级时审查依赖、许可和锁文件变更，再从干净源码复测 |
| 集成测试后 Android 构建找不到测试插件 | 用根脚本重建发布包，保留默认的 Flutter 依赖解析步骤 |
| iPhone 安装或签名失败 | 验证 Team、应用标识、信任与开发者模式。未签名的 Runner.app 仅用于构建检查 |
