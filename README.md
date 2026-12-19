# LANtool · 局域网斗地主

LANtool 0.1.0 是三人局域网斗地主。每台安装 LANtool 的设备都可以开房或加入，牌局由房主设备运行。同一网络里可以混用手机、平板和电脑。游戏无需账号或互联网连接。

## 开一桌

1. 三台设备连到同一个 Wi-Fi 或有线局域网，并打开同版本的 LANtool。
2. 一人点 **创建房间**。其他人点 **附近房间** 中的对应房间，也可以扫描房主 **邀请好友** 中的二维码，或输入画面上的 `IP:端口`。
3. 两位访客点 **准备**，房主点 **开始发牌**。牌局结束后，房主可以点 **再来一局**。

找不到房间时可先用地址加入。如果邀请页列出多个地址，选择与其他玩家处在同一局域网的地址。扫码时允许相机访问。访客网络常会隔离设备，即使设备显示同一个 Wi-Fi 名称，也会导致直连失败。桌面防火墙弹出提示时，允许 LANtool 在专用网络接收连接。

手机房主建议保持应用在前台。短暂切后台或断线会暂停牌局，返回后自动尝试恢复。房主退出进程后，本局随房间结束。设备换网导致地址变化时，可以由房主回到首页重新开房。

## 安装与验证范围

| 平台 | 安装方式与本轮验证 |
| --- | --- |
| Windows x64 | 解压整个 ZIP，双击 `LANtool/lantool.exe`。已在 Windows 11 验证启动、开房和加入 Linux 房间。 [下载 ZIP](dist/LANtool-0.1.0-Windows-x64.zip) |
| Android | 在手机或平板上打开 APK 安装。APK 使用测试签名。已在 Android 15 模拟器验证安装、地址加入、扫码和短暂切后台后恢复。 [下载 APK](dist/LANtool-0.1.0-Android.apk) |
| Linux x64 | 解压后，在 `LANtool` 目录里运行 `./lantool`。已在 Ubuntu 24.04 x64 验证启动、开房和附近房间发现。该功能依赖系统运行 Avahi。 [下载 tar.gz](dist/LANtool-0.1.0-Linux-x64.tar.gz) |
| iOS/iPadOS、macOS | 已配置原生工程和局域网权限，待在 macOS 上用 Xcode 构建、签名及真机验证。 |

Windows 11、Ubuntu 24.04 和 Android 15 模拟器已使用上述发布包同桌入座、叫分和进入出牌阶段。13 项自动化测试全部通过，其中三客户端联机测试覆盖整局、断线重连、结算和重开。

使用 WSL 运行 Linux 包时，WSL 网络配置会影响实体手机能否连接。测试实体设备时要确认其可以访问房主显示的地址。

## 源码与构建

使用 Flutter 3.44.5（Dart 3.12.2）。

```bash
flutter pub get
flutter analyze
flutter test
```

按当前系统选择构建命令。

```bash
flutter build apk --release
flutter build linux --release
flutter build windows --release
flutter build macos --release
flutter build ios --release
```

- `lib/game/` 实现牌型以及叫分、出牌和结算规则。
- `lib/room/` 实现局域网发现、房主、入房协议及断线恢复。
- `lib/ui/` 提供大厅和自适应牌桌。

当前规则、网络行为和验收范围见 [首版设计](docs/superpowers/specs/2026-12-19-lantool-v1-design.md)。首版面向互相信任的局域网设备，牌局流量使用本地 WebSocket。
