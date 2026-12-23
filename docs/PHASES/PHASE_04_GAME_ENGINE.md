# PHASE_04_GAME_ENGINE.md
# 阶段 4：通用游戏引擎

## 目标
本阶段完成后，交付可独立验证的功能增量；不得以未完成的后续阶段功能作为本阶段通过条件。

## 开始前检查
- 阅读 `PROJECT_SPEC.md`、`ARCHITECTURE.md` 及相关数据/协议/安全文档。
- 检查 git status、当前分支、现有目录和测试；不得覆盖未提交用户改动。
- 列出实施计划、拟修改文件、依赖变化、风险和验收测试。
- 若发现规范冲突，先提交 ADR 草案并暂停受影响工作。

## 实施任务
1. 定义 GamePlugin 契约：metadata、validateOptions、validatePlayers、createInitialState、handleAction、buildPublicState、buildPrivateState、buildHostViewState、isFinished、buildResult。
2. 实现 GameRegistry、GameCoordinator、游戏生命周期和状态版本管理。
3. 实现公开状态、玩家私密状态、主持视图三类独立投影。
4. 实现动作上下文：服务端 player identity、当前阶段、时间、随机源等；客户端不得提供可信身份。
5. 实现暂停/恢复/结束、阶段转换、超时处理和结果生成的通用机制。
6. 建立数字竞猜/数字炸弹简化版作为引擎验证插件。
7. 建立规则引擎纯单元测试和属性/边界测试。

## 验收标准
- [ ] 同一插件可由测试 harness 和 WebSocket 入口调用，且不依赖 shelf/UI。
- [ ] 合法动作可改变权威状态；非法动作不改变状态。
- [ ] 玩家 A 的私密状态不出现在玩家 B 和主持端 payload 中。
- [ ] 状态版本单调递增；重连快照与实时推送一致。
- [ ] 数字竞猜完成从开局到结算的端到端闭环。

## 阶段限制与注意事项
先做最小可验证引擎，再做抽象；避免为未来假设过度设计。

## 必须提交的阶段产物
- 可运行代码及必要配置。
- 新增/更新的单元测试、集成测试或端到端测试。
- 更新后的相关架构/协议/数据文档。
- `reports/PHASE_REPORT.md` 阶段报告。
- `reports/TEST_REPORT.md` 测试报告。
- 遗留问题与下一阶段依赖清单。

## 完成报告格式
1. 阶段目标与结论（通过/未通过/部分通过）。
2. 实际完成任务及对应代码路径。
3. 关键设计决策和 ADR。
4. 执行的命令及结果（format、analyze、test、build）。
5. 真机测试设备、系统版本、浏览器、网络条件和结果。
6. 未通过项、缺陷编号、影响和规避方式。
7. 是否满足所有验收标准。
8. 下一阶段建议；不得自行开始下一阶段。
