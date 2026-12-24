# 同桌房主端

在此目录执行 `flutter run`。Android 与 iOS 构建在缺少网页入口时会调用 pnpm 自动准备资源。若 IDE 无法找到 pnpm、更新过网页源码，或旧安装包出现 `AppFailure(invalidBundle)`，请停止应用，在仓库根目录运行 `./tool/build.sh prepare`，再到此目录执行 `flutter run` 完整重装。依赖在仓库根目录的 Dart 工作区中锁定。

[首页](lib/presentation/home.dart) 通过注入的自检方法读取 [内置资源](lib/infrastructure/asset_web_host.dart)。本阶段仅在应用进程内执行请求，不开放网络端口。安装、测试、版本和环境配置见 [仓库说明](../../README.md)。
