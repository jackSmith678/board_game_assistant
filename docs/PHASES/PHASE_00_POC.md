# 阶段 00 技术可行性验证

在无公网环境下让独立玩家手机访问两类真机房主提供的网页并收发消息。只验证基础技术，不依赖正式房间或游戏。

## 开始前

按 [执行流程](../AGENT_START_PROMPT.md) 检查仓库、前置结论和待决事项，列出计划、风险及测试。专题参见 [真机清单](../POC_CHECKLIST.md) · [架构](../ARCHITECTURE.md)。

## 实施任务

1. 建立独立 Flutter PoC 工程或隔离分支，不提前搭建完整业务。
2. 在 Android 真机启动 shelf HTTP 服务，监听可被局域网访问的地址。从另一台手机浏览器访问。
3. 在 iPhone 真机完成相同测试，配置并验证 iOS 本地网络权限弹窗和说明文案。
4. 建立 WebSocket echo/消息往返测试，验证浏览器与房主端双向通信。
5. 枚举局域网 IPv4，排除 loopback、虚拟接口和无效地址。显示候选地址。
6. 测试固定端口占用、备用端口、网络切换、服务停止与重启。
7. 验证 Vue/Vite 最小页面打包到 Flutter assets，并由 shelf 提供。验证 SPA fallback。
8. 测试普通 Wi-Fi 无 WAN、Android 热点、iPhone 个人热点。记录 AP 隔离行为。
9. 记录 iPhone 锁屏、切后台、恢复前台后服务和连接实际行为。不要求后台持续通过。

## 验收标准

- [ ] Android 和 iOS 真机分别可作为房主，在前台运行 HTTP 服务。
- [ ] 四种房主与玩家浏览器组合分别可访问测试页。WebSocket 双向消息往返成功。
- [ ] 关闭 WAN 后仍可访问。测试页无公网资源依赖。
- [ ] 实际端口/IP 可正确展示。端口占用有明确错误或备用端口结果。
- [ ] iOS 本地网络权限拒绝/允许均有可理解的状态提示。
- [ ] 提交 P00-01 至 P00-09 的设备、版本、拓扑、日志、截图或视频和结论。

## 阶段限制与注意事项

不得因模拟器成功而跳过真机。若 iOS 主机模式无法成立，暂停后续架构开发并提交替代方案。

## 报告与交付

关联 AC-01、AC-02、AC-08、AC-09。交付本阶段代码、配置、测试和文档，按 [阶段报告模板](../reports/PHASE_REPORT_TEMPLATE.md) 和 [测试报告模板](../reports/TEST_REPORT_TEMPLATE.md) 保存证据。

- `docs/reports/phase-00/PHASE_REPORT.md`
- `docs/reports/phase-00/TEST_REPORT.md`

同步 [项目进度](../reports/PROGRESS.md)，列出遗留问题与后续依赖，等待负责人确认。
