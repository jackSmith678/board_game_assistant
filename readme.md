# 同桌多人离线桌游平台

房主用 Android 手机或 iPhone 运行 Flutter App，玩家在同一可信局域网内用浏览器加入。游戏以独立的签名 ZIP 交付。平台负责安装和运行，游戏作者通过 SDK 编写规则和界面。

## 开发与交付

| 步骤 | 阅读文档 | 完成标志 |
|---|---|---|
| 1. 运行平台 | [平台开发](docs/platform.md) | 房主 App 可启动，能从本地文件或 HTTPS 直链导入游戏包。 |
| 2. 开发并导出 SDK | [游戏 SDK 开发](docs/game_sdk.md) | 导出含模板、打包工具和自动生成的游戏开发指南的 SDK ZIP。 |
| 3. 制作游戏 | [游戏开发](docs/game.md) | 在独立 SDK 目录中完成规则和界面，发布者签出游戏 ZIP。 |
| 4. 安装并游玩 | [平台导入与联机验收](docs/platform.md#导入游戏并完成一局) | 通过两种入口分别验证安装，玩家扫码加入并完成一局。 |

[开发文档索引](docs/readme.md) · [房主端工程](apps/host_app/) · [自动构建](.github/workflows/foundation.yml)

## 已有游戏包时

打开 App，在首页「我的游戏」中选择「导入 ZIP」打开本地文件，或选择「通过链接安装」粘贴或扫码填入 HTTPS 下载直链，核对后点「下载游戏包」。确认安装后选中游戏并建房。房主保持 App 在前台，玩家扫码加入，全员在线并准备后开局。

首次启动时游戏库为空。可下载[已签名的击掌接力](games/relay-1.0.0.zip)试玩。App 仅接受受信发布者签名的游戏 ZIP。SDK ZIP 供作者解压使用。下载完成后可断开外网，保留设备间的局域网连接。HTTP 和 WebSocket 流量未加密，请勿公开邀请链接、凭证或签名私钥。

## 个人游戏签名

在项目根目录运行以下命令。需要 Python 3 和 Dart，首次使用会生成 `~/.tongzhuo/personal.seed`，后续自动复用。已有发布密钥时加 `--key 密钥文件路径`。请离线备份密钥，勿将其放入游戏包或仓库。

```sh
python3 tool/sign_game.py games/undercover_simple --test
python3 tool/sign_game.py games/undercover_simple-1.0.0.zip -o build/signed_games/my-game.zip
```

只签署自己确认过的源码。ZIP 输入仅取三个源文件，原证书和签名不会复制。输出默认在 `build/signed_games/`，同名文件存在时用 `-o` 指定新文件。加 `--test` 可在游戏名后显示“（测试版）”。

首次使用个人密钥时，把脚本打印的整行 `GAME_PUBLIC_KEY=...` 放在下方引号内重新构建房主端。后续同一密钥签名的包可直接导入。已安装游戏的更新需要沿用原发布者密钥并更换版本号。

```sh
cd apps/host_app
flutter run --dart-define="GAME_PUBLIC_KEY=替换为脚本输出的公钥"
```
