# LANtool · 好友牌桌

LANtool 是供手机、平板和电脑在同一局域网内使用的棋牌和通信工具。每台设备都可以创建房间或加入好友的房间，无需注册账号或部署专用服务器。应用支持 Android、Windows、Linux、macOS，以及通过 Apple 签名安装的 iPhone 和 iPad 版本。

- **房间**支持附近发现、地址或二维码加入，每房最多 10 人。进房后可以直接聊天，也可以邀请成员入座打牌。
- **棋牌**按扑克、麻将、棋类和桌游分类。部分游戏提供多种人数和玩法，牌桌内可查规则、开关音乐、打开房间聊天。手机进入牌桌时会请求横屏全屏。
- **通信**支持文字、语音消息、视频和文件，附件由接收方选择播放或保存。同房成员也可实时语音和视频通话。

## 下载与安装

登录有仓库访问权限的 GitHub 账号。版本发布包在 Releases，日常开发包在 Actions。进入对应构建，在 **Artifacts** 下载所需平台的文件。联机请让同一房间里的设备使用同一版本，优先从同一个构建下载。 [Releases](https://github.com/mo-888/LANtool/releases) · [Actions 自动构建](https://github.com/mo-888/LANtool/actions/workflows/package.yml)

| 平台 | 构建产物 | 安装方式 |
| --- | --- | --- |
| Android 手机、平板 | APK | 打开 APK，按系统提示允许安装。首次从本机调试签名的旧包切换到 GitHub 签名包时，可能需要卸载旧包，先另存需要保留的文件。 |
| Windows x64 | ZIP | 解压整个目录，双击 `lantool.exe`。若提示缺少 MSVC 运行库，安装 Microsoft Visual C++ x64 可再发行组件。 |
| Linux x64 | TAR.GZ | 在 Ubuntu 24.04 或兼容环境解压，进入应用目录运行 `./lantool`，保留同目录的 `data/` 和 `lib/`。 |
| macOS（Apple 芯片、Intel） | DMG | 打开磁盘映像，将应用拖到「应用程序」。个人测试包使用临时签名，首次打开若被系统拦截，可在「系统设置 → 隐私与安全性」允许打开来自此仓库的应用。 |
| iPhone、iPad | 未签名 Xcode 归档（ZIP） | 用 macOS 和 Xcode 为 Apple 设备构建并签名。真机安装需要配置 Apple 开发团队和设备或 TestFlight 分发。 |

Ubuntu 24.04 可安装以下运行依赖。Avahi 用于发现附近房间，PulseAudio 工具和 FFmpeg 用于语音消息。

```bash
sudo apt install libgtk-3-0t64 libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 \
  gstreamer1.0-plugins-base gstreamer1.0-plugins-good avahi-daemon pulseaudio-utils ffmpeg
```

## 创建房间与加入游戏

1. 让设备连接同一 Wi-Fi 或有线局域网。打开 LANtool，输入昵称，由一人点 **创建房间**。
2. 其他成员从 **附近房间** 加入，也可以扫描房主发来的二维码，或在首页的 **房间地址** 填入房主显示的 `IP:端口`。
3. 房主在房间点手柄图标，选择 **类别 → 游戏 → 玩法和人数**，再点 **发送游戏邀请**。
4. 玩家点击邀请卡片入座并准备。房主也可复制游戏链接，受邀者把链接粘贴到首页的 **房间地址** 即可进入对应邀请。席位到齐后，房主点 **开始游戏**，其他成员可以留在房间聊天。
5. 结算后由房主开启下一局。房主离开时房间结束，游戏进度、房间累计分和聊天随房间结束。已保存的附件可从设备上打开。

## 游戏目录

| 类别 | 游戏 |
| --- | --- |
| 扑克 | 斗地主、跑得快、争上游、双扣、掼蛋、板子炮、炸金花、德州扑克、21 点、牛牛、三公 |
| 麻将 | 四川麻将、广东麻将 |
| 棋类 | 五子棋、中国象棋、围棋 |
| 桌游 | 三国杀标准身份场 |

每款游戏的人数、玩法和计分见规则目录，也可在选择玩法和牌桌内查看。洗牌、发牌、出牌、碰杠胡和落子等操作配有动画或音效，背景音乐随应用安装，可离线播放。 [游戏规则](docs/game-rules/README.md) · [素材来源与授权](assets/music/ATTRIBUTION.txt)

## 聊天、附件和通话

| 功能 | 操作 |
| --- | --- |
| 文字 | 在房间输入并发送。牌桌内打开 **房间聊天** 可继续同一段对话。 |
| 语音消息 | 点 **＋ → 录制语音**，按提示允许麦克风权限。单条最长 60 秒，接收方点播放试听。 |
| 视频和文件 | 点 **＋ → 发送视频／发送文件**。单个附件最多 100 MiB。收到时先看到名称和大小，点播放或保存才下载。Windows 和 Linux 使用系统播放器打开视频。 |
| 实时通话 | 点电话图标，选择 **加入语音** 或 **加入视频**。同房最多 6 人通话，可静音或切换摄像头。关闭通话面板后可以继续通话和打牌。 |

## 常见问题

| 现象 | 处理方法 |
| --- | --- |
| 找不到附近房间 | 使用房主当前显示的 `IP:端口` 加入。检查系统局域网权限。Linux 可检查 Avahi 服务。 |
| 地址正确但无法连接 | 核对设备版本和 Wi-Fi，访客网络可能隔离设备。桌面防火墙可允许 LANtool 访问专用网络。使用 WSL 开房遇到连通问题时，可改用 Windows 客户端开房。 |
| 无法开始游戏 | 核对玩法人数，确认所有席位已入座、在线并准备，再由房主开始。 |
| 牌局暂停 | 需要行动的玩家断线后可重新连接。若有人离开，可由房主返回大厅重新发起邀请。 |
| 没有声音或画面 | 检查麦克风、摄像头权限和系统输入输出设备。录制语音消息前先退出实时通话。Linux 可检查上方的运行依赖。 |

## 开发与构建

使用有仓库权限的账号克隆源码。自动构建使用的 Flutter 版本见工作流，Dart SDK 约束、应用版本、依赖及资源见项目配置。 [打包工作流](.github/workflows/package.yml) · [pubspec.yaml](pubspec.yaml)

```bash
git clone https://github.com/mo-888/LANtool.git
cd LANtool
flutter doctor -v
flutter pub get --enforce-lockfile
dart analyze lib test
flutter test
```

运行时用 `flutter devices` 查设备，再执行 `flutter run -d <设备 ID>`。在对应系统上按下面的命令生成发布构建。

| 目标 | 工具链 | 构建命令与输出 |
| --- | --- | --- |
| Android | JDK 17、Android SDK 和 NDK | `flutter build apk --release`，输出 `build/app/outputs/flutter-apk/app-release.apk`。本地默认用调试签名，配置 `android/key.properties` 后可用自己的签名。 |
| Windows | Visual Studio「使用 C++ 的桌面开发」、Windows SDK | `flutter build windows --release`，分发 `build/windows/x64/runner/Release/` 整个目录。 |
| Linux | Clang、CMake、Ninja、pkg-config、GTK 3 和 GStreamer 开发库 | `flutter build linux --release`，分发 `build/linux/x64/release/bundle/` 整个目录。 |
| macOS | macOS 和 Xcode | `flutter build macos --release`，应用位于 `build/macos/Build/Products/Release/`。 |
| iOS、iPadOS | macOS 和 Xcode | `flutter build ipa --release --no-codesign` 生成 `build/ios/archive/` 下的归档。配置 Apple 签名后可用 `flutter build ipa --release` 导出 IPA。 |

Ubuntu 24.04 构建依赖如下。

```bash
sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev \
  libgstreamer1.0-dev libgstreamer-plugins-base1.0-dev
```

### GitHub 自动打包

推送到 `main` 或在 Actions 手动执行工作流时，先运行静态分析和测试，再构建各平台包并上传到本次运行的 **Artifacts**，保留 7 天。推送和 `pubspec.yaml` 版本匹配的 `v` 前缀标签时，全部平台构建成功后也会把产物发布到 **Releases**。 [自动构建运行记录](https://github.com/mo-888/LANtool/actions/workflows/package.yml)

### 项目入口

应用用 Flutter 和 Dart 开发。每个安装实例可运行房间服务，房主负责规则判定和状态同步，其他设备通过局域网连接。同房文字和附件经房主转发，通话媒体采用局域网 WebRTC。游戏规则、房间协议、源码入口和测试索引见维护指南。 [AGENTS.md](AGENTS.md)
