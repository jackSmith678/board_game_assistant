# 多人离线桌游平台

房主在 Android 或 iPhone 上打开 Flutter 应用，在局域网内创建房间。其他人用手机浏览器扫码或输入地址加入，无需安装应用、登录账号或连接互联网。房主可以参与游戏，也可以只主持。

当前可运行 [阶段 00 局域网原型](poc/README.md)。它提供离线测试页面、二维码和 WebSocket 编号回送。正式房间和游戏尚未开发。真机验证待完成，见 [测试报告与填写表](docs/reports/phase-00/TEST_REPORT.md)。

## 从哪里开始

- 了解产品范围、技术栈和交付标准，请读 [项目规范](docs/PROJECT_SPEC.md)。
- 查找协议、状态机、游戏规则和全部阶段，请读 [文档索引](docs/README.md)。
- 开始开发前，先核对 [项目进度](docs/reports/PROGRESS.md) 和 [待确认决策](docs/REQUIREMENTS_DECISIONS.md)。
- 第一项任务是 [阶段 00 真机可行性验证](docs/PHASES/PHASE_00_POC.md)。先验证两类手机在无公网的局域网内提供页面和双向消息的能力。

从仓库根目录执行 `./poc/prepare.sh` 准备网页和依赖，然后在 `poc/host/` 执行 `flutter run`。正式工程初始化安排在阶段 01。
