# LANtool 开发与协作指南

## 项目入口

LANtool 是 Flutter 局域网应用。每台设备可作为房主运行房间服务，也可作为客户端加入。房间支持独立聊天、按需下载附件、实时通话和棋牌桌游。先入房，再由房主邀请成员入座。

- 面向用户的长期项目说明，包含下载、安装、使用及排障。 [README.md](README.md)
- 游戏的当前人数、流程、出牌和计分说明。 [规则目录](docs/game-rules/README.md)
- Dart SDK 约束、依赖、版本号和应用资源声明。 [pubspec.yaml](pubspec.yaml)
- 提交后的多平台打包、验证和版本发布。 [package.yml](.github/workflows/package.yml)
- 素材的上游项目、授权和映射。 [ATTRIBUTION.txt](assets/music/ATTRIBUTION.txt)

## 代码地图

| 要做的事 | 入口 |
| --- | --- |
| 找应用启动、生命周期、创建或加入房间、横屏和音乐协调 | [lib/main.dart](lib/main.dart)、[lib/ui/shell.dart](lib/ui/shell.dart) |
| 找首页、选局、邀请、入座、准备和开局 | [home.dart](lib/ui/home.dart)、[lobby.dart](lib/ui/lobby.dart)、[game_picker.dart](lib/ui/game_picker.dart)、[invitation.dart](lib/ui/invitation.dart) |
| 改玩法名称、分类、人数或规则文件映射 | [lib/game/mode.dart](lib/game/mode.dart) |
| 改房间握手、座位、重连、操作校验、累计分或状态分发 | [server.dart](lib/room/server.dart)、[client.dart](lib/room/client.dart)、[view.dart](lib/room/view.dart) |
| 改附近房间、地址和邀请格式，或查协议版本 | [discovery.dart](lib/room/discovery.dart)、[invite.dart](lib/room/invite.dart) |
| 改文字、文件、视频附件、语音消息 | [message.dart](lib/room/message.dart)、[attachments.dart](lib/room/attachments.dart)、[room_chat.dart](lib/ui/room_chat.dart) |
| 改实时语音、视频、信令联动 | [call.dart](lib/room/call.dart)、[call_panel.dart](lib/ui/call_panel.dart) |
| 改牌桌通用操作、结算、动画、声音和规则窗口 | [table.dart](lib/ui/table.dart)、[table_effects.dart](lib/ui/table_effects.dart)、[background_music.dart](lib/ui/background_music.dart)、[rules.dart](lib/ui/rules.dart) |
| 改原生工具链、权限或出包 | [Android](android/)、[iOS](ios/)、[Linux](linux/)、[macOS](macos/)、[Windows](windows/) |

## 规则引擎

| 游戏 | 房主执行规则的代码 | 回归用例 |
| --- | --- | --- |
| 斗地主 | [round.dart](lib/game/round.dart)、[cards.dart](lib/game/cards.dart) | [game_test.dart](test/game_test.dart) |
| 跑得快 | [fast.dart](lib/game/fast.dart) | [fast_test.dart](test/fast_test.dart) |
| 争上游、双扣、掼蛋、板子炮 | [climbing.dart](lib/game/climbing.dart) | [climbing_test.dart](test/climbing_test.dart) |
| 炸金花、德州扑克、21 点、牛牛、三公 | [comparison.dart](lib/game/comparison.dart) | [comparison_test.dart](test/comparison_test.dart) |
| 四川麻将、广东麻将 | [mahjong.dart](lib/game/mahjong.dart)、[mahjong_view.dart](lib/game/mahjong_view.dart) | [mahjong_test.dart](test/mahjong_test.dart) |
| 五子棋、中国象棋、围棋 | [board.dart](lib/game/board.dart) | [board_test.dart](test/board_test.dart) |
| 三国杀标准身份场 | [sanguosha.dart](lib/game/sanguosha.dart) | [sanguosha_test.dart](test/sanguosha_test.dart) |

房主的 `RoomServer` 校验操作，再交给对应的 `GameRound`。收到操作的客户端使用下发的 `RoomView` 渲染牌桌。专用交互数据由引擎的 `viewFor(seat)` 按视角产生。改牌型、操作可用性或结算时，从引擎和服务端查起，再同步界面。 [GameRound 接口](lib/game/game_round.dart)

新玩法或规则变更要核对目录的 `GameMode`、服务端开局路由、规则引擎、座位快照、牌桌 UI 和联机开局。牌桌用 `GameMode.ruleFile` 加载 `docs/game-rules/<文件名>.md`。游戏改名时一起更新规则文件、索引和资源说明。玩法 ID 通过 `GameMode.name` 传输，改显示名时可以保留原 ID。

当前规则中，`banzi` 是三人板子炮，去黑桃 3 后每人 17 张，按上中下游排名。 `banziFour` 是四人 13 张。 `mahjongThree` 和 `mahjongFour` 都直接从 `selectSuit` 开始，三人只自摸且血战继续至两家胡牌或流局，四人按血战到底处理。 [板子炮](docs/game-rules/板子炮.md) · [四川麻将](docs/game-rules/四川麻将.md)

## 房间数据流

1. 房主在本机开启 IPv4 服务并用本机客户端进入。其他设备可经 mDNS 的 `_lantool._tcp` 找房，也可以从地址、二维码或游戏邀请链接进入。邀请链接形如 `lantool://192.168.1.8:49160/ABCDEFGH?game=1`。
2. WebSocket 路径为 `/room`。客户端发送 `hello`，服务端核对协议版本和房间号，再通过 `welcome` 返回本成员的快照和重连凭据，客户端以 `confirm` 确认。
3. 成员 ID 与牌桌座位是两个概念。房主发 `propose` 选择玩法和人数，成员用 `joinGame` 接受对应邀请。所有座位在线且准备好以后由房主发 `start`。房间里的其他成员仍可读写聊天。
4. 房主执行发牌和判定，按成员发送 `state`。客户端发送动作时携带递增的 `seq` 和当前 `turnVersion`。服务端检查身份、序号、回合及动作合法性，再以各成员视角广播。其他玩家的手牌、暗杠和隐藏身份须按各游戏允许公开的时机发出。
5. 文本和附件元数据走 WebSocket，附件内容走同一端口的 HTTP `/attachments`，以房间成员凭据认证。房主暂存附件，接收方点播放或保存才请求内容。实时通话的信令走房间连接，媒体由局域网 WebRTC 对等传输。
6. 客户端用座位凭据重连。必要玩家断开时牌局暂停，恢复后继续。服务端在终局更新房间累计分，房主随后可重置本局。关闭房间释放连接及临时附件。

出现联机问题时先核对房间协议版本、房间地址、邀请编号、成员与座位映射，随后检查命令的 `seq`、`turnVersion` 和对应规则引擎。若改动让新旧快照或动作不再兼容，同步更新握手和发现使用的协议版本，并在版本发布说明中注明联机兼容性。 [invite.dart](lib/room/invite.dart)

## 修改与验收

- 默认用中文沟通，先查看工作区、现有代码和规则。保留相关的用户改动，复杂任务先明确方案和验证方式，按已确认的目标自行推进。
- 优先复用规则引擎和房间流程。规则测试用确定的牌序或输入覆盖发牌、非法操作、终局和续局。界面改动额外检查小屏横屏的操作与布局。
- 规则、协议和状态同步改动要从普通房间的「创建 → 邀请 → 入座 → 开局」路径验证。固定玩法的测试房可用于定位问题，普通房间用例负责验证真实入口。 [free_room_test.dart](test/free_room_test.dart) · [room_test.dart](test/room_test.dart)
- 附件或通话改动要核对真实连接上的授权、按需下载、断开和重新加入。同房局内聊天复用房间聊天。 [room_chat_test.dart](test/room_chat_test.dart) · [free_room_test.dart](test/free_room_test.dart)
- 运行静态检查、相关测试和全量测试。涉及平台能力时，说明测试的平台、版本和实际验证的操作。操作系统构建、自动化测试、双端真机体验分别记录。
- 提交前用 `git diff --check` 和 `git status --short` 审查范围。源码、规则和必要资源进入版本库。`dist/`、`build/`、本地验收资料及签名凭据放在版本库外。

```bash
flutter pub get --enforce-lockfile
dart analyze lib test
flutter test test/climbing_test.dart test/mahjong_test.dart test/free_room_test.dart test/room_test.dart test/ui_test.dart
flutter test
git diff --check
```

设备和平台构建命令见使用说明。房间自动发现、摄像头、麦克风等依赖系统权限的流程还需要在目标设备上实际验证。 [构建与排障](README.md)

## 自动打包与版本发布

- 推送 `main` 或手动运行工作流时，先检查依赖锁文件、静态分析和测试，再并行构建五个平台。到运行详情的 **Artifacts** 下载产物。
- 发布版本时更新 `pubspec.yaml` 的版本和构建号，推送 `v<版本号>` 标签。标签须与 `+` 前的版本一致。五个平台通过后，工作流自动创建 Release 并附上产物。版本变更和兼容性说明写在该 Release。
- Android CI 使用 `ANDROID_KEYSTORE_BASE64` 和 `ANDROID_KEYSTORE_PASSWORD` 两个仓库机密。密钥别名为 `lantool`，证书需沿用才能覆盖升级。本机有 `android/key.properties` 时用其 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`，默认采用调试签名。
- macOS 工作流生成临时签名的通用 DMG。iOS/iPadOS 工作流生成未签名 Xcode 归档，真机分发使用在 Xcode 配好 Apple 签名后导出的 IPA。
