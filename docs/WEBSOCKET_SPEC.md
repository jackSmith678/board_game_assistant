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
| session.hello | sessionToken | 绑定会话，仅握手一次。可附带非负整数 lastStateVersion |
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
| session.accepted | playerId、handshakeMs、heartbeatMs、timeoutMs、reconnectWindowMs、retryBaseMs、retryMaxMs |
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
    "status": "waiting", "gameId": "undercover_original",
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

## 阶段 03 的在线判定

浏览器在收到首份有效快照后按下发间隔发送 session.ping，收到相同 requestId 的 session.pong 才续期。房主在握手成功后监测已鉴权客户端消息。超过失联阈值时尽力发送 session.reconnect_required，reason 为 HEARTBEAT_TIMEOUT，随后断开并广播离线状态。握手超时返回 HANDSHAKE_TIMEOUT 并关闭本条连接。协议版本不符返回 UNSUPPORTED_PROTOCOL，停止重试并提示刷新。

锁屏或离线满 2 小时后，已入座玩家仍可恢复原身份。服务端默认留出额外 5 分钟用于重新联网。原页面重新可见且心跳已超时时，立即发起恢复。恢复请求和握手均可携带原版本。服务端发送完整快照，不依赖客户端补发旧动作。独立视图或心跳表明房间版本领先时，玩家端只发出一条等待中的 room.sync。以完整快照为准，拒收主持视图和跨局补充。各类型样例见 [共享测试数据](../test/fixtures/realtime.json)。

## 通用引擎与权限

开局后的完整快照含 `phase`、`gameVersion`、`contentVersion`、`deadline`、`remainingMs`、`departedIds` 和 `result`。截止时间使用 UTC 毫秒，暂停时改用剩余毫秒，无时限时两者均为空。`departedIds` 只包含已永久离开本局的公开席位 ID。结算时清除私密视图，仅返回可公开的结果。大厅不需要这些扩展字段。未启用插件时，原大厅的 `gameId` 只是兼容标识，不能据此推断已经开局。

`game.action` 的操作者来自连接。参数顶层保留 `playerId`、`actorId`、`role`、`seatIndex`、`isHost`、`permissions`、`hostId`，客户端提交这些字段会收到 INVALID_REQUEST。合法目标可使用 `targetPlayerId`。准备和游戏动作共用同一会话的请求编号。恢复暂停后会换发阶段标识，迟到的旧阶段动作会被拒绝。

## 「词间暗号」快照

阶段 05 继续使用协议 v1。`game.action` 的 `actionType` 为 `describe`、`vote` 或 `abstain`，参数和状态字段见[规则](GAME_RULES/UNDERCOVER.md)。投票期间其他人提交只推进房间版本，同一投票阶段保留 `phaseId` 和截止时间。加投会换发新阶段标识。客户端用信封 `timestamp` 估计与房主的时钟差，仅供倒计时显示。`serverOffsetMs` 是浏览器本地计算值，不上行。

## 「五题小赛」快照

阶段 06 使用 `gameId=quiz_original`。在 `question` 阶段通过 `game.action` 提交 `actionType=answer`，`params` 只含整数 `index`（0 至 3）。每人一次，后续提交不延长截止时间。进入揭晓或新题时更换 `phaseId`。`publicState` 包含题号、总数、题目、选项、已提交人数和已结算积分。仅在 `reveal` 或正常终局返回 `correctIndex`。`privateState.selected` 只回给本人，未选时为 null。主持视图仅有参赛人数。

`finished` 的 `result` 仅报告正常结算的 `best`、`winnerIds` 及原因，或中止的 `winner=aborted` 和原因。退出者从积分榜和最终名单中移除。规则详见[五题小赛](GAME_RULES/QUIZ.md)。

## 消息顺序与恢复

1. 阶段 02 实现 session.hello、session.accepted、player.ready、room.action_result、room.snapshot、session.error、session.ended 和 room.closed。阶段 03 实现自动恢复、心跳和缺口同步，阶段 04 接入通用引擎。验证插件只用于测试，数字竞猜暂缓。
2. 每次变更先提交，再回传结果和按接收者生成的完整快照。只返回动作结果时不能推进本地版本。没有权限的视图固定为 null。结束本局时清除旧私密视图。
3. v1 基线使用完整快照。独立视图消息用于同版本补充，只接受当前房间、对局、阶段和已应用版本一致的消息。更高版本先发 room.sync，忽略旧版本。不得拼接跨版本视图。
4. 重连沿用同一 sessionId 和去重记录。新连接鉴权成功后替换旧连接，旧连接收到 SESSION_REPLACED 后清除本地凭证且不再自动重连。忽略非活动 connectionId 的迟到回调。
5. 请求超时仅可用原 requestId 重试相同操作。并发重复请求共用首次结果。跨局旧动作必须拒绝，已处理操作只回送历史结果。关房、撤销或过期后不再对外返回缓存结果。

## 0.6.5 游戏包兼容

仍使用协议 v1。独立游戏 ID 使用点分名称，浏览器外壳加载 /game/index.html。页面的 play 消息经[桥接验证](GAME_PACKAGE_SPEC.md)后转为 game.action，页面本身不持有 WebSocket、requestId、sessionToken 或管理权。房主参与时以本机席位调用 hostPlay。room.snapshot 仍按接收者生成，页面只接收裁剪后的字段，断线重连以最新快照重建。
