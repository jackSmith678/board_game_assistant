# 阶段 00 局域网验证原型

使用房主手机提供 HTTP 页面和 WebSocket 编号回送。玩家手机只需要浏览器。原型不创建正式房间，不处理游戏、身份或私密数据。仅在可信的测试网络中运行，用完点“停止服务”。

## 直接体验

1. Android 房主可安装本机生成的 `host/build/app/outputs/flutter-apk/app-release.apk`。这是调试密钥签名的测试包，不用于分发。iPhone 房主的安装方式见下文。
2. 两台手机连同一局域网。房主打开“同桌联机测试”，保持前台，点“启动服务”。首次测试保留备用端口开关关闭。多地址时可点选地址切换二维码。
3. 另一台手机扫码或输入完整的 `http://IP:端口/`。确认显示“已连接”，点“发送测试消息”。浏览器出现编号和耗时，房主端应出现相同的“已回送 #1”记录。
4. 点“打开嵌套页面”，在新页面再发一条。刷新网页会建立新连接，编号重新从 1 开始。
5. 房主停止后检查玩家页面提示。点“复制记录”可复制最近 50 条含时间的事件。真机细则和记录表见 [阶段 00 测试报告](../docs/reports/phase-00/TEST_REPORT.md)。

## 从源码运行

已验证环境为 Flutter 3.47.7、Dart 3.13.5、Node.js 24、pnpm 11.25.0、JDK 17 和 Android SDK 36。iOS 使用 macOS 和 Xcode 27.1。首次下载构建依赖需要联网。断网验证从安装完成后开始。

从仓库根目录执行以下命令。测试页由 Vite 构建到 `poc/host/assets/web/`，由 Flutter 打包。构建目录不纳入 Git。

```sh
./poc/prepare.sh
cd poc/host
flutter devices
flutter run --release -d <设备ID>
```

将 `<设备ID>` 替换为真实标识。模拟器使用 `flutter run -d <设备ID>`。仅重新加载 Flutter 无法替代重新打包 Web 产物。

### iPhone 真机

用数据线连接并信任 Mac，在 Xcode 打开 `poc/host/ios/Runner.xcworkspace`。选择 Runner 应用目标，在 Signing & Capabilities 中选择自己的 Team。若标识已占用，将 `dev.boardgame.lanPoc` 改成你的唯一标识。按设备提示配置开发者模式，随后用上方 release 命令安装。未签名的 Runner.app 无法直接安装。不要提交团队信息、证书或私钥。

首次验证权限时点“检查权限”。按系统提示选择拒绝，记录提示，再通过“打开设置”允许“本地网络”，返回后重新检查。若没有弹窗，记录原权限状态、系统版本和实际观察，不要把 TCP 可访问直接当作已授权。权限检查使用限时 Bonjour 浏览，不依赖发现任何其他房主。详见 [Apple TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)。

### 验证命令

在仓库根目录重新准备后执行。最后一条命令会在指定测试设备上安装集成测试应用，手动体验前需重新安装普通应用。

```sh
(cd poc/web && pnpm test)
cd poc/host
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze --no-pub
flutter test --no-pub
flutter build apk --release
flutter build ios --release --no-codesign
flutter test integration_test/app_test.dart -d <设备ID>
```

发布模式构建时保留 Flutter 默认的依赖处理。若直接复用调试构建的插件注册文件，Android 可能找不到仅用于测试的 integration_test 插件。

## 诊断边界

- 优先监听 `0.0.0.0:8080`。失败后仅再尝试一次系统分配的可用端口。开关会在启动期间临时占用 8080，启动完成后释放。实际访问地址以界面为准。
- 每 3 秒重新枚举候选 IPv4。恢复前台时刷新地址并读取本机 `/api/health`。自检只能判断本机服务，另一台手机才可以验证网络互访。没有地址时不要使用 127.0.0.1 代替。
- 浏览器只向同源 `/ws` 发送编号消息，例如 `{"type":"probe","seq":1}`。房主只向发送方回送。每连接每秒最多 10 条，每条上限 256 个字符，最多 16 条连接。这些是原型限制，正式会话和协议从后续阶段开始。
- 手机热点、访客网络、AP 隔离和锁屏可能改变实际连接表现。若地址变化请重扫，地址未变可点“重新连接”。不能据单次连接失败断定路由器启用了隔离。
