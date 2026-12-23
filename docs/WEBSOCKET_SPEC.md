# WebSocket 消息 v1

本页细化 [ADR 002](adr/002-protocol.md)。每个文本帧是一条 JSON 消息。示例中的 ID 和时间为测试数据。

## 信封与握手

必填 protocolVersion、type、requestId、timestamp、payload。握手及已绑定房间的写操作必须带 roomId。服务端房间状态消息另带 roomId 和 stateVersion。timestamp 是 UTC 毫秒整数，主动推送的 requestId 为 null。

```json
{
  "protocolVersion": 1, "type": "session.hello",
  "requestId": "h-1", "timestamp": 1800000000000,
  "roomId": "r1", "payload": {"sessionToken": "<玩家会话>"}
}
```

升级成功只建立待鉴权连接。首条消息必须是 session.hello。核对协议、房间、令牌和期限后发送 session.accepted，紧接发送 room.snapshot。失败发送 session.error 并关闭。会话身份由服务端绑定，不能由后续载荷改写。

## 客户端消息

| type | payload 必填字段 | 结果 |
|---|---|---|
| session.hello | sessionToken | 绑定会话，仅握手一次 |
| player.ready | isReady 布尔值 | 显式设值，避免重复切换 |
| room.sync | lastStateVersion | 请求当前完整快照 |
| game.action | matchId、phaseId、actionType、params | 由插件验证参数和资格 |
| session.ping | 空对象 | 返回 session.pong |
| host.command | command、params | 仅管理上下文可调用，服务端拒绝浏览器提交 |

房主通过应用内命令执行 lock、unlock、setHostMode、kick、start、pause、resume、finish、returnToLobby、close。参与型房主提交游戏动作使用独立玩家身份。

```json
{
  "protocolVersion": 1, "type": "game.action",
  "requestId": "a-7", "timestamp": 1800000000100,
  "roomId": "r1",
  "payload": {
    "matchId": "m2", "phaseId": "vote-1",
    "actionType": "vote", "params": {"targetPlayerId": "p2"}
  }
}
```

## 服务端消息

| type | payload 字段与行为 |
|---|---|
| session.accepted | playerId、heartbeatMs、timeoutMs、reconnectWindowMs |
| room.snapshot | 当前房间及本人的完整视图，按下例替换缓存 |
| room.action_result | 准备或管理动作成功，返回 applied 和提交后的 stateVersion |
| game.action_result | 游戏动作成功，返回 applied 和提交后的 stateVersion |
| game.public_state | matchId、phaseId、view，仅包含公开数据 |
| game.private_state | matchId、phaseId、view，仅发给所属玩家 |
| game.host_view_state | matchId、phaseId、view，仅发给授权主持上下文 |
| session.pong | serverTime，回传 ping 的 requestId |
| session.error | errorCode、message，关联原请求，见协议总则 |
| session.reconnect_required | reason，暂停操作并恢复原会话 |
| session.ended | reason 为 PLAYER_KICKED、SESSION_REPLACED 或 SESSION_EXPIRED |
| room.closed | reason 为 ROOM_CLOSED，清除本房间数据 |

```json
{
  "protocolVersion": 1, "type": "room.snapshot",
  "requestId": null, "timestamp": 1800000000200,
  "roomId": "r1", "stateVersion": 9,
  "payload": {
    "status": "waiting", "gameId": "number_guess",
    "hostMode": "spectator", "maxPlayers": 6, "isLocked": false,
    "players": [
      {"playerId":"p3","nickname":"小林","avatarId":"leaf",
       "seatIndex":0,"isReady":false,"connectionStatus":"connected"}
    ],
    "matchId": null, "phaseId": null, "publicState": null,
    "privateState": null, "hostViewState": null
  }
}
```

## 消息顺序与恢复

1. 阶段 02 实现 session.hello、session.accepted、player.ready、room.action_result、room.snapshot、session.error、session.ended 和 room.closed。阶段 03 实现其余会话能力及消息解析，阶段 04 接入真实游戏逻辑。
2. 每次变更先提交，再回传结果和按接收者生成的完整快照。只返回动作结果时不能推进本地版本。没有权限的视图固定为 null。结束本局时清除旧私密视图。
3. v1 基线使用完整快照。独立视图消息用于同版本补充，只接受当前房间、对局、阶段和已应用版本一致的消息。更高版本先发 room.sync，忽略旧版本。不得拼接跨版本视图。
4. 重连沿用同一 sessionId 和去重记录。新连接鉴权成功后替换旧连接，旧连接收到 SESSION_REPLACED 后清除本地凭证且不再自动重连。忽略非活动 connectionId 的迟到回调。
5. 请求超时仅可用原 requestId 重试相同操作。并发重复请求共用首次结果。跨局旧动作必须拒绝，已处理操作只回送历史结果。关房、撤销或过期后不再对外返回缓存结果。
