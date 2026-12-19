# LANtool · 好友牌桌

LANtool 0.3.0 是手机、平板和电脑共用的局域网房间。每台设备都能开房或加入。房间支持聊天、附件、通话和 17 款棋牌桌游。联机无需账号，牌桌音乐随应用安装。

## 安装

| 平台 | 安装方式 |
| --- | --- |
| Windows x64 | 解压整个 ZIP，双击目录里的 `LANtool/lantool.exe`。[下载 ZIP](dist/LANtool-0.3.0-Windows-x64.zip) |
| Android | 在手机或平板上打开 APK。系统提示时，允许打开 APK 的应用安装软件。本地试用包沿用调试签名。[下载 APK](dist/LANtool-0.3.0-Android.apk) |
| Linux x64 | 解压后，在 `LANtool` 目录运行 `./lantool`。[下载 tar.gz](dist/LANtool-0.3.0-Linux-x64.tar.gz) |
| iOS/iPadOS、macOS | 源码包含工程和权限配置，待在 macOS 上构建、签名和验收。 |

Ubuntu 24.04 可用以下命令安装运行依赖。Avahi 用于发现附近房间，PulseAudio 工具与 FFmpeg 用于录制语音消息。

```bash
sudo apt install libgtk-3-0t64 libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 gstreamer1.0-plugins-base gstreamer1.0-plugins-good avahi-daemon pulseaudio-utils ffmpeg
```

## 开房和开局

1. 各设备连到同一 Wi-Fi 或有线局域网，统一使用 **LANtool 0.3.0**。房主点 **创建房间**。其他人从 **附近房间** 加入，也可以扫描 **邀请好友** 的二维码或填写 `IP:端口`。一间房最多 10 人。
2. 进房即可聊天。要开局，房主点右上角的手柄图标，按 **类别 → 游戏 → 玩法和人数** 选择。点 **发送游戏邀请**，房间聊天里会出现邀请卡片。
3. 玩家点 **接受邀请** 入座。邀请链接也可从卡片复制，粘贴到首页的 **房间地址** 加入。席位齐了，房主点 **开始游戏**。其余成员可以留在房间聊天。
4. 手机进牌桌时会请求横屏和全屏。牌桌右上角可打开房间聊天、通话、游戏规则和全屏。结算后由房主返回房间或再开一局。

如设备互相找不到，可改用房主地址。访客 Wi-Fi 可能隔离设备，桌面防火墙提示时允许 LANtool 在专用网络接收连接。WSL 环境也可直接用 Windows 客户端开房。房主退出后房间结束，未保存的聊天附件随房清理。

## 消息、附件和通话

| 功能 | 操作 |
| --- | --- |
| 文字 | 在房间输入并发送。牌桌内打开 **房间聊天**，可接着聊同一段记录。 |
| 语音消息 | 点输入框旁的 **＋ → 录制语音**，授权麦克风后录制，最长 60 秒。接收方点播放试听。 |
| 视频与文件 | 点 **＋ → 发送视频／发送文件**。单个附件上限 100 MiB。文件先显示名称和大小，接收方可按需播放或保存。Windows/Linux 的视频交给系统播放器打开。 |
| 实时通话 | 点电话图标，选 **加入语音** 或 **加入视频**。同房最多 6 人通话，可静音、开关摄像头。点 **关闭通话面板** 可返回牌桌继续通话。 |

## 玩法与素材

| 类别 | 游戏 |
| --- | --- |
| 扑克 | 斗地主、跑得快、争上游、双扣、掼蛋、板子、炸金花、德州扑克、21 点、牛牛、三公 |
| 麻将 | 四川麻将、广东麻将 |
| 棋类 | 五子棋、中国象棋、围棋 |
| 桌游 | 三国杀标准身份场 |

17 款游戏共 22 种玩法。跑得快保留三人上中下游、四人对座组队，并加入规则文件中的三人 16 张玩法。川麻提供三人首位自摸、三人自摸血战和四人血战到底。三人板子按每人 13 张、余牌不发处理，上中下游基础分为 +1、0、−1。牌桌的 **游戏规则** 可查看所选玩法细则。 [规则目录](docs/game-rules/README.md)

牌桌使用拟真扑克牌面、麻将牌、木纹棋盘和三国杀客户端牌图。内置洗牌、发牌、出牌、碰杠胡、落子、吃子等 10 种操作音效，以及 9 首背景音乐。五首取自游戏客户端，四首按玩法选配。四川麻将和广东麻将本版共用威海麻将客户端的曲目。各平台的曲目使用频次尚未核实。 [素材来源](assets/music/ATTRIBUTION.txt)

## 验收与构建

静态检查通过，127 项自动化测试全部通过，覆盖全部 22 种玩法的联机开局。Android 15 模拟器和 Linux 已验证文字、视频预览与保存、Android 向 Linux 的实时画面和五子棋落子。两个 Linux 发布版已验证局内双向聊天与实时语音，以及棋桌音乐和落子音效。Windows x64 包已验证启动与原生组件加载，聊天室和媒体设备待在 Windows 交互环境验证。iOS、iPadOS 和 macOS 待构建与验收。 [验收记录](dist/LANtool-0.3.0-验收/README.md)

项目使用 Flutter 3.44.5 和 Dart 3.12.2。在 Linux 构建前安装 GTK 3 和 GStreamer 开发库，在 Windows 使用带桌面 C++ 组件的 Visual Studio，在 macOS 使用 Xcode。

```bash
flutter pub get
dart analyze lib test
flutter test
```

按本机系统选择构建命令。

```bash
flutter build apk --release
flutter build linux --release
flutter build windows --release
flutter build macos --release
flutter build ios --release
```
