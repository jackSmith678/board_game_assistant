# 阶段 04 通用游戏引擎

2026-12-24 负责人确认先实现通用引擎，暂缓数字竞猜。当前用纯 Dart 测试插件验证开局、私密视图、轮次、超时与结算。正式应用继续提供大厅。详见 [ADR 003](../adr/003-games.md) 和 [引擎设计](../adr/008-game-engine.md)。

## 开始前

按 [执行流程](../AGENT_START_PROMPT.md) 检查仓库、前置结论和待决事项，列出计划、风险及测试。专题参见 [插件契约](../GAME_PLUGIN_SPEC.md) · [数字竞猜](../GAME_RULES/NUMBER_GUESS.md)。

## 实施任务

1. 定义 GamePlugin 契约：metadata、validateOptions、validatePlayers、createInitialState、handleAction、buildPublicState、buildPrivateState、buildHostViewState、isFinished、buildResult。
2. 实现 GameRegistry、GameCoordinator、游戏生命周期和状态版本管理。
3. 实现公开状态、玩家私密状态、主持视图三类独立投影。
4. 实现动作上下文：服务端 player identity、当前阶段、时间、随机源等。客户端不得提供可信身份。
5. 实现暂停/恢复/结束、阶段转换、超时处理和结果生成的通用机制。
6. 暂缓数字竞猜。规则另行确认后再验证。
7. 建立规则引擎纯单元测试和属性/边界测试。

## 验收标准

- [ ] 同一插件可由测试工具和 WebSocket 入口调用，且不依赖 shelf 或 UI。
- [ ] 合法动作可改变权威状态。非法动作不改变状态。
- [ ] 用含私密字段的测试插件证明玩家 B 和主持端收不到玩家 A 的秘密。
- [ ] 状态版本单调递增。重连快照与实时推送一致。
- [ ] 再次开局时更换 matchId，拒绝旧局动作。
- [ ] 数字竞猜从开局到结算可完整运行。本项暂缓，测试插件不替代该项验收。

## 阶段限制与注意事项

先做最小可验证引擎，再做抽象。避免为未来假设过度设计。

## 报告与交付

关联 AC-04、AC-06、AC-07、AC-10。交付本阶段代码、配置、测试和文档，按 [阶段报告模板](../reports/PHASE_REPORT_TEMPLATE.md) 和 [测试报告模板](../reports/TEST_REPORT_TEMPLATE.md) 保存证据。

- `docs/reports/phase-04/PHASE_REPORT.md`
- `docs/reports/phase-04/TEST_REPORT.md`

同步 [项目进度](../reports/PROGRESS.md)，列出遗留问题与后续依赖，等待负责人确认。
