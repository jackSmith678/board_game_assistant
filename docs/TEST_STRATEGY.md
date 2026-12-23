# TEST_STRATEGY.md
# 测试策略与验收矩阵

## 测试层级
1. Unit：领域对象、状态机、规则、权限裁剪、幂等、地址筛选。
2. Component：RoomCoordinator、GameCoordinator、协议序列化、HTTP handler。
3. Integration：本机 HTTP/WS、静态资源服务、SQLite、重连。
4. E2E：浏览器加入、准备、游戏、结算。
5. Device：Android/iOS 真机房主及 Android Chrome/iOS Safari 玩家。
6. Offline：WAN 断开、移动数据关闭、无公网 DNS/资源。
7. Security：伪造身份、越权、重放、私密信息泄露、消息洪泛。
8. Soak：至少 60 分钟持续开房与多局连续运行。

## 设备矩阵
- Android 房主 -> Android Chrome 玩家
- Android 房主 -> iPhone Safari 玩家
- iPhone 房主 -> Android Chrome 玩家
- iPhone 房主 -> iPhone Safari 玩家

## 网络矩阵
- 普通 Wi-Fi，WAN 正常
- 普通 Wi-Fi，WAN 断开
- Android 热点（用户手动开启）
- iPhone 个人热点（用户手动开启）
- AP 隔离开启（预期诊断失败）
- Wi-Fi/热点切换
- 多网卡/IP 变化
- 端口占用
- iOS 授权拒绝/允许
- 房主切后台、锁屏、恢复前台

## 核心验收
- 无互联网可完成建房、加入、完整游戏、结算。
- Android 与 iOS 均可作为房主完成真机 PoC。
- 至少 5 台玩家设备稳定连接，10 人目标压力测试。
- 两种房主模式完成完整对局。
- 刷新/短暂断网后恢复原玩家身份和最新状态。
- 不发生私密状态泄露。
- 关闭房间后服务、连接、定时器和会话正确释放。
- 无必须公网加载的资源。

## 每个阶段的测试报告必须包含
环境（设备/系统/浏览器/网络）、步骤、预期、实际、日志/截图位置、结果、失败原因、缺陷编号、是否阻塞下一阶段。
