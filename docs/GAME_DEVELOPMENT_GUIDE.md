# 同桌独立游戏包开发指南

本指南适用于同桌 App 0.6.5 和游戏包 SDK 1.0。你将制作一款双人游戏「日月默契」。两个人看到同一个词，在 30 秒内各选太阳或月亮。两人选得一样就成功。第一人提交后，对方仍可选择，倒计时继续。

**交付给房主的是受信发布者签名的 ZIP。** 房主在 App 内导入文件或填写 HTTPS 直链即可安装。玩家扫码后用浏览器加入，无需安装游戏包。当前没有面向任意作者的在线上传入口，房主也无法在 App 内添加公钥。

## 1 选择开发和安装方式

| 你的情况 | 从哪里开始 |
|---|---|
| 想先确认手机能玩 | 在首页打开「游戏详情、内容与历史」→「安装接力示例」→「确认」。按第 8 节的前 3 步建房开局，再按座次轮流击掌，每棒 20 秒。 |
| 会写 JavaScript 和 HTML，有合作发布者 | 按第 2 至 6 节写好三个文件，附上玩法、测试记录和素材来源，交给目标 App 已信任的发布者审核签名。 |
| 自己开发并调试房主 App | 先按第 2 至 6 节准备游戏。第 7 节生成测试包并运行信任自己公钥的 App，再按第 8 节联机。 |
| 已拿到签名 ZIP 或直链 | 直接到第 8 节安装。来源验证失败时查第 9 节。 |

### 准备三个源文件

有仓库时可以直接复制 [games/sun_moon](../games/sun_moon/) 目录。也可用文本编辑器按下列结构新建目录，将第 2、3、5 节的完整代码分别保存为 UTF-8 纯文本。

```text
sun_moon/
├── manifest.json
├── server/
│   └── main.js
└── web/
    └── index.html
```

### 一次操作怎样到达另一台手机

房主 App 在本机运行 `server/main.js`。页面只发送“我选择太阳”这样的动作。App 绑定操作者身份，调用 `step(event)` 裁定，再把公共数据和每个人自己的数据发给对应页面。两端都加载 `web/index.html`。建房、扫码、准备、重连和暂停由 App 负责。

## 2 编写游戏清单

将以下内容保存为 `manifest.json`。做自己的游戏时，先改 `id`、`name`、`author` 和 `description`。安装确认框会展示作者和玩法，把每人要做什么、时限和结束条件写清楚。

```json
{
  "id": "example.sun_moon",
  "name": "日月默契",
  "author": "同桌示例作者",
  "description": "两人看同一个词，30 秒内各选太阳或月亮。选得一样就成功。超时或有人退出则中止。",
  "version": "1.0.0",
  "sdkVersion": "1.0",
  "minPlayers": 2,
  "maxPlayers": 2,
  "minutes": 1,
  "entry": { "server": "server/main.js", "web": "web/index.html" }
}
```

### 清单校验规则

清单必须恰好包含这十个字段。字段名和路径区分大小写。请使用标准 JSON，去掉注释和末尾多余的逗号。

| 字段 | SDK 1.0 要求 |
|---|---|
| `id` | 至少两段，用点分隔，总长不超过 80。每段用小写英文字母开头，其余可用小写字母、数字和下划线。建议使用自己的命名空间，如 `myclub.sun_moon`。 |
| `name`、`author`、`description` | 上限依次为 40、80、512 个 UTF-16 代码单元。去掉首尾空白后不能为空，避免控制字符及双向排版控制符。 |
| `version` | 三段数字组成的字符串，每段 0 至 99999999，不加多余的前导零。更新时沿用 `id` 并递增版本。 |
| `sdkVersion` | 固定为字符串 `"1.0"`。它与游戏版本及 App 版本分别管理。 |
| `minPlayers`、`maxPlayers` | 2 至 10 的整数，最小值不大于最大值。示例只比较两人的答案，两个值都填 2。 |
| `minutes` | 1 至 600 的整数，用于展示预计时长。实际倒计时由规则的 `durationMs` 控制。 |
| `entry` | 只含 `server` 和 `web`，保持示例中的两个路径。 |

平台会用最少玩家数分别以「参与游戏」和「仅主持」试开局。规则需支持两种模式。当前清单不接受权限、自定义开局选项或额外资源字段。

### 把示例改成多人游戏

要支持 2 至 6 人，先把 `maxPlayers` 改为 6，再把第 3 节中 `matched` 的值改成 `ids.every(id => picks[id] === picks[ids[0]])`。在第 5 节把 `+ ' / 2'` 改为 `+ ' / ' + v.players.length`。最后改写玩法介绍，分别用两人、六人测试。

## 3 在房主端实现规则

将以下内容保存为 `server/main.js`。定义普通同步函数 `step`，直接返回可序列化的对象。开局用平台传入的随机种子选词，随后每个动作都从 `e.state` 接着计算。

```js
function step(e) {
  const words = ['海浪', '烟火', '白猫', '山风', '橘子', '纸飞机']
  const state = e.kind === 'start'
    ? { ids: e.players, word: words[e.seed % words.length], picks: {} }
    : e.state
  const { ids, word, picks } = state
  let result = null

  if (e.kind === 'play') {
    const { playerId, params } = e
    if (e.phase !== 'choose' || e.type !== 'pick' ||
        !ids.includes(playerId) || picks[playerId] ||
        Object.keys(params).length !== 1 ||
        !['sun', 'moon'].includes(params.choice)) {
      return { error: 'INVALID_ACTION' }
    }
    picks[playerId] = params.choice
    if (ids.every(id => picks[id])) {
      result = { matched: picks[ids[0]] === picks[ids[1]] }
    }
  } else if (['timeout', 'depart', 'end'].includes(e.kind)) {
    result = { aborted: true, reason: e.kind }
  }

  const personal = {}
  if (!result) {
    for (const id of ids) personal[id] = { choice: picks[id] || null }
  }
  return {
    state,
    phase: result ? 'result' : 'choose',
    durationMs: result ? null : 30000,
    nextPhase: e.kind !== 'play' || result !== null,
    public: { word, count: Object.keys(picks).length },
    private: personal,
    result,
  }
}
```

### 第一人提交后应当看到什么

甲选太阳后，公共数据只有 `{"word":"海浪","count":1}`。甲的个人数据为 `{"choice":"sun"}`，乙的为 `{"choice":null}`，仅主持的房主没有个人数据。此时 `result` 仍为 `null`。

乙选太阳时，结算为 `{"matched":true}`。乙选月亮时，结算为 `{"matched":false}`。两种结果都会结束本局。页面只需显示结果。

## 4 处理事件和计时

### 平台何时调用规则

事件都带 `kind` 和毫秒时间戳 `now`。除 `start` 外，还带上次的 `state` 和阶段名 `phase`。

| 事件 | 传入字段和处理要求 |
|---|---|
| `start` | `players` 是按席位排列的玩家 ID 数组，`mode` 为 `player` 或 `spectator`，另有整数 `seed`。初始化非终局状态。 |
| `play` | 用平台绑定的 `playerId` 检查资格，校验动作 `type` 和对象 `params`。拒绝时只返回 `{error:'INVALID_ACTION'}` 或 `{error:'NOT_YOUR_TURN'}`，原状态不变。 |
| `timeout` | 达到时限。必须进入新阶段实例或给出结算。示例中止本局。 |
| `depart` | `ids` 为永久退出的玩家 ID 数组。暂停期间的退出会在恢复时合并送达。短暂掉线期间继续计时。 |
| `end` | 房主点「结束本局」，必须立即返回终局结果。 |

### 每次成功都返回完整状态

| 返回字段 | 谁能看到及如何使用 |
|---|---|
| `state` | 必填对象，仅规则使用。保存名单、选择、题目或牌堆等跨动作数据。 |
| `public` | 必填对象，所有页面收到 `publicState`。只放可以公开的信息。 |
| `private` | 必填对象。键必须是开局名单中的 ID，值为对象。每席只收到自己的 `privateState`。没有个人数据时返回 `{}`。 |
| `phase` | 必填非空字符串，最长 48 个 UTF-16 代码单元。可用 `choose`、`vote` 等名称。 |
| `durationMs` | 可省略或为 `null` 表示不限时。限时用 1000 至 3600000 的整数。 |
| `nextPhase` | 默认为 `true`，创建新阶段编号并重新计时。设为 `false` 可沿用当前阶段名和截止时间。 |
| `result` | 省略或为 `null` 时继续。返回任何对象（包括 `{}`）都会公开结算并停止下发个人数据。 |

**多人同时选择时保留期限。** 示例中，第一人提交后返回 `nextPhase: false`。否则第二人手里的 `phaseId` 会过期，计时也会重置。轮流出手的游戏可沿用默认值，让每位玩家获得新的时限。动作恰好在截止时刻到达也按超时处理。

每次调用都会新建 QuickJS 引擎。使用 `now` 和 `seed`，不要依赖全局变量、系统时钟、模块、定时器、网络或异步任务。单次执行预算为 100 毫秒，堆 8 MiB，栈 256 KiB。整份返回值序列化为 UTF-8 JSON 后不得超过 96 KiB。

## 5 编写房主和玩家共用的页面

将下面从 `<!doctype html>` 到 `</html>` 的代码全部保存为 `web/index.html`。房主用 WebView，玩家用浏览器中的沙箱 iframe。页面每次都根据最新快照绘制，刷新或重连后无需回放之前的动作。

```html
<!doctype html>
<html lang="zh-CN">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>日月默契</title>
<style>
body{margin:0;min-height:100vh;display:grid;place-items:center;
  background:#182342;color:white;font:16px system-ui,sans-serif}
main{width:100%;text-align:center;padding:12px 0}
h1{font-size:32px;margin:12px 0} small{color:#c3d3fa}
button{width:42%;max-width:160px;border:0;border-radius:16px;
  font:600 18px system-ui;padding:16px 0;background:#ffd78a;color:#182342}
button+button{background:#c3d3fa;margin-left:8px}
button:before{content:"";display:block;width:30px;height:30px;
  margin:0 auto 9px;border-radius:50%;background:#b34e12}
button+button:before{background:none;box-shadow:inset 11px -4px #32467c}
button:disabled{opacity:.6} #timer{font-variant-numeric:tabular-nums}
</style>
<main>
<small>日月默契 · 这个词让你想到什么？</small>
<h1 id="word">等待开局</h1>
<p id="info" role="status"></p>
<button disabled value="sun">太阳</button>
<button disabled value="moon">月亮</button>
<p id="timer"></p>
</main>
<script>
const find = id => document.getElementById(id)
const buttons = document.querySelectorAll('button')
const names = { sun: '太阳', moon: '月亮' }
const reasons = { timeout: '时间到', depart: '有人退出', end: '房主结束' }
let view
function tick() {
  if (!view) return
  const ms = view.status === 'paused' ? view.remainingMs
    : view.deadline - Date.now() - (view.serverOffsetMs || 0)
  find('timer').textContent = !view.result && ms >= 0
    ? '剩余 ' + Math.ceil(ms / 1000) + ' 秒' : ''
}
setInterval(tick, 250)
window.addEventListener('message', ({ data: v }) => {
  if (v?.kind !== 'snapshot') return
  view = v
  const r = v.result, mine = v.privateState?.choice
  find('word').textContent = v.publicState?.word || '日月默契'
  find('info').textContent = r?.aborted ? reasons[r.reason] || '本局中止'
    : r ? (r.matched ? '默契达成！' : '这次想法不同')
    : v.status === 'paused' ? '已暂停'
    : !v.me ? '已提交 ' + v.publicState.count + ' / 2'
    : mine ? '你选了' + names[mine] + '，等对方选择'
    : v.pending ? '提交中' : '按第一印象选一次'
  for (const b of buttons) {
    b.disabled = v.status !== 'playing' || !v.me || !!mine || v.pending
  }
  tick()
})
for (const b of buttons) b.onclick = () => {
  if (b.disabled) return
  const { matchId, phaseId } = view
  const a = { kind: 'play', matchId, phaseId, type: 'pick',
              params: { choice: b.value } }
  if (window.GameBridge) window.GameBridge.postMessage(JSON.stringify(a))
  else parent.postMessage(a, '*')
}
</script>
</html>
```

### 接收快照并发送动作

| 快照字段 | 页面用法 |
|---|---|
| `kind`、`me`、`pending` | 只处理 `kind === 'snapshot'`。`me` 为本席 ID，仅主持时为空。`pending` 为真时禁用按钮。 |
| `status`、`phase` | `playing` 时允许操作，`paused` 时暂停，`finished` 时显示结算。`phase` 是规则自定的阶段名。 |
| `matchId`、`phaseId` | 每次提交用最新快照中的两个编号。即使阶段名称没变，恢复游戏后编号也可能变化。 |
| `deadline`、`remainingMs`、`serverOffsetMs` | 正常时从截止时间减去校准后的当前时间。暂停时使用剩余毫秒数。倒计时只作显示，由房主判定超时。 |
| `players`、`departedIds` | 前者是带 `playerId`、`nickname`、`seatIndex` 等字段的玩家对象数组，后者为永久退出的 ID 数组。用 `textContent` 显示昵称。 |
| `publicState`、`privateState`、`result` | 分别为公共数据、本席数据、公开结算。字段可能为空。内部事件执行失败时可能只剩空公共对象和 `{aborted:true}`。 |

动作只能有 `kind`、`matchId`、`phaseId`、`type`、`params` 五个键。`kind` 固定为 `play`。`type` 以英文字母开头，可含英文字母、数字和下划线，最多 48 个字符。`params` 是 UTF-8 JSON 不超过 8 KiB 的对象，无参数也传 `{}`。

`params` 顶层禁止 `playerId`、`actorId`、`role`、`seatIndex`、`isHost`、`permissions` 和 `hostId`。需要选择其他玩家时可传 `targetPlayerId`，规则还要验证目标是否合法。操作者始终取 `e.playerId`。

## 6 在签名前自测

### 先验证规则

本地自测可选用 Node.js 24。在含有 `server` 和 `web` 的游戏源码目录执行下列命令。使用 macOS 或 Linux 终端，只运行自己编写或审查过的脚本。每步重新加载规则，把上一步的状态传给下一步。

```sh
node --input-type=commonjs <<'JS'
const assert = require('node:assert/strict')
const fs = require('node:fs')
const vm = require('node:vm')
const src = fs.readFileSync('server/main.js', 'utf8')
const run = event => vm.runInNewContext(
  '"use strict"\n' + src + '\nstep(event)',
  { event: structuredClone(event) }
)
const start = run({ kind: 'start', players: ['a', 'b'],
                    mode: 'player', seed: 0, now: 0 })
assert.equal(start.durationMs, 30000)
const pick = (last, playerId, choice) => run({
  kind: 'play', playerId, type: 'pick', params: { choice },
  state: last.state, phase: last.phase, now: 1000
})
const a = pick(start, 'a', 'sun')
assert.equal(a.nextPhase, false)
assert.equal(a.public.count, 1)
assert.equal(a.private.a.choice, 'sun')
assert.equal(a.private.b.choice, null)
assert.equal(pick(a, 'a', 'moon').error, 'INVALID_ACTION')
assert.equal(pick(a, 'b', 'star').error, 'INVALID_ACTION')
assert.equal(pick(a, 'b', 'sun').result.matched, true)
assert.equal(pick(a, 'b', 'moon').result.matched, false)
const stop = run({ kind: 'timeout', state: a.state,
                   phase: a.phase, now: 30000 })
assert.equal(stop.result.reason, 'timeout')
console.log('PASS')
JS
```

终端打印 `PASS` 表示上述样例断言通过。修改玩法时同步调整动作和预期值。Node 测试只检查规则，QuickJS 限额、验签、桥接与联网要在 App 中验证。

### 检查离线页面

直接打开 HTML 只会显示“等待开局”。App 在开局后才发送快照。CSS 和脚本应内联，图片或字体可用 `data:`，也可使用内联 SVG。不要依赖 CDN、外部文件、网络请求、父页面 DOM 或浏览器存储。房主游戏区高度为 380 个逻辑像素，玩家端按 340 至 600 CSS 像素自适应。优先在窄屏上放下提示、按钮和计时。

## 7 签名并生成可安装的 ZIP

**先确认谁持有受信密钥。** 目标 App 默认信任内置示例的公钥，还可在构建时通过 `GAME_PUBLIC_KEY` 指定一个发布者公钥。示例私钥未保留。只内置示例公钥的 App 无法安装新作者的包，需要维护者先分发信任新公钥的版本。

### 用仓库工具打包

发布者需要同桌项目源码、Flutter 自带的 Dart 和 OpenSSL。项目验证环境为 Flutter 3.47.7、Dart 3.13.5。下面使用 macOS 或 Linux 终端，在同时含 `pubspec.yaml`、`apps` 和 `tool` 的仓库根目录执行。源码在别处时把 `GAME_DIR` 换成实际目录。

```sh
flutter pub get
GAME_DIR="games/sun_moon"
SEED="$HOME/.tongzhuo/publisher.seed"
OUT="$HOME/sun_moon-1.0.0.zip"
```

首次创建测试密钥时，用以下命令生成 Base64 编码的 32 字节 Ed25519 种子。已有密钥时跳过这一步，将 `SEED` 指向原种子文件。妥善备份这个文件，切勿提交、发送给作者或放入 ZIP。

```sh
(umask 077; mkdir -p "$HOME/.tongzhuo" &&
  { test -e "$SEED" || openssl rand -base64 32 > "$SEED"; })
```

在同一终端签名并检查压缩包。成功时工具输出游戏 ID、版本及 `GAME_PUBLIC_KEY=…`。可以提供公钥给构建者。任何源文件修改后都需要重新打包。

```sh
dart run tool/package_game.dart "$GAME_DIR" "$SEED" "$OUT"
unzip -l "$OUT"
```

| ZIP 里的完整路径 | 解压后上限或长度 |
|---|---|
| `manifest.json` | 16 KiB |
| `server/main.js` | 256 KiB |
| `web/index.html` | 1 MiB |
| `signature.ed25519` | 工具生成，恰好 64 字节 |

ZIP 最大 2 MiB，仅含上表四项，使用 Store 或 Deflate。不要加外层目录、单独的目录条目、隐藏文件、链接、密码或额外素材。保留工具输出的原始 ZIP 交付房主。

### 首次调试自己的公钥

已有受信构建可跳到第 8 节。自行构建时按[项目运行说明](../README.md)准备 Android 或 iOS 环境。在仓库根目录执行下列命令，替换设备 ID 和等号后的公钥值，保留 Base64 末尾的 `=`。

```sh
cd apps/host_app
flutter devices
flutter run -d 设备ID --dart-define="GAME_PUBLIC_KEY=公钥值"
```

这是构建参数。首次配置或变更公钥要完整停止并重新运行 App。以后用同一受信密钥签新游戏和新版本，可直接导入，无需改动房主代码或重建玩家网页。

## 8 导入游戏并完成第一局

### 房主安装

关房后点「游戏详情、内容与历史」→「安装游戏包」。任选一种方式。

| 安装方式 | 操作及要求 |
|---|---|
| 导入 ZIP | 把生成的 ZIP 原样传到房主手机，保存到系统文件管理器。点「导入 ZIP」并选中它。不要解压，也不要点题库的「导入 JSON」。 |
| 通过链接安装 | 将签名 ZIP 放在自己有权使用的 HTTPS 文件服务上。点「通过链接安装」，粘贴直链，再点「下载并校验」。地址不能含用户信息或 `#` 片段。服务器须直接以 HTTP 200 返回 ZIP，不能跳转或返回预览页。连接超时 8 秒，总时限 30 秒。 |

核对名称、版本、作者、人数和玩法，点「确认」。安装成功后，首页会自动选中「日月默契」。签名验证来源，发布者仍须检查脚本、隐私与素材授权。

### 两部手机开一局

1. 两台手机连到能互访的可信 Wi-Fi 或热点。允许本地网络访问，房主保持 App 在前台。
2. 房主选「参与游戏」，把「席位上限」调成 2，点「创建房间」。另一人扫码用浏览器打开，选头像、填昵称并加入。
3. 两人点「准备」，房主点「开始游戏」。两端应显示相同的词和约 30 秒倒计时。
4. 甲选太阳，看到“你选了太阳，等对方选择”，按钮禁用。乙仍可选，计时不重置。乙也选太阳，两端都应显示“默契达成！”。
5. 房主点「返回大厅」。两人重新准备再开局，选不同选项，确认显示“这次想法不同”。

<p>
  <img src="images/sun_moon/play.png" width="30%" alt="玩家看到山风并选择太阳或月亮">
  <img src="images/sun_moon/submitted.png" width="30%" alt="已选太阳，等待对方选择">
  <img src="images/sun_moon/result.png" width="30%" alt="两人选择相同，默契达成">
</p>

### 换成仅主持

房主不占席，需要另外两名玩家。主持端可看提示词、提交人数和结算，不能替人出手。玩家也可打开房主显示的完整 `http://` 地址和端口，输入二维码下方的 6 位加入凭证。保留开头的 0，房间号只供核对。

## 9 发布前验收和排错

### 用实际准备交付的 ZIP 复测

| 操作 | 预期结果 |
|---|---|
| 检查两台手机及仅主持视图 | 提示词一致。结算前，甲的选择只出现在甲的个人数据中。乙和主持端都收不到甲的选择。 |
| 甲连续点击或重复提交 | 只记录一次。第二次操作不能改答案、增加人数或重置倒计时。 |
| 甲提交后暂停，刷新甲的原标签页，再继续 | 暂停期间不能提交。恢复后甲仍已选，乙仍可选，剩余时间接续。 |
| 留一人不答，另开两局分别测试主动退出和房主结束 | 三次依次显示“时间到”“有人退出”“房主结束”。都能返回大厅。 |
| 关房并重启 App，断外网后重建房间 | 游戏仍可选择，玩家可加入并完成整局。房主进程结束后，旧房间无法续局。 |

### 根据现象定位原因

| 现象或提示 | 优先检查 |
|---|---|
| 「签名无效或发布者不受信任」 | 检查打包后文件是否被修改，对照打包输出与目标 App 的公钥。公钥不匹配时请按第 7 节确认发布者或更换测试构建。 |
| 「游戏包损坏」或「游戏清单无效」 | 用 `unzip -l` 对照第 7 节。检查十个字段、字符串版本、整数人数、路径大小写、UTF-8 和各项大小。 |
| 「游戏规则初始化失败」 | 用最少人数、两种模式复现 `start`。检查同步 `step`、四个必填字段、个人数据键和资源限额。开局不能返回结算。 |
| 页面空白或按钮无响应 | 确认内联脚本已监听 `message`。检查 `me`、`pending`、`status` 和动作五个键。房主桥接传字符串，浏览器桥接传对象。 |
| 无法加入或开局 | 检查局域网隔离、本地网络权限和端口。确认恰好两人入座、在线且都已准备，切换房主身份后需重新准备。 |
| 「版本已存在」或「发布者不匹配」 | 用原发布者密钥和同一 `id`，改成未被保留的版本，如 `1.0.1`，再签名导入。新玩法请用新 ID。 |

### 更新和回退

可先给 `words` 加一个提示词，把 `version` 和输出文件名改为新版本，再重新签名。关房后导入新版，资料库保留当前版和一个上一版，可点「切换上一版」后重启核对。最多安装 24 个独立游戏 ID。「卸载游戏包」会删除该游戏的保留版本，匿名历史仍保留。请另存源码与已签名 ZIP，资料库备份不含游戏包。

更多接口细节见 [SDK 1.0 规范](GAME_PACKAGE_SPEC.md)。轮流行动可参考 [击掌接力源码](../games/relay/)，用 `NOT_YOUR_TURN` 拒绝抢先操作。
