# 游戏插件契约

阶段 04 先通过测试插件验证通用引擎，数字竞猜暂缓，阶段 05 交付首款正式游戏，阶段 06 使用「五题小赛」验证扩展能力。平台协调器使用纯 Dart。阶段 06.5 起新增游戏使用 [SDK 1.0](GAME_PACKAGE_SPEC.md)，以签名 ZIP 交付 JavaScript 规则和同一份 Web 页面。游戏目录、网络路由和会话层不按游戏名称分支。

## 注册与配置

注册表按 gameId 与 gameVersion 唯一定位插件。metadata 包含名称、人数范围、预计时长、分类、支持的房主模式、重连能力、选项定义、规则版本和内容来源。校验重复注册、版本不兼容、非法默认值和缺失本地资源。开局固定规则、配置与内容版本。

## GamePlugin 方法

| 方法 | 输入 | 输出与约束 |
|---|---|---|
| metadata | 无 | 稳定标识、版本和能力 |
| validateOptions | 选项和内容版本 | 结构化校验错误或成功 |
| validatePlayers | 有序席位与选项 | 校验人数、模式和组合约束 |
| createInitialState | 冻结名单、选项、可注入随机源 | 只保留在房主端的初始状态 |
| handleAction | 旧状态、服务端动作上下文、类型化动作 | 新状态与事件，或不修改旧状态的拒绝原因 |
| phase / durationMs | 已提交状态 | 当前阶段名及本阶段时限，计时归协调器 |
| buildPublicState | 当前状态 | 所有人可见的白名单字段 |
| buildPrivateState | 当前状态、已绑定玩家 ID | 仅本人的私密字段，无权时为空 |
| buildHostViewState | 当前状态、管理权限 | 当前可用管理操作，默认不含答案 |
| isFinished | 当前状态 | 是否终局 |
| buildResult | 已结束状态 | 按规则可公开的结算内容及中止原因 |

## 动作与时间

协调器校验连接、去重、房间和对局，再将操作者、phaseId、服务端时间和随机源传入插件。定时器由协调器持有，超时和永久离开转换为内部事件。浏览器不得提交内部事件。计时到期以服务端接收时刻判定，等于截止时刻按超时处理。

合法动作与结果在一次房间提交中生效。插件不自行发送消息、不写数据库、不分配版本。游戏结束时生成一次结果，客户端显示服务端提供的可操作项。

## 迁移期内置 Dart 游戏的接入方式

1. 实现 [GamePlugin](../packages/game_core/lib/src/contracts.dart)，状态使用不可变对象。业务拒绝抛出 `GameError`。成功时返回 `GameStep`，默认切换阶段实例。只更新状态且沿用期限时设置 `nextPhase: false`。限时阶段由 `durationMs` 返回正整数，非限时阶段返回 null。
2. 在 [GameRegistry](../packages/game_plugins/lib/game_plugins.dart) 注册插件，提供实际可用的本地资源名称。按 `id` 和 `version` 取得 `RegisteredGame`，在房主端创建房间时传入 `game`。阶段 06 由 [LocalLibrary](../apps/host_app/lib/infrastructure/local_library.dart) 通过 [ContentPack](../packages/game_plugins/lib/src/content.dart) 装配 [Undercover](../packages/game_plugins/lib/src/undercover.dart) 和 [Quiz](../packages/game_plugins/lib/src/quiz.dart)。[HostController](../apps/host_app/lib/application/host_controller.dart) 建房时取得当前已启用的插件。直接创建协调器时仍可省略插件以测试纯大厅。所有席位都在线且准备后，管理端调用 `LobbyServer.startGame(options: ...)`。
3. [协调器](../packages/game_core/lib/src/coordinator.dart) 接收 `Play`，由房间或服务端计时器提供 `PhaseTimeout`、`Departures`、`EndMatch`。插件必须处理内部事件。结束命令必须返回终局，超时必须推进阶段或终局。暂停期间的永久离开在恢复时按集合一次交给插件处理。
4. 主持管理操作通过房主应用调用。参与型房主使用 `hostPlay` 和独立席位。浏览器的 `Realtime.play` 从当前快照读取对局与阶段，直接使用已绑定的连接，不传入操作者身份。

[测试插件](../test/support/secrets.dart) 仅在测试中加载。[真实 WebSocket 用例](../apps/host_app/test/lobby_server_test.dart) 展示如何为同一插件验证两位玩家和主持视图。[正式对局用例](../apps/host_app/test/undercover_server_test.dart) 通过生产注册入口验证两种房主模式。新增独立游戏先确认规则，再使用同一份页面适配两端。

## 目录与配置

`GameMetadata.manifest` 给出 ID、游戏和内容版本、API、人数、时长、名称、分类、规则、来源、房主模式、恢复能力、资源及配置。选项采用 `choice` 类型，含标签、可选值和默认值。注册表校验默认值与选项一致，拒绝重复版本、未知 API、无效人数和缺少资源。目录展示已安装游戏，停用后不可通过 `resolve` 开局。仅建房前可更换游戏及编辑内容。

## 新增游戏的验收

- 提交原创规则、清单、配置、领域实现、两端视图、离线资源与来源记录。
- 使用确定性时钟和随机源复现正常、非法、重复、超时、暂停、退出与终局用例。
- 比较公开、不同玩家和主持视图的序列化结果。验证重连快照与同版本实时状态一致。
- 通过纯规则测试和真实协议入口运行同一组动作。检查变更清单，确保房间、网关和会话核心无需改动。

## 独立包路径

参见[阶段 06.5](PHASES/PHASE_06_5_GAME_RUNTIME.md)。外部作者实现 step(event) 和一个页面，平台提供 [ScriptGame](../packages/game_runtime/lib/src/script_game.dart) 适配器。清单 id、version 对应内部 gameId、gameVersion，sdkVersion 与局域网协议版本独立。现有无点 ID 保留给旧游戏，独立包必须使用点分 ID。
