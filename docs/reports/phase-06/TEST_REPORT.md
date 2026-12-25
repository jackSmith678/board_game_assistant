# 阶段 06 测试与验收清单

2026-12-24，`main` 基线 `921c568` 加工作区变更。房主应用 0.6.0+7，网页 0.6.0，规则 1.0.0。以下验证均对应 AC-10。

## 环境与复测

本地 macOS arm64，Flutter 3.47.7、Dart 3.13.5、Node.js 24.22.3、pnpm 11.25.0、Chrome 158.0.8127.108。浏览器和模拟器使用回环网络。两种模拟器均从独立源码副本运行内置网页，PATH 未提供 Node.js 和 pnpm，无网页 node_modules 或 dist，依赖已缓存。

从仓库根目录执行，`DEVICE_ID` 以 `flutter devices` 列出的测试设备替换。游戏集成测试在内置两款游戏均启用时运行，会在测试设备生成匿名历史。

```sh
./tool/build.sh all
dart test -r expanded -j 1 test/quiz_test.dart test/content_test.dart
cd apps/host_app
flutter test --no-pub -r expanded test/pack_editor_test.dart
flutter test --no-pub integration_test/library_test.dart -d DEVICE_ID -r expanded
flutter test --no-pub integration_test/undercover_test.dart -d DEVICE_ID -r expanded
```

## 结果

[脱敏输出和命令](evidence/automation.txt)。下列 6 组通过。主构建的 117 项包括 38 项 Web、27 项 Dart、50 项 Flutter、2 项 Python。单独复测、模拟器和 Chrome 联机验证未重复计入。

| 用例 | 操作与期望 | 实际结果 |
|---|---|---|
| A1 规则和清单 | 双模式 2 人与 10 人，非法参数、重复操作、迟到消息、停用和退出 | [规则测试](../../../test/quiz_test.dart)通过。五题不重复，提前答题者不能改答，未提前发送答案，超时、并列、暂停和无人中止符合预期 |
| A2 内容与界面 | 解析两份文档和文件示例，拒绝错版、重复、超限和无效答案。修改题目与词对 | [导入](../../../test/content_test.dart)、[编辑](../../../apps/host_app/test/pack_editor_test.dart)、[控件](../../../apps/host_app/test/quiz_view_test.dart)通过。要求填写来源，修改不影响旧版 |
| A3 SQLite | 对两个平台分别运行[三组数据库集成测试](../../../apps/host_app/integration_test/library_test.dart) | 空库、关闭重开、v1 升级备份及回滚、拒写高版、损坏导入、还原、历史去重与隐私、清除、触发器模拟写失败均通过 |
| A4 应用联机 | iOS 27.0 iPhone 18 Pro 模拟器及 Android API 37.0 Medium Phone 模拟器，各跑两款游戏的两种模式 | [测试](../../../apps/host_app/integration_test/undercover_test.dart)使用房主界面与本机 HTTP、WebSocket 玩家。每局三席，共八局，均完成准备、开始、结算、返回、关房，核对两款游戏的历史 |
| A5 Chrome | 临时 Playwright 脚本驱动三个独立会话，实际加载随包网页 | 三端完成五题，核对正确选项及每题分数。暂停时无作答入口，刷新后保留本人提交状态，其他页面不可见本人选择。无站外请求和页面错误。[320 像素宽截图](evidence/quiz-320.png) |
| A6 构建及核心复用 | 格式、类型、静态分析、离线资源、双端构建和核心差异检查 | 通过。APK 调试签名，iOS Runner.app 未签名。每包五个网页资源与 dist 逐字节一致。房间、网关、会话及协调器未改动 |

## 问题与复测

首页新增游戏选择后小屏测试无法点按原控件，已调整顺序，重试入口移至资源提示下方，三项首页测试通过。首次 Android 对局测试因回调内的 Flutter 测试断言与界面刷新相冲突而中断。改为在套接字回调直接校验主持字段和正确选项，两个平台均已通过完整重跑。Android 调试构建中有 SDK XML 版本提示，未影响编译、安装或测试。

## 需要负责人验证

使用已安装的 0.6.0，或在 [apps/host_app](../../../apps/host_app/) 内执行 `flutter pub get` 和 `flutter run`。连接可互访的可信 Wi-Fi 或热点，关闭公网出口及移动数据，房主保持前台。

| 用例 | 步骤及预期 | 状态 |
|---|---|---|
| M1 问答和断线 | 房主选“五题小赛”并参与，再加入至少一位玩家。全员准备，试一次不答、一次提交后刷新。不能重复提交，超时不得分，五题后积分与获胜者一致。换另一平台仅主持，至少两位玩家加入。主持人无法提前看答案 | 未执行 |
| M2 本地文件 | 关房后进入“游戏详情、内容与历史”。先备份，再试[题库](../../GAME_RULES/examples/quiz.json)和[词库](../../GAME_RULES/examples/words.json)。编辑一条、填来源并保存，重启确认生效。错误文件应提示原因并保留原内容。验证恢复上一版及从文件恢复 | 未执行 |
| M3 目录与隐私 | 停用一款游戏，确认建房页不可选。重新启用，回归「词间暗号」。关房核对匿名摘要，确认没有昵称、角色、暗号或个人答案。仅在测试设备验证清除全部历史，确认不影响内容 | 未执行 |

真机待执行 3 组。无未解决的自动化失败。请记录设备、系统、浏览器版本、网络和结果。不要上传含身份、凭证、答案的原始日志。
