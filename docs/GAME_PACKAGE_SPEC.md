# 游戏包开发与安装 · SDK 1.0

第一次制作独立游戏，可先跟着[作者指南](GAME_DEVELOPMENT_GUIDE.md)完成双人游戏「日月默契」，再用本文核对接口和限制。

适用于 0.6.5 的 [方案 B](adr/011-game-packages.md)。版本分三层，SDK 决定包能否加载，游戏版本标识玩法发布，局域网协议仍为 v1。当前两款正式游戏仍使用 [Dart 接口](GAME_PLUGIN_SPEC.md)，本文以原创技术样例[击掌接力](../games/relay/)说明独立包路径。

## 直接体验

1. 启动 [Flutter 房主端](../apps/host_app/README.md)，建房前打开“游戏详情、内容与历史”。点击“安装接力示例”，或在手机中选择[签名 ZIP](../apps/host_app/assets/examples/relay.zip)导入。两者经过相同校验。链接安装需要 HTTPS 直链和可达网络。
2. 核对名称、版本、来源，确认后返回首页。新安装的游戏已选中。房主参与时再加入一名玩家，仅主持时加入两人。全部准备后开局。
3. 按座次击掌，每棒 20 秒。重复或抢先点击无效。全员完成后结算，超时、永久退出或房主结束会中止。暂时掉线仍计时。暂停后可在恢复时接续。
4. 关闭房间后可停用、切换至保留版本或卸载。卸载保留匿名历史。玩家设备无需安装任何文件。

## 制作与签名

每个包仅有以下四个文件，不含外层目录和隐藏文件。工具按固定名称读取，使用 ZIP Store 或 Deflate。导入上限 2 MiB，文件名大小写敏感，文本均为 UTF-8。

| 文件 | 解压后限制 | 职责 |
|---|---|---|
| manifest.json | 16 KiB | 清单，[完整示例](../games/relay/manifest.json) |
| server/main.js | 256 KiB | 只在房主 QuickJS 中执行的同步 step 函数 |
| web/index.html | 1 MiB | 双端共用页面，内联 CSS、脚本和所需素材 |
| signature.ed25519 | 64 字节 | 工具生成的二进制签名 |

清单只接受示例的十个键。id 为点分的多个小写段，每段字母开头，可含数字、下划线，总长最多 80。version 为三段非负整数，各段最多八位，无多余前导零。sdkVersion 固定为字符串 `1.0`。name、author、description 分别最多 40、80、512 个 UTF-16 代码单元。minPlayers、maxPlayers 是 2 至 10 内的整数，最小值不能超过最大值。minutes 为 1 至 600 的整数。entry 只含 server 和 web，值与上表完全一致。首版同时支持参与与仅主持，不接受自定义权限、外部资源、可执行原生库或扩展选项。

在仓库根目录执行以下命令。仅首次为自己的发布者生成密钥，存入仓库以外的受保护位置。示例公钥只能验证已提供的包。

```sh
flutter pub get
umask 077
mkdir -p "$HOME/.tongzhuo"
test -e "$HOME/.tongzhuo/publisher.seed" || openssl rand -base64 32 > "$HOME/.tongzhuo/publisher.seed"
dart run tool/package_game.dart games/relay "$HOME/.tongzhuo/publisher.seed" /tmp/relay.zip
```

开发时复制样例目录，将 id 改为自己的命名空间，修改规则与页面后打包。工具输出公钥。首次测试自有发布者时，在 apps/host_app 使用 `flutter run --dart-define=GAME_PUBLIC_KEY=公钥值`。同一受信发布者后续可直接打包新游戏或新版本，无需重新编译。不要分发种子、把私钥放进项目或让上传者自己声明受信。不得使用未授权的素材。

签名使用 Ed25519，消息以 UTF-8 的 `tongzhuo-sdk-1\n` 起始，依清单、服务脚本、页面顺序，逐个追加 UTF-8 的 `文件名 空格 十进制字节数 换行` 和原始文件字节。详见[打包工具](../tool/package_game.dart)与[实现](../packages/game_runtime/lib/src/manifest.dart)。校验来源后仍要审查脚本内容、投影、授权与离线行为。

## 规则入口

导出普通同步函数 `function step(event) { … }`。每次调用使用新引擎，所有跨动作数据通过 state 返回。无模块加载器、异步任务调度或联网接口。单次 JavaScript 执行预算 100 毫秒，堆 8 MiB，栈 256 KiB。规则需使用传入的时间和随机种子。不得依赖系统时间、全局变量或客户端声称的身份。

| event.kind | 字段及含义 |
|---|---|
| start | players 为按席位排序的 ID 数组，mode 为 player 或 spectator，另有 now 与 seed |
| play | state、phase、now、平台绑定的 playerId、type、params |
| timeout | state、phase、now，必须推进阶段或结束 |
| depart | state、phase、now、永久离开的 ids，暂停期间合并至恢复 |
| end | state、phase、now，必须立即结束 |

返回对象必须包含 state、public、private 和非空 phase。前三者均为对象。private 的键只能为开局名单中的玩家 ID，值为该席位的对象。state 绝不进入页面，public 会公开，作者只能写入可公开内容。可选 durationMs 为 1000 至 3600000 毫秒的整数或 null。nextPhase 默认为 true，同一阶段内保持期限可传 false。result 为公开结算对象，存在时终局，终局不再下发 private。单次返回 UTF-8 JSON 总计最多 96 KiB。

拒绝玩家操作时返回 `{"error":"INVALID_ACTION"}` 或 `{"error":"NOT_YOUR_TURN"}`。平台不提交状态。内部事件异常时清空视图并以 `{"aborted":true}` 中止，网页应处理此情况。[规则示例](../games/relay/server/main.js) · [状态校验与投影](../packages/game_runtime/lib/src/script_game.dart)

## 页面桥接

监听 window 的 message 事件，只处理 data.kind 为 snapshot 的对象。字段有 me、pending、matchId、phaseId、phase、status、deadline、remainingMs、serverOffsetMs、players、departedIds、publicState、privateState 和 result。可选值可能为空或缺失。仅主持时 me、privateState 为空。用 textContent 展示玩家文本。页面重载应能仅靠当前快照还原。断线后玩家页面卸载，重连后重新加载。

动作只允许以下五个键。type 以英文字母开头，后续可含数字和下划线，总长不超过 48。params 是至多 8 KiB 的 JSON 对象，不允许操作者身份字段。桥接层校验局与阶段，平台补齐会话、requestId 与鉴权，最终由规则判定是否合法。

```js
const action = {kind: 'play', matchId: view.matchId, phaseId: view.phaseId, type: 'tap', params: {}}
if (window.GameBridge) GameBridge.postMessage(JSON.stringify(action))
else parent.postMessage(action, '*')
```

[双端页面示例](../games/relay/web/index.html) · [房主容器](../apps/host_app/lib/presentation/package_board.dart) · [浏览器容器](../apps/player_web/src/PackageBoard.vue) · [安全边界](SECURITY.md) · [安装与数据](DATABASE_SCHEMA.md)

## 目前边界

仅允许受信发布者。还未提供任意作者自助发布、在线市场、公钥轮换界面或独立素材目录。题库与词库 JSON 不携带脚本。两款正式游戏迁移及删除旧分支属于 06.5 后续任务。平台商店分发与运行时加载须分别评审。

## 更新与回退测试

先装 1.0.0 接力示例，再导入仓库中的[独立更新包 1.0.1](../games/relay-1.0.1.zip)。该包只改变清单版本和击掌按钮文字。它位于 App 资源目录之外，更新后轮到自己时显示“击掌接力 · 传棒”。关房后在资料库切换上一版并重启验证。相同版本重复导入会被拒绝。

示例的签名私钥未保留。修改玩法时请使用自己的游戏 ID 和发布者密钥。维护内置测试样例时，若需更换公钥，应同时重新签发两个测试包并复测安装与回退。正式发布者需单独保管长期密钥。

在 apps/host_app 下运行以下命令可将外部文件传给集成测试，额外验证写入失败回滚和损坏版本回退。没有提供更新包时该附加用例明确标为跳过。

```sh
flutter test --no-pub integration_test/runtime_test.dart -d 设备ID \
  --dart-define="RELAY_UPDATE=$(openssl base64 -A -in ../../games/relay-1.0.1.zip)"
```
