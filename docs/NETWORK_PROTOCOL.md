# NETWORK_PROTOCOL.md
# HTTP 与 WebSocket 协议基线

协议版本：`v1`。字段命名建议统一 camelCase；所有时间使用 UTC epoch milliseconds 或 ISO-8601，项目内必须统一一种格式并写入测试。

## 1. HTTP 路由

| Method | Path | 用途 |
|---|---|---|
| GET | `/` | 玩家 SPA |
| GET | `/api/health` | 服务健康状态 |
| GET | `/api/room` | 可公开展示的房间摘要 |
| POST | `/api/join` | 使用 join token 和昵称加入 |
| POST | `/api/reconnect` | 使用玩家恢复凭证恢复会话 |
| POST | `/api/leave` | 主动离开 |
| GET | `/api/config` | 客户端所需公开配置 |
| GET | `/ws` | WebSocket 升级 |

所有请求校验 Content-Type、长度、字段类型和状态；错误响应包含稳定 errorCode、message 和 requestId（若可用）。

## 2. WebSocket 信封

```json
{
  "protocolVersion": 1,
  "type": "game.action",
  "requestId": "random-unique-id",
  "timestamp": 1800000000000,
  "payload": {}
}
```

身份由已鉴权连接上下文确定，不信任客户端传入的 playerId/role/seatIndex。

## 3. 客户端消息

- `session.hello`：建立连接后的协议协商/凭证验证。
- `player.ready`：准备状态变更。
- `game.action`：提交游戏动作。
- `host.command`：房主管理命令，必须管理权限。
- `session.ping`：心跳。

## 4. 服务端消息

- `session.accepted`
- `room.snapshot`
- `game.public_state`
- `game.private_state`
- `game.host_view_state`
- `game.action_result`
- `session.error`
- `session.reconnect_required`
- `session.pong`

## 5. 必须实现的语义

- 每条操作消息都有 requestId；同一会话内重复 requestId 返回首次处理结果，不重复执行。
- 每个状态更新带 stateVersion。
- 客户端不得直接写入权威状态。
- 公开状态、玩家私密状态、主持状态分别构造和发送。
- 消息最大体积、频率、昵称长度、文本长度均有上限并配置化。
- 未知消息类型返回协议错误，不导致服务崩溃。
- 连接身份与权限在服务端上下文绑定。
- 重连成功后发送接收者可见的完整快照。
- 协议破坏性变更必须升级协议版本并提供兼容策略。

## 6. 错误码建议

`INVALID_REQUEST`、`UNSUPPORTED_PROTOCOL`、`ROOM_NOT_FOUND`、`ROOM_CLOSED`、`ROOM_FULL`、`INVALID_JOIN_TOKEN`、`SESSION_EXPIRED`、`NOT_AUTHORIZED`、`INVALID_STATE`、`INVALID_ACTION`、`RATE_LIMITED`、`DUPLICATE_REQUEST`、`SERVER_BUSY`、`INTERNAL_ERROR`。
