# PHASE_01_FOUNDATION.md
# 阶段 1：工程骨架与构建流水线

## 目标
本阶段完成后，交付可独立验证的功能增量；不得以未完成的后续阶段功能作为本阶段通过条件。

## 开始前检查
- 阅读 `PROJECT_SPEC.md`、`ARCHITECTURE.md` 及相关数据/协议/安全文档。
- 检查 git status、当前分支、现有目录和测试；不得覆盖未提交用户改动。
- 列出实施计划、拟修改文件、依赖变化、风险和验收测试。
- 若发现规范冲突，先提交 ADR 草案并暂停受影响工作。

## 实施任务
1. 创建 monorepo/多 package 结构，初始化 Flutter host_app、Vue player_web 和 Dart packages。
2. 建立 lint、format、静态分析、单元测试、构建脚本和 CI。
3. 定义环境配置、版本号、日志接口、错误类型和统一命名约定。
4. 建立 Flutter assets 引入 player_web/dist 的可重复构建流程。
5. 实现最小 Host App 首页和 Web 静态页；不实现正式房间业务。
6. 为依赖选择兼容版本并锁定；记录关键依赖及许可证。

## 验收标准
- [ ] Android/iOS Flutter 工程可构建运行；Vue 可构建。
- [ ] Flutter App 内置并通过本地服务/测试 handler 读取 Web 构建产物。
- [ ] CI 可执行 format、analyze、unit tests 和 build。
- [ ] 目录边界清晰，game_core 不依赖 Flutter/shelf；Web 不依赖服务端实现。
- [ ] 提供 README：环境、命令、构建、测试、常见故障。

## 阶段限制与注意事项
不得在尚未验证兼容性的情况下引入复杂框架或不必要依赖。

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
