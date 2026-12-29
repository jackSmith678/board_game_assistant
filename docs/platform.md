# 同桌 Flutter 游戏平台实现

Flutter 工程只负责通用平台。房主用 Android 手机或 iPhone 导入游戏包、建房和主持对局，玩家用浏览器加入。平台按 SDK 1.0 契约加载签名 ZIP，游戏规则、素材和交互界面都由包提供。

## 平台边界与验收目标

- 构建和启动允许游戏库为空。首页提供本地文件和下载链接两个入口。空库时提示导入并禁用开局，安装成功后显示可选游戏。
- 平台从清单读取名称、人数、时长和入口，按 ID 和版本管理安装记录。禁止按游戏 ID 分支、注册具体规则或要求作者修改 Flutter 资源清单。
- 宿主负责验证身份、计时、调用 `step(event)` 和分发快照。游戏包负责判断动作是否合法、更新状态、生成个人视图和结算结果。接口见[游戏 SDK 开发文档](game_sdk.md)第 2、3 节。

平台只打包 `assets/player_web/` 中的通用网页。游戏源码和签名样例统一放在仓库的 `games/` 下，供 SDK 和测试使用。构建房主端无需读取该目录。新增游戏只需向 App 导入受信任的游戏包。

## 1 启动服务与模块分工

### 运行房主端

在仓库根目录执行。项目使用 Flutter 3.47.7 和 Dart 3.13.5。Android 构建需 JDK 17、Android SDK 36、NDK 和 CMake。iOS 构建需 macOS 和 Xcode，真机运行还需配置 Runner 签名。

```sh
flutter doctor -v
cd apps/host_app
flutter pub get
flutter devices
flutter run -d 设备ID --dart-define=APP_ENV=development
```

替换设备 ID。仓库已包含离线资源，普通调试无需 Node.js。原生依赖或构建参数变化后完整重启。启动 App 时初始化资料库并检查离线资源，创建房间时才开启局域网监听。

### 按职责定位源码

房主端代码位于 `apps/host_app/lib`。通用库位于仓库根目录的 `packages`，通过 Dart 工作区解析。

| 入口 | 负责的工作 |
|---|---|
| `application/host_controller.dart` | 管理服务、资料库、地址变化和历史写入。 |
| `domain/room_coordinator.dart` | 管理席位、会话、准备状态、请求去重和房间版本。 |
| `infrastructure/lobby_server.dart` | 注册路由，发布变更，定期清理过期会话。 |
| `infrastructure/socket_gateway.dart` | 绑定连接身份、限流、替换旧连接，按接收者发送快照。 |
| `game_core`、`game_runtime` | 提供纯 Dart 协调器和独立包适配器。宿主注入执行器，网络层只处理通用消息。 |
| `infrastructure/local_library.dart` | 从验签通过的安装记录建立目录，管理激活版本，协调 SQLite 和应用私有目录。 |

### 建房与关房

`HostController.create` 枚举可用 IPv4 地址，校验离线资源，固定当前包版本并生成邀请凭证。`LocalHttpServer` 优先绑定 8080，端口冲突时申请系统空闲端口。监听成功后公布实际地址，每 3 秒刷新网络接口。

关房时停止监测和过期检查，撤销会话，尽力发送 `room.closed`，关闭套接字和 HTTP 服务。等待历史写入结束后释放常亮设置。房主进程终止后不能恢复旧房间。

## 2 局域网协议与会话

### 从加入到恢复

HTTP 和 WebSocket 共用同一端口，协议版本为整数 `1`。受保护的 HTTP 请求用 `Authorization: Bearer` 传递凭证。POST 使用 UTF-8 JSON，携带 `protocolVersion` 和 `requestId`。

| 路由或消息 | 服务端行为 |
|---|---|
| `GET /api/health` | 返回状态和协议版本。用第二台设备验证局域网连通性。 |
| `GET /api/room` | 用邀请令牌、6 位加入凭证或有效会话取得房间摘要。房间号只供核对。 |
| `POST /api/join` | 校验锁房、容量和昵称，分配席位并返回独立的 `sessionToken`。 |
| `GET /ws`、`session.hello` | 升级连接并绑定会话。每席只保留一条有效连接，新连接替换旧连接。 |
| `POST /api/reconnect` | 校验原会话、房间和 `lastStateVersion`。恢复后重新握手，接收最新完整快照。 |
| `POST /api/leave` | 立即撤销会话。主动退出与短暂断线分开处理。 |
| `GET /api/config` | 向有效会话返回协议、资源版本和当前时序参数。 |

### 房间状态与写入顺序

1. 服务就绪后从 `creating` 进入 `waiting`。切换房主身份会重置准备状态。
2. 满足人数要求且全员在线并准备后，冻结席位，进入 `preparing`。初始化成功进入 `playing`，失败回到 `waiting`。
3. 暂停进入 `paused`，保存剩余时间。恢复时重建截止时间并更换 `phaseId`。结束进入 `finished`，返回大厅后重置准备状态。关房进入 `closed`。
4. 网关先校验会话，再对准备和动作请求按会话与 `requestId` 去重。相同内容返回原结果，同一编号搭配不同内容返回 `REQUEST_ID_CONFLICT`。首次请求再校验当前对局和阶段。
5. 房间提交变更后分配 `stateVersion`。按席位分别构造 `room.snapshot`。客户端丢弃旧版本，有疑问时发送 `room.sync`。管理命令仅从房主应用内调用。

### 默认时序和限额

握手期限 5 秒，心跳间隔 10 秒，失联阈值 30 秒。未完成首次连接的席位最多保留 120 秒，已连接过的席位从检测到断线起保留 125 分钟。暂停不冻结会话期限。

单条客户端消息最多 16 KiB，服务端消息最多 128 KiB。每个已绑定会话每秒最多 10 条消息。数字凭证每分钟允许单一来源失败 5 次、全房失败 30 次。参数见 `game_protocol` 中的 `RealtimeConfig`。

## 3 游戏包接入与数据管理

### 导入游戏并完成一局

1. 启动 App，保持未建房状态。首页「我的游戏」和「游戏库与历史」均提供两个入口。使用[游戏开发指南](game.md)产出的签名游戏 ZIP。
2. 本地方式点「导入 ZIP」并选择文件。链接方式点「通过链接安装」，粘贴 HTTP 直链或点「扫描二维码」读取链接。确认地址后点「下载游戏包」。下载由房主设备发起，无需上传到平台服务器。
3. 核对名称、作者、版本和人数后确认安装。安装后自动选中，返回首页确认游戏和席位上限，选择参与或仅主持并创建房间。房主参与占一席，仅主持不占席。
4. 房主保持 App 在前台。玩家连入同一可信 Wi-Fi 或热点，扫码或使用完整地址和 6 位加入凭证。人数符合清单且全员在线并准备后开局。
5. 开局后，两端的游戏画面会铺满可用区域。点屏幕右侧的「⋯」打开平台菜单，拖动按钮可以换边或调整高度。支持全屏的浏览器可在菜单中点「浏览器全屏」隐藏地址栏。
6. 房主从菜单暂停、继续或结束本局。结算后点「⋯」再选「返回大厅」，全员重新准备即可再开一局。玩家可在菜单里查看同桌玩家和玩法，或确认离开房间。打开菜单不会暂停计时。
7. 关房后重启 App，断开外网并保留局域网，验证已安装游戏可再次运行。用另一台空库设备或新版本测试第二种导入方式，避免重复版本被拒绝。

### 从导入到激活

1. 房间外由 `GamePackage` 读取本地 ZIP，或主动下载 HTTP 直链。仅接受直接返回 200 的响应，拒绝重定向和超过 2 MiB 的归档。局域网服务不提供上传或远程安装接口。
2. 校验文件白名单、路径、大小、CRC、Ed25519 签名和清单。用户确认后，`LocalLibrary.installGame` 检查发布者和版本，用最少席位试运行两种房主模式。
3. `InstalledGames.stage` 写入独立的私有目录并重新校验。SQLite 在同一事务内更新目录、版本指针和选中项。事务失败时丢弃新副本，旧版本继续可用。
4. 启动时复验每个包，跳过损坏版本。有可用旧版时回退。最多保留 24 个独立游戏 ID，每个 ID 最多两版。已开房时不切换版本。

### 游戏库与升级兼容

- 进入「游戏库与历史」可停用、启用、切换上一版或卸载。当前游戏不可用时自动选择另一款已启用的包。全部停用或全部卸载后可重新导入，建房按钮保持禁用。
- 首页根据当前清单限制席位上限。房主建房后，玩家大厅从快照的 `gameName`、`gameRules`、`minPlayers` 和房间容量 `maxPlayers` 展示玩法。开局后 Flutter WebView 和浏览器沙箱 iframe 加载同一份页面。局域网仅公开 `GET /game/index.html`，服务脚本和签名文件不对外提供。
- 设置备份 JSON 的 `backup` 为整数 `2`，只保存选中 ID 和停用列表。恢复前先安装相应游戏。旧版内容备份不能直接恢复。SQLite v2 保留旧目录、题库、词库与历史行，旧内容不会自动变成可执行游戏包。游戏作者在独立源码中维护题目和词对，变更后重新签名发布。
- 显示最近 100 局，支持清除历史。新记录只留房间和对局标识、游戏版本、时间、人数与房主模式，不保存昵称、选择、私密视图或结算内容。卸载不删除历史。

### 信任与隔离

默认信任的示例发布者公钥作为固定测试签名身份。用该公钥验证通过的游戏始终显示“（测试版）”。其他受信任发布者可使用 `--test` 签署测试包。接入自己的发布者时，在 `apps/host_app` 目录完整构建一次，替换下列公钥值。相同发布者的后续包可直接导入。私钥始终由发布者保管。

```sh
flutter run -d 设备ID --dart-define="GAME_PUBLIC_KEY=公钥值"
```

#### 签发官方开发者证书

官方保管独立的 Ed25519 根密钥种子，格式为 Base64 编码的 32 个随机字节。仅首次创建时生成，保存在仓库之外并离线备份。开发者提交打包工具输出的公钥、作者名和 ID 前缀。维护者核对身份与前缀归属后在仓库根目录执行，示例授权 `studio.*`。

```sh
ROOT="$HOME/.tongzhuo/official.seed"
(umask 077; mkdir -p "$HOME/.tongzhuo" && { test -e "$ROOT" || openssl rand -base64 32 > "$ROOT"; })
dart run tool/issue_certificate.dart "$ROOT" "$DEVELOPER_PUBLIC_KEY" "示例工作室" studio 2030-01-01T00:00:00Z developer.json
```

将 `developer.json` 交给开发者。将命令输出的根公钥配置到 App，同一根密钥签发的新证书无需重新构建。不要把根种子放进 App，也不要把受限开发者的公钥另外配置为直接信任的 `GAME_PUBLIC_KEY`。

```sh
cd apps/host_app
flutter run --dart-define="GAME_ROOT_PUBLIC_KEY=官方根公钥值"
```

使用 `tool/build.sh android` 或 `ios` 时可通过环境变量 `GAME_ROOT_PUBLIC_KEY` 传入。未配置时仅支持直接签名包。证书有效期依赖房主设备时间，导入、重新载入和建房时检查。到期不打断进行中的对局。当前不提供在线吊销。验签失败时显示“未验证”并拒绝安装。

#### 脚本与网络隔离

每次调用在新的 QuickJS 实例内执行，返回数据通过 `ScriptGame` 校验后才提交。对外只提供允许公开的资源和按席位裁剪的数据。HTTP 与 WebSocket 未加密，限可信局域网使用。日志不得写入凭证、私密数据或原始请求。

### 持久化和降级

| 存储位置 | 保存内容与故障处理 |
|---|---|
| 进程内存 | 活跃房间、会话和实时状态。断线可重连，重启应用后需重新建房。 |
| SQLite v2 | 目录、设置、版本引用及匿名历史。数据库无法打开时禁止安装，可在首页点「重试加载资料库」。历史写入失败不影响已完成的对局。 |
| 应用私有目录 | 保存已验签的独立包。备份不包含包文件、会话或历史，发布者应另存签名 ZIP。 |

### 平台回归

在仓库根目录运行下列测试。离线资源有变更时用 `./tool/build.sh prepare` 重新生成。完整检查用 `./tool/build.sh check`，需 Node.js 24、pnpm 11.25.0 和 Python 3。脚本也支持 `android`、`ios` 和 `all` 构建目标。iOS 产物未签名，Android 测试包使用调试密钥。

```sh
dart test test/game_core_test.dart test/runtime_test.dart
(cd apps/host_app && flutter test --no-pub test/host_controller_test.dart \
  test/lobby_server_test.dart test/game_room_test.dart test/game_package_test.dart)
```

真机复测应覆盖断外网建房、两端重连、锁房、暂停恢复、关房后旧会话失效，以及安装失败后保留上一版。
