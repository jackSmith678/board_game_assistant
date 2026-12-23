# 技术架构与模块边界

## 1. 总体拓扑

```text
玩家手机浏览器
  ├─ Vue SPA（由房主 App 本地 HTTP 提供）
  ├─ HTTP：房间信息、加入、恢复、离开、健康检查
  └─ WebSocket：实时状态与玩家动作
             │ 同一局域网
             ▼
房主手机 Flutter App
  ├─ Presentation：页面、二维码、房间控制台
  ├─ Application：RoomCoordinator、GameCoordinator
  ├─ Domain：Room、Player、Session、GamePlugin
  ├─ Infrastructure
  │   ├─ LocalHttpServer（shelf）
  │   ├─ WebSocketGateway
  │   ├─ NetworkAddressProvider
  │   ├─ AssetWebHost
  │   └─ SQLite repositories
  └─ Authoritative Game Runtime
```

## 2. 依赖方向

- Presentation -> Application -> Domain
- Infrastructure 实现 Domain/Application 定义的接口。
- `game_core` 不依赖 Flutter、shelf、WebSocket、Vue。
- `games/<game>` 依赖 `game_core` 和 `game_models`，不得依赖网络层。
- `player_web` 只依赖协议定义和 UI 状态，不承担规则裁决。

## 3. 关键组件职责

### RoomCoordinator

串行处理建房、锁房、加入、退出、准备、开局与关闭，控制人数和房主模式。按 [状态机](STATE_MACHINE.md) 提交变更，负责分配房间版本。

### LocalHttpServer

绑定局域网接口、端口分配、HTTP 路由、静态资源、SPA fallback、健康检查、优雅关闭。

### WebSocketGateway

连接鉴权、消息解码、限流、路由、错误封装、断开通知。不得包含游戏规则。

### GameCoordinator

冻结开局玩家列表、加载插件、校验游戏配置、调用引擎、生成 matchId、构造按权限裁剪的游戏视图。房间与游戏变化在同一次提交中生效。

### SessionManager

验证凭证摘要、关联玩家与连接、维护恢复窗口和请求去重记录。踢出、离开和关房优先撤销权限。主持命令只从房主 App 的管理上下文进入。

### GamePlugin

元数据、配置校验、人数校验、初始状态、动作处理、公开状态、玩家私密状态、主持视图、结束判定、结果生成。

### NetworkAddressProvider

枚举接口、筛选 IPv4、排除 loopback/虚拟地址、监听网络变化、报告候选地址和诊断结果。

## 4. 服务生命周期

`stopped -> starting -> running -> stopping -> stopped`，失败进入 `error` 并提供可诊断错误码。
- 启动时先验证端口，再绑定服务，成功后公布 URL。
- 端口冲突可有限次数尝试备用端口。
- 服务地址变化时刷新二维码和 URL，提示重新扫码。仅在同一浏览器可取得原会话凭证时尝试恢复，不根据昵称或 IP 认领原身份。
- 主动关房时先禁止加入和写入，撤销会话，向已有连接尽力发送终止通知，再关闭连接、HTTP、定时器和房间资源。释放流程可重复调用。
- Flutter 页面销毁不得意外留下孤儿服务。

## 5. 平台约束

Android：前台服务只在明确需要且符合目标 SDK 类型/权限时实现。通知说明房间运行中。

iOS：配置本地网络使用说明。MVP 前台运行、屏幕常亮。后台恢复时重新检查服务和连接。

热点：MVP 由用户手动开启。自动创建热点不是基础验收项。

网络：同一 Wi-Fi 不代表可互访，必须提供连接诊断和 AP 隔离提示。

## 6. 持久化边界

- 活跃房间和实时游戏状态以内存为权威。
- SQLite 保存游戏目录、原创内容、设置、历史记录、必要快照。
- 不承诺房主进程被系统强杀后无损恢复。必须向用户明确说明。
- 写入快照时记录 schemaVersion、roomId、matchId、gameId、gameVersion、stateVersion 和时间戳。保存边界见 [数据库设计](DATABASE_SCHEMA.md)。

## 7. 静态 Web 资源

- Vite `dist` 在构建流程中复制/打包到 Flutter assets。
- 服务端提供 MIME 类型、缓存策略、路径安全和 SPA fallback。仅页面导航可回退，缺失静态文件、未知 API 和 WS 路由不能返回首页。
- 不允许路径穿越。只允许读取打包资源白名单路径。
- CI 扫描产物中的公网 URL、远程字体、远程图片和外部脚本引用。
