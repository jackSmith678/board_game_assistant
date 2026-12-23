# 同桌房主端

在仓库根目录执行 `./tool/build.sh prepare`，再进入此目录运行 `flutter run`。依赖在仓库根目录的 Dart 工作区中锁定。Web 资源由构建脚本生成。

[首页](lib/presentation/home.dart) 通过注入的自检方法读取 [内置资源](lib/infrastructure/asset_web_host.dart)。本阶段仅在应用进程内执行请求，不开放网络端口。安装、测试、版本和环境配置见 [仓库说明](../../README.md)。
