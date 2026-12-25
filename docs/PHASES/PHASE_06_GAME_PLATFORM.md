# 阶段 06 游戏平台与内容管理

在通用房间、通信与会话代码不变的前提下，交付第二款正式游戏和可迁移的本地内容库。

2026-12-24 负责人已确认 [ADR 003](../adr/003-games.md) 的阶段 06 方案，选用[五题小赛](../GAME_RULES/QUIZ.md)。交付见 [ADR 010](../adr/010-local-library.md) 及[实测记录](../reports/phase-06/TEST_REPORT.md)。

## 开始前

按 [执行流程](../AGENT_START_PROMPT.md) 检查仓库、前置结论和待决事项，列出计划、风险及测试。专题参见 [数据库设计](../DATABASE_SCHEMA.md) · [插件契约](../GAME_PLUGIN_SPEC.md) · [规则提案](../adr/003-games.md)。

## 实施任务

1. 完善游戏 manifest、版本、人数、时长、分类、能力声明和选项 schema。
2. 实现游戏目录、详情、规则说明、启用/禁用和兼容性检查。
3. 实现原创题库/词库导入、校验、编辑、备份和恢复（按产品范围）。
4. 实现 SQLite 仓储、迁移、内容版本、设置和最小对局历史，验证写入失败与清除。
5. 实现第二款正式插件「五题小赛」，按独立规则验证。
6. 验证新增游戏不修改通用房间、WebSocket gateway 和核心会话模块。

## 验收标准

- [ ] 游戏目录由注册表/manifest 驱动，不在 UI 中硬编码游戏列表。
- [ ] 至少两款正式游戏共用房间、协议和会话。数字竞猜验证插件不计入正式游戏数量。
- [ ] 内容导入有格式校验、错误反馈和备份策略。
- [ ] 数据库迁移和旧内容兼容有自动化测试。

## 阶段限制与注意事项

阶段 06 仅实现随包游戏与 JSON 内容导入。后续[阶段 06.5](PHASE_06_5_GAME_RUNTIME.md) 按 ADR 011 增加独立签名 ZIP 与主动链接下载，对局保持离线。

## 报告与交付

关联 AC-10。交付本阶段代码、配置、测试和文档，按 [阶段报告模板](../reports/PHASE_REPORT_TEMPLATE.md) 和 [测试报告模板](../reports/TEST_REPORT_TEMPLATE.md) 保存证据。

- `docs/reports/phase-06/PHASE_REPORT.md`
- `docs/reports/phase-06/TEST_REPORT.md`

同步 [项目进度](../reports/PROGRESS.md)，列出遗留问题与后续依赖，等待负责人确认。
