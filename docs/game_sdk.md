# 同桌游戏开发 SDK 生成与接口说明

维护者按本文实现 SDK 并生成游戏开发指南。输入是平台支持的包格式和运行时契约，输出是独立 SDK ZIP 和[游戏开发指南](game.md)。游戏作者只需解压 SDK，房主只需导入作者交付的签名游戏 ZIP。

## 1 开发与导出 SDK

### 实现顺序

1. 与平台约定第 2、3 节的格式与行为。在 `game_runtime` 的 `GameManifest` 中实现清单校验、路径、大小和签名消息，在 `ScriptGame` 中校验脚本返回值。房主模式取自 `game_models` 的 `HostMode`。
2. 在 `tool/package_game.dart` 中复用清单校验和签名消息。只读取规定的三个源文件，校验后签名，输出四个文件（授权开发者包为五个文件）组成的 ZIP 和发布者公钥。私钥只从作者指定的外部文件读取。
3. 维护 `games/` 下的模板，覆盖同步规则入口、快照渲染和双端动作通道。模板仅用于开发和测试。新增游戏无需修改平台或 SDK。
4. 在 `tool/generate_game_sdk.dart` 中按白名单收集依赖、模板和工具。校验模板版本，从运行时生成限额表，将本文第 2、3 节填入 `tool/game.md.in` 的接口占位符，生成 `docs/game.md` 并写入 SDK。

### 在同桌仓库根目录导出

```sh
flutter pub get
dart run tool/generate_game_sdk.dart
dart run tool/generate_game_sdk.dart --check
```

导出到 `build/game_sdk/tongzhuo-game-sdk-1.0.zip`，同时更新本文限额表与游戏指南。`--check` 只读校验模板清单、限额表和完整指南。修改作者操作步骤请编辑模板，修改接口请编辑本文或运行时，再重新导出。

| SDK 内的文件 | 用途 |
|---|---|
| `pubspec.yaml`、`packages/` | 独立 Dart 工作区，包含打包所需的三个本地库。首次使用需解析依赖。 |
| `tool/package_game.dart` | 复用平台打包工具，读取源码、校验清单、生成签名和游戏 ZIP。 |
| `games/`、`examples/relay.zip` | 四份源码模板和一个可在默认 App 中安装的签名样例。 |
| `docs/` | 作者指南与本接口说明。导出清单排除了房主 App 工程和发布密钥。 |

### 脱离 Flutter 仓库验收

把 SDK 解压到仓库外的空目录，在该目录执行以下命令。需要 Dart 3.13 或兼容的 3.x 版本和 OpenSSL。临时密钥仅用于检查打包过程。

```sh
dart pub get
(umask 077; key=$(mktemp) && trap 'rm "$key"' EXIT &&
  openssl rand -base64 32 > "$key" &&
  dart run tool/package_game.dart games/sun_moon "$key" test.zip)
unzip -l test.zip
```

应输出模板 ID、版本、公钥以及四个归档条目。临时密钥签出的包只能装到信任该公钥的构建。验证普通安装流程可使用 `examples/relay.zip`。

### 更新与回退测试

在完整仓库的 `apps/host_app` 中使用专用测试设备。签名样例由测试命令注入，正式构建不含任何游戏包。运行时测试覆盖空库、安装、重启、卸载、写入失败、版本切换和损坏回退。联机测试会在测试设备安装样例、建房并写入历史。

```sh
flutter test --no-pub integration_test -d 设备ID \
  --dart-define="TEST_GAME=$(openssl base64 -A -in ../../games/relay-1.0.0.zip)" \
  --dart-define="RELAY_UPDATE=$(openssl base64 -A -in ../../games/relay-1.0.1.zip)"
```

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

授权开发者包额外包含根目录下的 `developer.json`，最多 2 KiB。归档不超过 2 MiB，用 ZIP Store 或 Deflate。前三个文件是非空 UTF-8 文本，签名为二进制。文件名区分大小写，禁止目录条目、重复项、额外文件、链接和加密压缩。

### 清单的十个必填字段

可选字段仅有 `testBuild`，存在时必须为布尔值 `true`。打包参数 `--test` 会将它写入 ZIP 内的清单并签名，源目录保持原样。旧版 App 可能拒绝包含新字段的包。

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

工具从 Base64 文件读取 32 字节的 Ed25519 种子。签名消息以 UTF-8 编码的 `tongzhuo-sdk-1\n` 开始，依次处理清单、服务脚本和客户端文件。每项先写入“路径、一个空格、十进制字节数、换行”，再追加原始字节。换行使用单个 LF。授权开发者包按相同规则在末尾追加 `developer.json`。签名文件本身不参与签名。

证书使用 UTF-8 JSON 数组 `[开发者公钥, 作者名, ID前缀, 到期秒数, 官方签名]`。公钥和签名使用 Base64，到期时间是 Unix 秒。官方使用 Ed25519 签署 UTF-8 编码的 `tongzhuo-developer-v1\n` 加前四项的 Dart `jsonEncode` 数组。App 用构建指定的 `GAME_ROOT_PUBLIC_KEY` 验证证书，再用证书公钥验证游戏，核对作者和 ID 范围。提供证书时必须通过整条验证链。旧版 App 不接受第五个文件。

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
