# 同桌房主端

在此目录执行 `flutter run`。Android 与 iOS 构建在缺少网页入口时会调用 pnpm 自动准备资源。若 IDE 无法找到 pnpm、更新过网页源码，或旧安装包出现 `AppFailure(invalidBundle)`，请停止应用，在仓库根目录运行 `./tool/build.sh prepare`，再到此目录执行 `flutter run` 完整重装。依赖在仓库根目录的 Dart 工作区中锁定。

[首页](lib/presentation/home.dart) 会先检查 [内置玩家页面](lib/infrastructure/asset_web_host.dart)。连接可信 Wi-Fi 或热点后点击“创建房间”，[房主控制器](lib/application/host_controller.dart) 启动 [局域网服务](lib/infrastructure/lobby_server.dart)。房主保持在前台，玩家用浏览器扫码或输入地址和 6 位数字凭证即可加入。关房后服务停止，旧凭证失效。

[安装与构建](../../README.md) · [房间设计](../../docs/adr/006-lobby.md) · [真机验收](../../docs/reports/phase-03/TEST_REPORT.md)
