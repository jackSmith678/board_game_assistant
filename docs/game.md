<!-- 由 tool/generate_game_sdk.dart 生成，请勿直接修改 -->
# 同桌独立游戏包开发指南

面向游戏作者和发布者。使用同桌 SDK 1.0 开发，最终交给房主的是一个**已签名的游戏 ZIP**。作者可以独立完成制作和打包，无需修改 Flutter 工程。App 0.6.5 只接受构建时已信任的签名。

## 1 从模板创建项目

### 准备 SDK

解压 `tongzhuo-game-sdk-1.0.zip`，进入包含 `pubspec.yaml` 的目录。开发时只需 Dart 和 SDK，签名时另需发布者密钥。可先用 `examples/relay.zip` 验证默认 App 的导入流程。不要把整个 SDK 导入 App。

### 选择源码示例

| 目录 | 可参考的实现 |
|---|---|
| `games/sun_moon` | 双人同时选择与超时 |
| `games/relay` | 依次行动与私密操作权限 |
| `games/quiz` | 五题小赛，随机抽题、限时提交和计分 |
| `games/undercover` | 词间暗号，个人暗号、轮流描述、匿名投票和加投 |

后两款由早期内置游戏迁出。要更换题目或词对，修改各自 `server/main.js` 开头的 `bank`，保留数据结构并重新签名。答题模板至少需要五道题，每题四个选项，正确答案下标从 0 开始。词对模板至少需要一组不同的词。

### 复制模板

准备 Dart 3.13 或兼容的 3.x 版本。以下命令在 SDK 解压目录执行，适用于 macOS 和 Linux。首次解析依赖需要联网或已有本地缓存。

```sh
dart pub get
cp -R games/sun_moon my_game
```

保持下列路径，文件均用 UTF-8，内容不能为空。

| 交付文件 | 作者需要确认的内容 |
|---|---|
| `my_game/manifest.json` | 将 `id` 改为自己的标识，如 `studio.first_game`。填写名称、作者、简介、人数和时长。首次版本可用 `1.0.0`。 |
| `my_game/server/main.js` | 保留 SDK 规定的同步入口，检查所有事件都有合法返回值，敏感数据只发给对应席位。 |
| `my_game/web/index.html` | 保留双端消息通道。文件必须自包含，不引用外部脚本、网络素材或其他本地路径。 |

### 打包前核对

按下方接口说明核对版本、字段、入口和体积。沿用示例 ID 会被识别为同一款游戏。

**先确认发布者。** 如果房主使用的 App 只信任内置示例公钥，需要维护者先提供信任新发布者公钥的构建。作者不能靠修改 `author` 字段获得信任。

### 实现一次完整交互

服务脚本在 `start` 时创建状态。页面收到快照后按 `publicState` 和本人的 `privateState` 渲染，提交动作时带上最新对局和阶段编号。脚本在 `play` 中根据平台传入的身份校验动作，返回更新后的状态和视图。重连时仅凭新快照应能恢复页面。分别处理超时、退出和房主结束，最终返回公开的 `result`。

## 2 游戏包格式

### 文件和版本

<!-- sdk:begin -->
清单中的 `sdkVersion` 固定为 `"1.0"`。房主模式为 `player` 和 `spectator`。

| 游戏 ZIP 中的路径 | 解压后大小 |
|---|---|
| `manifest.json` | 最多 16 KiB |
| `server/main.js` | 最多 256 KiB |
| `web/index.html` | 最多 1024 KiB |
| `signature.ed25519` | 固定 64 字节 |

<!-- sdk:end -->

归档不超过 2 MiB，用 ZIP Store 或 Deflate。前三个文件是非空 UTF-8 文本，签名为二进制。文件名区分大小写，禁止目录条目、重复项、额外文件、链接和加密压缩。

### 清单必须且只能包含以下十个字段

| 字段 | 约束 |
|---|---|
| `id` | 总长最多 80。至少两段，以点分隔。每段用小写英文字母开头，后续可用小写字母、数字和下划线。 |
| `name`、`author`、`description` | 非空字符串，上限依次为 40、80、512 个 UTF-16 代码单元。避免控制字符和双向排版控制符。 |
| `version` | 三段数字组成的字符串，每段最多八位，无多余前导零。 |
| `sdkVersion` | 使用上表前的版本字符串。与游戏版本、局域网协议版本分别管理。 |
| `minPlayers`、`maxPlayers` | 2 至 10 的整数，最小值不超过最大值。 |
| `minutes` | 1 至 600 的整数，仅表示预计时长。 |
| `entry` | 只含 `server` 和 `web`，值分别是 `server/main.js` 与 `web/index.html`。 |

### 签名与兼容性

工具从 Base64 文件读取 32 字节的 Ed25519 种子。签名消息以 UTF-8 编码的 `tongzhuo-sdk-1\n` 开始，依次处理清单、服务脚本和客户端文件。每项先写入“路径、一个空格、十进制字节数、换行”，再追加原始字节。换行使用单个 LF。签名文件本身不参与签名。

App 在导入和重新加载时复验。相同 ID 的保留版本必须来自同一公钥。SDK 接口有不兼容改动时，应先明确宿主支持的版本，再更新校验器、模板和文档，重新导出并测试旧包和新包。

## 3 运行时接口

### 宿主调用

宿主每次在独立的 QuickJS 实例中调用同步函数 `step(event)`。所有事件含 `kind` 和毫秒时间戳 `now`。除 `start` 外还会传入上次的 `state` 和当前 `phase`。

| 事件 | 附加字段与返回要求 |
|---|---|
| `start` | `players` 为按席位排列的 ID 数组，另有 `mode` 和整数 `seed`。初始状态不能是终局。 |
| `play` | `playerId` 由平台绑定，另有 `type`、`params`。拒绝时只返回 `error`，取值为 `INVALID_ACTION` 或 `NOT_YOUR_TURN`。 |
| `timeout` | 必须开始新阶段实例或结束。 |
| `depart` | `ids` 是永久退出的 ID 数组。暂停期间的退出在恢复时合并。 |
| `end` | 必须立即返回终局结果。 |

### 成功返回值

| 字段 | 契约 |
|---|---|
| `state`、`public`、`private` | 必填对象。依次为宿主内部状态、公共数据、按开局玩家 ID 索引的个人对象。无个人数据也需返回 `{}`。 |
| `phase` | 非空字符串，最多 48 个 UTF-16 代码单元。 |
| `durationMs`、`nextPhase` | 时限为 1000 至 3600000 的整数，空值或省略表示无限时。默认创建新阶段。传 `false` 时保持原阶段名和截止时间。 |
| `result` | 空值或省略表示继续。任何对象均表示公开结算，终局停止下发个人数据。 |

单次执行预算 100 毫秒，堆 8 MiB，栈 256 KiB。整个返回值的 UTF-8 JSON 不超过 96 KiB。不提供网络、文件、定时器或异步任务调度。内部事件失败时平台可返回 `{"aborted":true}` 并清空公开数据。

### 客户端消息

接收 `kind=snapshot` 的 `message` 事件。快照含 `me`、`pending`、`matchId`、`phaseId`、`phase`、`status`、`deadline`、`remainingMs`、`serverOffsetMs`、`players`、`departedIds`、`publicState`、`privateState` 和 `result`。可选值可能为空或缺失。仅主持时没有本人席位和私密数据。

只发送 `kind=play`、最新 `matchId` 与 `phaseId`、`type`、`params` 五个键。房主端通过 `GameBridge.postMessage` 发 JSON 字符串，浏览器通过 `parent.postMessage` 发对象。`type` 匹配 `^[a-zA-Z][a-zA-Z0-9_]{0,47}$`。

`params` 必须是最多 8 KiB 的 JSON 对象。顶层禁用 `playerId`、`actorId`、`role`、`seatIndex`、`isHost`、`permissions`、`hostId`。操作者身份由房主端判定。

## 4 签名和交付

### 发布者生成游戏 ZIP

在 SDK 解压目录执行。已持有发布密钥时，将 `SEED` 指向原文件。以下命令仅在文件不存在时生成新的测试密钥。种子保存在项目外，必须单独备份，切勿随包发送。

```sh
SEED="$HOME/.tongzhuo/publisher.seed"
(umask 077; mkdir -p "$HOME/.tongzhuo" &&
  { test -e "$SEED" || openssl rand -base64 32 > "$SEED"; })
dart run tool/package_game.dart my_game "$SEED" my_game-1.0.0.zip
unzip -l my_game-1.0.0.zip
```

如需通过链接分发，将原始游戏 ZIP 放在直接返回 HTTP 200 的 HTTPS 地址，避免分享页和重定向。

工具会输出 ID、版本和 `GAME_PUBLIC_KEY`。把公钥交给平台维护者核对。ZIP 内应恰好有三个源文件和 `signature.ed25519`，没有外层文件夹。签名后改动任何源文件都要重新打包。

### 房主导入并联机验证

1. 关房后在首页「我的游戏」下点「导入 ZIP」，选择生成的游戏 ZIP。也可点「通过链接安装」，填写直接返回 ZIP 的 HTTPS 地址。
2. 核对作者、名称、版本和人数，确认安装。让房主与玩家连到能互访的可信局域网。房主保持 App 在前台，断开外网后仍可开局。
3. 参与型房主占一席，仅主持不占席。玩家扫码加入，全员在线并准备后开局。双方完成一局，返回大厅，重新准备并再开一局。

### 验收与常见故障

| 检查项 | 通过条件或处理方式 |
|---|---|
| 身份与重连 | 仅主持不能代替玩家操作。刷新原标签页后仍是原席位，收不到其他席位的私密数据。 |
| 异常和恢复 | 复测重复提交、暂停恢复、超时、永久退出和房主结束。旧动作不得影响下一局。 |
| 签名或初始化失败 | 核对目标公钥和原始 ZIP。用最少人数分别测试两种房主模式，检查初始化返回值和执行限额。 |
| 更新与回退 | 保持 ID 和签名密钥，递增版本并换输出文件名。关房后导入，重启核对，再测试「切换上一版」。已保留的版本无法重复安装。 |

请保留每次发布的源码和 ZIP。App 的资料库备份不包含独立游戏包。
