# 同桌房主端

在此目录执行 `flutter pub get` 和 `flutter run`。Android 和 iOS 都直接使用仓库中的[玩家页面](assets/player_web/)，无需 Node.js 或 pnpm。依赖在仓库根目录的 Dart 工作区中锁定。

修改 [Web 源码](../player_web/) 后，在仓库根目录执行 `./tool/build.sh prepare` 并一并提交更新的页面文件。若旧安装包出现 `AppFailure(invalidBundle)`，先确认已拉取完整的网页目录，在此目录运行 `flutter test test/asset_web_host_test.dart`，通过后停止应用并用 `flutter run` 完整重装。

[首页](lib/presentation/home.dart) 会先检查 [内置玩家页面](lib/infrastructure/asset_web_host.dart)。连接可信 Wi-Fi 或热点后点击“创建房间”，[房主控制器](lib/application/host_controller.dart) 启动 [局域网服务](lib/infrastructure/lobby_server.dart)。房主保持在前台，玩家用浏览器扫码或输入地址和 6 位数字凭证即可加入。关房后服务停止，旧凭证失效。

「词间暗号」需要 3 至 10 席。房主参与时也要点“准备”，仅主持时不占席。全员在线并准备后，在大厅底部选择词库并点“开始游戏”。[对局界面](lib/presentation/match_board.dart) 支持暂停、继续、中止和结算后返回大厅。

[安装与构建](../../README.md) · [房间设计](../../docs/adr/006-lobby.md) · [真机验收](../../docs/reports/phase-05/TEST_REPORT.md)
