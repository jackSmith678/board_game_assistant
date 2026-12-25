# 多人离线桌游平台文档索引

文档版 1.2.0，通信协议 v1。项目按 00 至 09 含 06.5 共十一个阶段推进。先查 [项目进度](reports/PROGRESS.md)，再阅读当前阶段的任务和验收标准。阶段验收与授权继续分别记录。

## 当前阶段与历史验证

**06.5 进行中**。负责人采用方案 B。0.6.5 先接入签名 ZIP、房主规则引擎和共用 Web 页面。两款正式游戏沿用旧路径，未完成迁移。[ADR 011](adr/011-game-packages.md) · [游戏包开发](GAME_PACKAGE_SPEC.md) · [实施进度](reports/phase-06.5/PHASE_REPORT.md) · [验收](reports/phase-06.5/TEST_REPORT.md)

阶段 06 已接入「五题小赛」、本地资料库和匿名历史，待验收。[游戏规则](GAME_RULES/QUIZ.md) · [导入与备份](DATABASE_SCHEMA.md) · [设计决策](adr/010-local-library.md) · [阶段报告](reports/phase-06/PHASE_REPORT.md) · [真机清单](reports/phase-06/TEST_REPORT.md)

阶段 05 已实现「词间暗号」，等待两种房主模式的真机验收。[玩法](GAME_RULES/UNDERCOVER.md) · [设计与素材](adr/009-undercover.md) · [阶段报告](reports/phase-05/PHASE_REPORT.md) · [测试与真机清单](reports/phase-05/TEST_REPORT.md)

阶段 04 先实现通用引擎。测试插件只用于自动化验证，数字竞猜暂缓。[设计决策](adr/008-game-engine.md) · [阶段报告](reports/phase-04/PHASE_REPORT.md) · [测试和证据](reports/phase-04/TEST_REPORT.md)

阶段 03 支持 6 位手动凭证和原席位自动恢复。[构建与运行](../README.md) · [协议与时序设置](adr/007-realtime.md) · [阶段报告](reports/phase-03/PHASE_REPORT.md) · [真机验收](reports/phase-03/TEST_REPORT.md)

阶段 02 保留历史记录，真机结果待补。[房间设计与依赖](adr/006-lobby.md) · [阶段报告](reports/phase-02/PHASE_REPORT.md) · [测试与验收清单](reports/phase-02/TEST_REPORT.md)

阶段 01 已由负责人确认验证通过。[工程决策与依赖](adr/005-foundation.md) · [阶段报告](reports/phase-01/PHASE_REPORT.md) · [测试证据](reports/phase-01/TEST_REPORT.md)

阶段 00 已由负责人确认双平台连接通过。以下入口用于复测原型。

[运行原型](../poc/README.md) · [原型技术记录](adr/004-poc.md) · [阶段报告](reports/phase-00/PHASE_REPORT.md) · [填写真机测试结果](reports/phase-00/TEST_REPORT.md)

## 阅读路径

| 需要解决的问题 | 阅读材料 |
|---|---|
| 产品范围与优先级 | [项目规范](PROJECT_SPEC.md) · [决策清单](REQUIREMENTS_DECISIONS.md) |
| 系统如何分层 | [架构](ARCHITECTURE.md) · [数据模型](DATA_MODEL.md) · [状态机](STATE_MACHINE.md) |
| 玩家如何加入、操作和恢复 | [协议总则](NETWORK_PROTOCOL.md) · [HTTP 接口](API_SPEC.md) · [WebSocket 消息](WEBSOCKET_SPEC.md) |
| 权限、隐私与存储 | [安全边界](SECURITY.md) · [数据库设计](DATABASE_SCHEMA.md) |
| 开发并导入独立游戏 | [作者指南](GAME_DEVELOPMENT_GUIDE.md) · [Word 版](同桌独立游戏包开发指南.docx) · [日月默契源码](../games/sun_moon/) |
| 游戏包接口与安装 | [SDK 1.0 与签名](GAME_PACKAGE_SPEC.md) · [击掌接力源码](../games/relay/) · [安装与版本](DATABASE_SCHEMA.md) |
| 游戏开发 | [插件契约](GAME_PLUGIN_SPEC.md) · [数字竞猜](GAME_RULES/NUMBER_GUESS.md) · [词间暗号](GAME_RULES/UNDERCOVER.md) · [五题小赛](GAME_RULES/QUIZ.md) |
| 页面与验收 | [交互规范](DESIGN_SYSTEM.md) · [测试策略](TEST_STRATEGY.md) · [真机验证用例](POC_CHECKLIST.md) |
| 开发与交付 | [执行流程](AGENT_START_PROMPT.md) · [阶段报告](reports/PHASE_REPORT_TEMPLATE.md) · [测试报告](reports/TEST_REPORT_TEMPLATE.md) |

## 阶段与交付物

| 阶段 | 本阶段应能独立验证的结果 |
|---|---|
| [00 技术验证](PHASES/PHASE_00_POC.md) | Android 与 iOS 真机提供离线网页和双向消息 |
| [01 工程骨架](PHASES/PHASE_01_FOUNDATION.md) | 端到端构建、静态资源打包与 CI |
| [02 房间系统](PHASES/PHASE_02_ROOM_SYSTEM.md) | 两台玩家手机加入，同步准备状态并收到关房通知 |
| [03 实时通信](PHASES/PHASE_03_REALTIME.md) | 断线恢复、快照同步、去重、限流和协议兼容 |
| [04 游戏引擎](PHASES/PHASE_04_GAME_ENGINE.md) | 通用引擎与测试插件，数字竞猜暂缓 |
| [05 首款正式游戏](PHASES/PHASE_05_FIRST_GAME.md) | 3 至 10 人原创卧底游戏与两种房主模式 |
| [06 游戏平台](PHASES/PHASE_06_GAME_PLATFORM.md) | 内容管理、数据库迁移与第二款正式游戏 |
| [06.5 运行时游戏包](PHASES/PHASE_06_5_GAME_RUNTIME.md) | 签名安装、独立规则与双端页面、两款内置游戏迁移 |
| [07 交互体验](PHASES/PHASE_07_UI_UX.md) | 双端主要流程与聚会场景走查 |
| [08 质量验收](PHASES/PHASE_08_QUALITY.md) | 设备矩阵、隐私、压力与稳定性证据 |
| [09 发布交付](PHASES/PHASE_09_RELEASE.md) | 可安装构建、授权清单、用户指南和回滚方案 |

## 维护约定

Markdown 是执行依据。[完整开发文档](多人离线桌游平台_完整开发文档.docx)供产品与技术评审，[AI Agent 执行规范](多人离线桌游平台_AI_Agent分阶段开发执行规范.docx)是同版 Markdown 的离线汇编。修订时先更新对应专题和阶段，再同步两份 Word。进度、报告和 ADR 状态以仓库中的最新记录为准。

文档版号与通信协议版本分别维护。1.2.0 增加 06.5、ADR 011、SDK 1.0 和 AC-11。待确认方案集中列在决策清单中，出现冲突按项目规范处理。
