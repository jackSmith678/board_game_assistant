# 阶段 06 游戏平台与内容管理

| 项目 | 内容 |
|---|---|
| 目标 | 在共用房间和会话上交付第二款正式游戏、游戏目录及可迁移的 SQLite 资料库 |
| 构建依据 | 2026-12-24，`main` 基线 `921c568` 加工作区变更，房主应用 0.6.0+7，内置网页 0.6.0，协议 v1 |
| 负责人决定 | 负责人明确采用[五题小赛规则](../../GAME_RULES/QUIZ.md)和 SQLite 匿名摘要方案，见 [ADR 003](../../adr/003-games.md) |
| 验收结论 | 本阶段自动化和模拟器验证通过，等待负责人验收。两平台实体手机、系统文件选择器及完全断网实测尚未执行 |

## 交付与证据

| 阶段验收项 | 交付 | AC-10 证据 |
|---|---|---|
| 清单驱动的目录 | [清单和选项](../../../packages/game_core/lib/src/contracts.dart)、[注册表](../../../packages/game_plugins/lib/game_plugins.dart) 及[目录界面](../../../apps/host_app/lib/presentation/library_page.dart) 提供规则、人数、时长、启停和兼容校验 | A1、A2、A4 |
| 两款游戏共用核心 | [五题小赛](../../../packages/game_plugins/lib/src/quiz.dart) 与「词间暗号」共用房间、网关、会话与对局协调器。游戏选择发生在建房前 | A1、A4、A5、A6 |
| 内容管理 | [导入校验](../../../packages/game_plugins/lib/src/content.dart)、[逐条编辑](../../../apps/host_app/lib/presentation/pack_editor.dart)、模板文件、备份、恢复上一版及恢复内置 | A2、A3 |
| 数据库迁移与兼容 | [本地资料库](../../../apps/host_app/lib/infrastructure/local_library.dart) 负责目录、内容、设置、历史与版本迁移，写入失败不改变联机结算 | A3、A4 |

[详细测试报告](TEST_REPORT.md) · [脱敏执行日志](evidence/automation.txt) · [窄屏玩家页](evidence/quiz-320.png)

## 变更与边界

新增 `sqflite` 和 `file_picker`，随根锁文件分发。房间协调器、WebSocket 网关、玩家实时会话及游戏协调器与 `921c568` 无差异。`lobby_server.dart` 唯一变更是 `assetVersion`。两款游戏各自渲染，所有计分和胜负均由房主设备裁决。正式游戏共两款，仍暂缓数字竞猜。

本次选用「五题小赛」作为名称，内置 20 题，选项乱序，每题间揭晓 4 秒。备份只含设置和当前内容。历史列表展示最近 100 局，支持全部清除。应用不保存运行时快照。升级和回退见 [ADR 010](../../adr/010-local-library.md)。

## 遗留与下一阶段

阶段 05 仍待真机验收，本次未推定已通过。请按 M1 至 M3 验证真实网络、导入导出与重启。系统文件选择、系统回收和不同浏览器行为仍可能有平台差异。阶段 07 未启动。
