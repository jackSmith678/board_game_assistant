# HTTP 接口 v1

与网页同源，尽量与 WebSocket 共用端口。凭证规则见 [安全边界](SECURITY.md)，错误和上限见 [协议总则](NETWORK_PROTOCOL.md)。路由和字段属于 [ADR 002](adr/002-protocol.md) 批准的契约。

## 请求与响应

POST 要求 `Content-Type: application/json`，请求体均含字符串 requestId 和整数 protocolVersion。下表省略这两个公共字段。受保护接口使用 `Authorization: Bearer <凭证>`。不将凭证放入查询参数。GET 无请求体，API 的成功响应使用 200，加入成功返回 201。

| 方法与路径 | 所需凭证及输入 | 成功时返回的 data 字段 |
|---|---|---|
| GET / | 无 | 本地 HTML，页面资源均由应用提供 |
| GET /game/index.html | 无，限当前已选独立游戏 | 仅返回公开的单文件 HTML，禁缓存，沙箱仅允许脚本 |
| GET /api/health | 无 | status、protocolVersion |
| GET /api/room | 加入凭证或有效会话 | roomId、roomCode、status、gameId、playerCount、maxPlayers、isLocked |
| POST /api/join | 加入凭证，roomId、nickname、avatarId | roomId、playerId、sessionToken、stateVersion |
| POST /api/reconnect | 玩家会话，roomId、lastStateVersion | roomId、playerId、stateVersion，复用当前凭证 |
| POST /api/leave | 玩家会话，roomId | left 为 true，立即撤销会话 |
| GET /api/config | 玩家会话 | protocolVersion、assetVersion、会话时序参数 |
| GET /ws | 来源和容量检查 | 101 升级后须先完成 session.hello |

成功 JSON 包含 requestId 和 data。失败包含 requestId、errorCode、message，不附堆栈。GET 无关联 ID 时返回 null。HTML、静态资源和升级响应不使用 JSON 包装。

加入凭证可以是扫码链接中的随机令牌或 6 位数字字符串。保留前导零，校验失败计入 [数字凭证限制](adr/007-realtime.md)。两者都不能用于恢复席位。房间号仅作展示。

加入、恢复、配置的成功响应均返回会话时序参数 `handshakeMs`、`heartbeatMs`、`timeoutMs`、`reconnectWindowMs`、`retryBaseMs` 和 `retryMaxMs`。下方示例省略时序参数。恢复请求中的 lastStateVersion 必须为非负安全整数。

## 两种加入路径

1. 房主显示 `http://<局域网地址>:<端口>/#join=<加入令牌>`。扫码页读取令牌并立即清理地址栏片段。仅输入 IP 和端口时，引导玩家粘贴本站链接或输入房主展示的 6 位数字凭证。不得凭房间号、昵称或地址直接取得席位。此交互见 [ADR 001](adr/001-room-entry.md)。
2. 用加入凭证读取房间摘要，核对房间号。请求加入时再次原子校验凭证、roomId、waiting、未锁定、容量和昵称。去除首尾空白并按 NFC 规范化，拒绝空名、控制字符、重复名和不存在的头像。
3. 服务端创建席位和独立会话。客户端保存会话、清除加入凭证，建立 WS。首次握手前席位为 disconnected，默认 120 秒未握手则释放。
4. 同一房间内重复的加入 requestId 不再分配席位，也不重发会话秘密。已持有凭证时走恢复，首次响应丢失时提示等待占位过期或由房主移除。加入记录不保存明文会话令牌。

## 加入示例

以下值仅供契约测试。请求头携带加入凭证。

```json
{
  "protocolVersion": 1, "requestId": "j-01",
  "roomId": "r1", "nickname": "小林", "avatarId": "leaf"
}
```

```json
{
  "requestId": "j-01",
  "data": {
    "roomId": "r1", "playerId": "p3",
    "sessionToken": "<仅此响应返回>", "stateVersion": 8
  }
}
```

同一时刻仅余一个空位时，另一位玩家收到 HTTP 409。

```json
{
  "requestId": "j-02", "errorCode": "ROOM_FULL",
  "message": "房间已满，请联系房主。"
}
```

## 刷新与离开

刷新或网络中断时先以原凭证调用恢复接口，再完成 WS 握手并等待快照。lastStateVersion 仅供诊断。恢复不得新建席位，过期或撤销返回 SESSION_EXPIRED。恢复接口只核验原会话，不延长断线期限，成功握手才恢复在线状态。主动离开后清除本地数据，重复使用已撤销凭证仍须拒绝。游戏中主动离开的裁决由插件定义。

## 独立游戏页面

仅对选用了独立包的房间开放固定路径。拒绝查询参数、其他文件名与非 GET 方法，game 路径不回退到 SPA。页面不得含完整题库、秘密、会话或服务脚本。浏览器不从 HTTP 查询私密状态。详见[页面桥接](GAME_PACKAGE_SPEC.md)。
