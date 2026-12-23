# AI Agent 开发规范包

本包以《多人离线桌游平台_完整开发文档.docx》为产品与技术基线，进一步拆分为 Agent 可执行的阶段任务。

## 使用方法
1. 将本目录复制到项目仓库的 `docs/`。
2. 保留 `PROJECT_SPEC.md` 为最高级约束。
3. 首次让 Agent 阅读 `AGENT_START_PROMPT.md` 和所有基础规范。
4. 从 `PHASES/PHASE_00_POC.md` 开始，一次只执行一个阶段。
5. 每个阶段必须完成验收并输出报告，人工确认后再进入下一阶段。

## 文件说明
- `PROJECT_SPEC.md`：产品不可变约束、技术基线、全局 DoD。
- `ARCHITECTURE.md`：系统拓扑、模块职责、依赖边界。
- `DATA_MODEL.md`：核心领域数据模型。
- `NETWORK_PROTOCOL.md`：HTTP/WS 消息协议基线。
- `SECURITY.md`：安全、权限、隐私与离线约束。
- `TEST_STRATEGY.md`：测试层级、设备矩阵和全局验收。
- `PHASES/`：10 个阶段的独立执行说明。
- `AGENT_START_PROMPT.md`：可直接交给 Agent 的启动提示词。
- `reports/`：进度和测试/阶段报告模板。

## 重要说明
本规范是执行基线，不代替真机验证。iOS 后台运行、热点行为、路由器客户端隔离等平台/网络行为必须记录真实测试结果。任何规范变更均需 ADR。
