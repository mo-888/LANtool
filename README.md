# LANtool · 好友牌桌

LANtool 是手机、平板和电脑共用的局域网房间。安装同一个应用即可开房或加入，不需要注册账号，也不需要另装服务器。进房可以聊天、传文件和通话，也可以邀请好友玩 17 款棋牌桌游。

**当前源码版本为 0.3.1，房间协议为 v4。** 联机前请让同一房间的设备都升级到 0.3.1。旧版 0.3.0 安装包使用协议 v3。

## 安装与启动

| 平台 | 使用方式 |
| --- | --- |
| Android 手机、平板 | 打开 0.3.1 APK，按系统提示允许安装。源码构建的试用包使用本机调试签名，在同一台构建机上打包可沿用该签名。 |
| Windows x64 | 解压发布包的整个目录，双击 `lantool.exe`。有开发环境时可按下方命令从源码构建。 |
| Linux x64 | 解压发布包后在应用目录运行 `./lantool`，保留同目录下的 `data/` 和 `lib/`。 |
| iOS、iPadOS、macOS | 仓库包含工程和局域网、麦克风、摄像头权限配置。需要在 macOS 上构建，Apple 设备的安装和真机验收待完成。 |

本地安装包放在 `dist/`，GitHub 仓库提供源码。只有旧版安装包时，请按下方构建步骤生成 0.3.1。Ubuntu 24.04 可用以下命令安装运行依赖，Avahi 用于发现附近房间，PulseAudio 工具与 FFmpeg 用于语音消息。

```bash
sudo apt install libgtk-3-0t64 libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 \
  gstreamer1.0-plugins-base gstreamer1.0-plugins-good avahi-daemon pulseaudio-utils ffmpeg
```

## 开房与开局

1. 所有设备连接同一 Wi-Fi 或有线局域网。打开 LANtool、输入昵称，其中一人点 **创建房间**。每房最多 10 人。
2. 房主点 **邀请好友**，分享二维码或本机房间地址。其他人可以从首页的 **附近房间** 加入，手机也可扫描二维码。手动加入时，在 **房间地址** 填写房主显示的 `IP:端口`。
3. 进房即可聊天。要开局，房主点手柄图标，依次选择 **类别 → 游戏 → 玩法和人数**，再点 **发送游戏邀请**。
4. 玩家点房间里的邀请卡片入座。也可复制游戏链接，粘贴到 LANtool 首页的 **房间地址**，加入对应房间和邀请。席位到齐后，房主点 **开始游戏**。其他成员可留在房间聊天。
5. 手机进入牌桌时会请求横屏全屏。牌桌顶部可查规则、开关音乐、进入全屏，以及打开同一个房间的聊天和通话。结算后由房主开启下一局，其他玩家准备后即可再开。

房主离开时，房间结束。游戏进度、积分和聊天跟随当前房间，已保存到设备的文件可以在房间结束后打开。

## 聊天、附件与通话

| 功能 | 操作 |
| --- | --- |
| 文字 | 在房间输入并发送。牌桌内打开 **房间聊天** 可继续同一段对话。 |
| 语音消息 | 点 **＋ → 录制语音**，允许麦克风权限，最长 60 秒。接收方点播放试听。 |
| 视频与文件 | 点 **＋ → 发送视频／发送文件**，单个附件最多 100 MiB。收到时先看到名称和大小，点播放或保存才下载。Windows 和 Linux 使用系统播放器打开视频。 |
| 实时通话 | 点电话图标，选择 **加入语音** 或 **加入视频**。同房最多 6 人通话，可静音、切换摄像头。关闭通话面板后可以继续通话和打牌。 |

## 游戏目录

| 类别 | 游戏 |
| --- | --- |
| 扑克 | 斗地主、跑得快、争上游、双扣、掼蛋、板子炮、炸金花、德州扑克、21 点、牛牛、三公 |
| 麻将 | 四川麻将、广东麻将 |
| 棋类 | 五子棋、中国象棋、围棋 |
| 桌游 | 三国杀标准身份场 |

共 17 款游戏、21 种玩法。各款游戏的人数、出牌规则和计分可在选择玩法时查看，也可以直接阅读仓库规则文件。 [完整规则目录](docs/game-rules/README.md)

- **板子炮**的三人局去掉大小王和黑桃 3，发完 51 张，每人 17 张。先出完的是上游，其余两人继续打出中游和下游，续局由上一局下游首出。四人局每人 13 张，可包牌、反包或叫牌找搭档。 [板子炮规则](docs/game-rules/板子炮.md)
- **四川麻将**有三人自摸血战和四人血战到底。两种玩法都发牌后直接定缺，取消换三张。三人局只能自摸，通常两家胡牌时结束。四人局还可点炮、抢补杠胡，通常三家胡牌时结束。牌墙用尽时按流局规则结算。 [四川麻将规则](docs/game-rules/四川麻将.md)

牌桌有洗牌、发牌、出牌、碰杠胡和落子等动画或音效，随应用安装 9 首离线背景音乐。 [素材来源与授权说明](assets/music/ATTRIBUTION.txt)

## 常见问题

| 现象 | 处理方法 |
| --- | --- |
| 附近房间列表为空 | 先用房主的 `IP:端口` 加入。检查双方版本、局域网权限，以及 Linux 的 Avahi 服务。 |
| 输入地址仍无法加入 | 确认地址是房主当前房间显示的地址。访客 Wi-Fi 可能隔离设备，桌面防火墙可允许 LANtool 通过专用网络。Windows 上的 WSL 若无法让其他设备访问，可用 Windows 客户端开房。 |
| 发不了游戏邀请或开始按钮变灰 | 邀请所需人数须在线。到齐后由每位玩家入座并准备，再由房主开始。 |
| 对局暂停 | 房主或还需行动的玩家断线时，牌局暂停。尽快回到 LANtool 等待重连。若有人离开，由房主返回大厅重新准备。 |
| 没有声音或画面 | 检查系统的麦克风、摄像头权限和输入输出设备。录制语音消息前先退出实时通话。Linux 还可检查上面的运行依赖。 |

## 从源码运行与构建

项目以 Flutter 3.44.5 和 Dart 3.12.2 验证。使用有仓库权限的 GitHub 账号克隆源码，在所选平台安装对应工具链，再在仓库根目录安装依赖和运行测试。

```bash
git clone https://github.com/mo-888/LANtool.git
cd LANtool
flutter doctor -v
flutter pub get
dart analyze lib test
flutter test
```

| 目标 | 工具链与运行方式 |
| --- | --- |
| Android | JDK 17、Android SDK。通过 `flutter devices` 查设备，执行 `flutter run -d 设备ID`。 |
| Linux | Clang、CMake、Ninja、pkg-config、GTK 3 和 GStreamer 开发库。执行 `flutter run -d linux`。 |
| Windows | 在 Windows 原生环境安装 Visual Studio 的「使用 C++ 的桌面开发」组件、Windows SDK。执行 `flutter run -d windows`。 |
| macOS、iOS | 在 macOS 安装 Xcode。iOS/iPadOS 真机需要配置开发团队和应用签名。 |

在 Ubuntu 24.04 可以安装以下 Linux 构建依赖。

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev \
  libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev
```

按目标平台选一条打包命令。桌面版需分发整个构建输出目录。

| 目标 | 构建命令 | 常用输出位置 |
| --- | --- | --- |
| Android | `flutter build apk --release` | `build/app/outputs/flutter-apk/app-release.apk` |
| Linux x64 | `flutter build linux --release` | `build/linux/x64/release/bundle/` |
| Windows x64 | `flutter build windows --release` | `build/windows/x64/runner/Release/` |
| macOS | `flutter build macos --release` | `build/macos/Build/Products/Release/` |
| iOS、iPadOS | 配置签名后执行 `flutter build ipa --release` | `build/ios/ipa/` |

自动化回归覆盖规则引擎、牌桌布局，以及 21 种玩法通过本机 WebSocket 进入房间、发邀请和开局。0.3.0 曾验证 Android 模拟器与 Linux 双端对局、文字和附件，Linux 双端实时语音，以及 Windows x64 启动。平台测试结果应与构建版本一起记录。

开发和维护从应用入口、玩法目录、房间协议和测试索引开始。 [维护与协作指南](AGENTS.md)
