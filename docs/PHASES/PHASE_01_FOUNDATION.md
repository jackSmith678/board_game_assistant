# 阶段 01 工程骨架与构建流水线

从干净环境构建双端工程，确保网页产物可重复打入应用，并由 CI 检查依赖和离线资源。

## 开始前

按 [执行流程](../AGENT_START_PROMPT.md) 检查仓库、前置结论和待决事项，列出计划、风险及测试。专题参见 [架构](../ARCHITECTURE.md) · [安全边界](../SECURITY.md)。

## 实施任务

1. 创建 monorepo/多 package 结构，初始化 Flutter host_app、Vue player_web 和 Dart packages。
2. 建立 lint、format、静态分析、单元测试、构建脚本和 CI。
3. 定义环境配置、版本号、日志接口、错误类型和统一命名约定。
4. 建立 Flutter assets 引入 player_web/dist 的可重复构建流程。
5. 实现最小 Host App 首页和 Web 静态页。不实现正式房间业务。
6. 为依赖选择兼容版本并锁定。记录关键依赖及许可证。

## 验收标准

- [ ] Android/iOS Flutter 工程可构建运行。Vue 可构建。
- [ ] Flutter App 内置并通过本地服务/测试 handler 读取 Web 构建产物。
- [ ] CI 可执行 format、analyze、unit tests 和 build。
- [ ] 目录边界清晰，game_core 不依赖 Flutter/shelf。Web 不依赖服务端实现。
- [ ] 更新仓库首页，列明已验证的环境、命令、构建、测试和常见故障。
- [ ] 资源检查能识别必需公网依赖，CI 阻止此类产物流入应用。

## 阶段限制与注意事项

不得在尚未验证兼容性的情况下引入复杂框架或不必要依赖。

## 报告与交付

关联 AC-08。交付本阶段代码、配置、测试和文档，按 [阶段报告模板](../reports/PHASE_REPORT_TEMPLATE.md) 和 [测试报告模板](../reports/TEST_REPORT_TEMPLATE.md) 保存证据。

- `docs/reports/phase-01/PHASE_REPORT.md`
- `docs/reports/phase-01/TEST_REPORT.md`

同步 [项目进度](../reports/PROGRESS.md)，列出遗留问题与后续依赖，等待负责人确认。
