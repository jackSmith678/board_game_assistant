# 核心数据模型基线

本文规定领域语义。[ADR 002](adr/002-protocol.md) 批准的版本与会话设计适用于下文。阶段 01 至 02 落实类型与序列化，阶段 06 处理 SQLite 映射。线上字段用 camelCase，时间为 UTC 毫秒整数，ID 为不透明字符串。

## Room

- roomId：随机唯一 ID
- joinTokenHash、pinHash：扫码令牌与数字凭证摘要
- status：creating / waiting / preparing / playing / paused / finished / closed
- hostMode：player / spectator
- hostId 为管理身份，仅房主端持有。hostPlayerId 为可空的独立席位标识。
- maxPlayers 为玩家席位上限。isLocked 只阻止新加入。roomCode 为展示用房间号。
- gameId、gameVersion、gameOptions
- players：按 seatIndex 排序
- createdAt、updatedAt
- stateVersion：单调递增的房间状态版本

## Player

- playerId：服务端生成
- nickname：服务端规范化和长度校验
- avatarId：本地资源 ID
- seatIndex：服务端分配
- isReady
- connectionStatus：connected / disconnected
- joinedAt、lastSeenAt
- 通过 playerId 关联一份有效玩家会话。公开列表只含 playerId、nickname、avatarId、seatIndex、isReady、connectionStatus。

## GameSession

- matchId 为每次成功开局生成的唯一 ID。同一房间再次开局必须更换。
- gameId、gameVersion、gameOptions 与开局玩家席位快照在本局固定。
- phase 和 phaseId 标识当前游戏阶段及其实例，重复进入同名阶段时更换 phaseId。
- 对局引用 Room.stateVersion，不维护独立计数器。
- authoritativeState：仅服务端持有
- startedAt、updatedAt
- result（finished 后生成）

## Session 与凭证

- 内部记录 sessionId、roomId、playerId、sessionTokenHash、activeConnectionId、reconnectExpiresAt、revokedAt 和请求去重结果。
- 已连接玩家断线后默认保留席位 125 分钟，恢复成功后清除期限。连接替换与断开顺序见 [消息规范](WEBSOCKET_SPEC.md)。
- 玩家 session token 与 room join token 分离。
- 管理令牌只留在房主 App，不进入二维码、浏览器公开配置或玩家状态。
- Token 使用密码学安全随机数。服务端保存摘要，比较使用安全方式。
- 退出/踢出/关闭房间后立即撤销相应凭证。

## 本机资料库

阶段 06 由房主应用保存游戏目录、启用状态、当前选择、内容版本及匿名结算摘要。当前选择与目录只在建房前可改。存储层不保留协议快照、凭证、玩家姓名、个人答案或逐步记录。对局结束后的历史渲染只读取摘要。见[数据表和文件约束](DATABASE_SCHEMA.md)。

## 版本与快照

- 房间进入 waiting 时 stateVersion 为 1。每次成功的可见状态提交只递增一次。心跳、拒绝、重复请求与仅内部维护的时间戳不递增。
- 客户端收到旧版本不得覆盖新版本。
- 发现版本缺口且未收到完整快照时发送 room.sync。
- 快照必须按接收者身份裁剪，不得持久化或广播含有不必要私密信息的混合对象。见 [同步流程](STATE_MACHINE.md)。

## 独立游戏包

[SDK 1.0](GAME_PACKAGE_SPEC.md) 将点分 id 与 version 映射到游戏元数据，首版 contentVersion 跟随 version。一个 ID 仅激活一版，至多保留一个上版。房间固定当前版本与页面。服务端 ScriptState 持有名单和完整返回值，state 只供下次规则计算，public 公开，private 只按已绑定 ID 读取，result 仅在结束后公开。陌生席位、错误类型或超限结果不可提交。会话、凭证和管理身份不传入脚本。
