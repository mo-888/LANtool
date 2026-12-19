# LANtool · 好友牌桌

LANtool 0.2.0 是手机、平板和电脑共用的局域网牌桌。每台设备都能开房或加入，牌局由房主设备运行。联机无需账号，内置音乐可离线播放。

## 安装

| 平台 | 安装方式 |
| --- | --- |
| Windows x64 | 解压整个 ZIP，双击 `LANtool/lantool.exe`。 [下载 ZIP](dist/LANtool-0.2.0-Windows-x64.zip) |
| Android | 在手机或平板上打开试用签名的 APK 安装。如果系统提示，给打开 APK 的文件管理器授予安装权限。 [下载 APK](dist/LANtool-0.2.0-Android.apk) |
| Linux x64 | 解压后，在 `LANtool` 目录运行 `./lantool`。 [下载 tar.gz](dist/LANtool-0.2.0-Linux-x64.tar.gz) |
| iOS/iPadOS、macOS | 已更新原生工程，待在 macOS 上用 Xcode 构建、签名和验收。 |

Linux 运行版需要 GTK 3、GStreamer 基础库和 MP3 播放插件。Ubuntu 24.04 缺少这些组件时可运行以下命令。Avahi 用于发现附近房间，手动输入地址也能加入。

```bash
sudo apt install libgtk-3-0t64 libgstreamer1.0-0 libgstreamer-plugins-base1.0-0 gstreamer1.0-plugins-base gstreamer1.0-plugins-good avahi-daemon
```

## 开一桌

1. 所有人连到同一个 Wi-Fi 或有线局域网，并使用 **LANtool 0.2.0**。
2. 一人点 **创建房间**，选择玩法。其他人从 **附近房间** 加入，也可以扫描房主 **邀请好友** 里的二维码，或输入画面上的 `IP:端口`。
3. 访客点 **准备**，房主开始。结算后，房主点 **再来一局**，大家可以再次准备。

如使用访客 Wi-Fi，路由器可能隔离设备。桌面防火墙弹出提示时，允许 LANtool 在专用网络接收连接。扫码需要相机权限。WSL 用户可优先让 Windows 客户端开房，实体设备通常能直接连接 Windows 的局域网地址。

房主切后台或仍在出牌的玩家掉线时，房间会暂停并尝试重连。房主退出应用后，房间结束。手机牌局默认请求横屏和全屏，系统允许时自动切换。牌桌右上角可以切换全屏和音乐，离开牌桌后停止播放。

## 验收记录

0.2.0 已在 Windows 11、Ubuntu 24.04（WSL）和 Android 15 模拟器上同桌入座、准备并发牌。Android 与 Linux 完成了四人川麻的定缺和首手出牌同步。Windows 和 Linux 验证了全屏切换，Android 模拟器验证了横屏沉浸模式。静态检查和 28 项自动化测试通过，覆盖规则、断线恢复和小屏操作。

## 玩法

| 游戏 | 本版规则 |
| --- | --- |
| 斗地主 · 三人 | 轮流叫分，地主先出。炸弹、王炸、春天或反春翻倍。 |
| 跑得快 · 三人 | 每人 16 张。前两人出完后按上游、中游、下游分别计 +2、0、−2 分。 |
| 跑得快 · 四人 | 每人 13 张，对座组队。一队两人出完后，按败队剩牌总数计分，败队两人都没跑掉时翻倍。 |
| 川麻 · 三人 | 使用万、筒、条，开局定缺，可碰和杠。首位自摸者获胜，牌墙用完仍无人自摸则流局。 |
| 川麻 · 四人 | 血战到底。可以自摸、点炮、一炮多响和抢补杠。胡牌退场，其余玩家继续，直到三人胡牌或牌墙用尽。 |

在准备大厅点 **规则**，或在牌桌右上角点 **游戏规则**，可查看牌型、杠分和流局结算细则。斗地主使用 *Marty Gots a Plan*，跑得快使用 *Carefree*，川麻使用 *Bossa Antigua*。三首曲目均由 Kevin MacLeod 创作，采用 CC BY 4.0 授权。 [音乐出处与授权](assets/music/ATTRIBUTION.txt)

## 源码与构建

使用 Flutter 3.44.5（Dart 3.12.2）。在 Linux 构建前安装 GTK 3 和 GStreamer 开发库，在 Windows 使用带 C++ 桌面开发组件的 Visual Studio，在 macOS 使用 Xcode。

```bash
flutter pub get
flutter analyze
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

`lib/game/` 实现三款游戏的规则，`lib/room/` 处理房主裁决、局域网发现和断线恢复，`lib/ui/` 提供大厅和牌桌。游戏面向互相信任的局域网设备，牌局流量通过本地 WebSocket 传输。
