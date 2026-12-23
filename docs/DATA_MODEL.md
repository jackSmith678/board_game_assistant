# DATA_MODEL.md
# 核心数据模型基线

> 下列为概念字段与约束。具体语言类型、序列化命名和数据库映射由阶段 1/2 形成代码级 schema，并以测试锁定。

## Room
- roomId：随机唯一 ID
- joinTokenHash：加入令牌摘要，不保存明文
- status：creating / waiting / preparing / playing / paused / finished / closed
- hostMode：player / spectator
- hostId：房主管理身份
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
- sessionTokenHash：恢复凭证摘要
- reconnectExpiresAt

## GameSession
- gameId、gameVersion
- phase
- stateVersion
- authoritativeState：仅服务端持有
- startedAt、updatedAt
- result（finished 后生成）

## Session / Token
- 玩家 session token 与 room join token 分离。
- 管理令牌只留在房主 App，不进入二维码、浏览器公开配置或玩家状态。
- Token 使用密码学安全随机数；服务端保存摘要，比较使用安全方式。
- 退出/踢出/关闭房间后立即撤销相应凭证。

## 版本与快照
- 每次权威状态变更递增 stateVersion。
- 客户端收到旧版本不得覆盖新版本。
- 发现版本缺口时请求完整快照。
- 快照必须按接收者身份裁剪，不得持久化或广播含有不必要私密信息的混合对象。
