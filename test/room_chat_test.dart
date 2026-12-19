import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// Exercise the file_selector plugin's native boundary with an in-memory picker.
// ignore: depend_on_referenced_packages
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lantool/game/mode.dart';
import 'package:lantool/room/client.dart';
import 'package:lantool/room/message.dart';
import 'package:lantool/room/view.dart';
import 'package:lantool/ui/room_chat.dart';

class _Client extends Fake implements RoomClient {
  @override
  final List<RoomMessage> messages = [];
  final events = StreamController<void>.broadcast();
  @override
  Stream<void> get changes => events.stream;
  @override
  bool connected = true;
  @override
  RoomView view = RoomView(
    roomId: 'ABCDEFGH',
    localSeat: -1,
    localMember: 3,
    seats: [null, null],
    phase: TablePhase.lobby,
    turnVersion: 0,
    hostPaused: false,
    proposal: 7,
  );
  String? sent;
  int? joined;
  List<int> bytes = [];
  MessageKind? kind;
  String? saved;
  Completer<void>? uploadGate;
  @override
  void sendText(String text) {
    sent = text;
  }

  @override
  void joinGame(int proposal) {
    joined = proposal;
  }

  @override
  Future<void> upload(
    Stream<List<int>> contents, {
    required String name,
    required int bytes,
    required MessageKind kind,
  }) async {
    this.kind = kind;
    this.bytes = await contents.expand((b) => b).toList();
    if (uploadGate != null) await uploadGate!.future;
  }

  @override
  Future<void> download(RoomMessage message, File destination) async {
    saved = destination.path;
    destination.writeAsBytesSync([4, 5]);
  }
}

class _Selector extends FileSelectorPlatform {
  _Selector(this.path);
  final String path;
  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => XFile.fromData(
    Uint8List.fromList([1, 2, 3]),
    name: '短片.mp4',
    mimeType: 'video/mp4',
  );
  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async => FileSaveLocation(path);
}

Widget _panel(_Client c, {bool inCall = false, ValueChanged<int>? copy}) =>
    MaterialApp(
      home: Scaffold(
        body: RoomChat(client: c, inCall: inCall, onCopyGame: copy ?? (_) {}),
      ),
    );
RoomMessage item(MessageKind kind, int id, {String? text, int? proposal}) =>
    RoomMessage(
      id: id,
      author: 0,
      name: '房主',
      kind: kind,
      timestamp: DateTime(2026, 12, 19, 9, 23),
      text: text,
      fileName: kind == MessageKind.file ? '样例.bin' : null,
      bytes: kind == MessageKind.file ? 2 : null,
      mode: kind == MessageKind.game ? GameMode.gomoku : null,
      players: 2,
      proposal: proposal,
    );

void main() {
  testWidgets('聊天空状态、发送文本和网络消息刷新，通话时禁止录音', (tester) async {
    final c = _Client();
    addTearDown(c.events.close);
    await tester.pumpWidget(_panel(c, inCall: true));
    expect(find.text('暂无消息'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '  开始  ');
    await tester.tap(find.byTooltip('发送消息'));
    expect(c.sent, '开始');
    c.messages.add(item(MessageKind.text, 1, text: '收到'));
    c.events.add(null);
    await tester.pumpAndSettle();
    expect(find.text('收到'), findsOneWidget);
    expect(find.textContaining('9:23'), findsOneWidget);
    await tester.tap(find.byTooltip('添加附件'));
    await tester.pumpAndSettle();
    final voice = tester.widget<PopupMenuItem<String>>(
      find.ancestor(
        of: find.text('通话中无法录音'),
        matching: find.byType(PopupMenuItem<String>),
      ),
    );
    expect(voice.enabled, isFalse);
  });
  testWidgets('当前邀请可加入复制，旧邀请及已结束回合不可加入', (tester) async {
    final c = _Client();
    addTearDown(c.events.close);
    c.messages.addAll([
      item(MessageKind.game, 1, proposal: 6),
      item(MessageKind.game, 2, proposal: 7),
    ]);
    int? copied;
    await tester.pumpWidget(_panel(c, copy: (n) => copied = n));
    expect(find.text('邀请已结束'), findsOneWidget);
    await tester.tap(find.text('接受邀请'));
    expect(c.joined, 7);
    final button = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == '复制游戏邀请' && w.onPressed != null,
    );
    await tester.tap(button);
    expect(copied, 7);
    c.view = RoomView(
      roomId: 'ABCDEFGH',
      localSeat: -1,
      localMember: 3,
      seats: [null, null],
      phase: TablePhase.finished,
      turnVersion: 2,
      hostPaused: false,
      proposal: 7,
    );
    c.events.add(null);
    await tester.pumpAndSettle();
    expect(find.text('邀请已结束'), findsNWidgets(2));
    expect(button, findsNothing);
  });
  testWidgets('视频选择保留原始字节，传输时限制重复操作，关闭聊天再上传结束', (tester) async {
    final c = _Client()..uploadGate = Completer<void>();
    addTearDown(c.events.close);
    final previous = FileSelectorPlatform.instance;
    FileSelectorPlatform.instance = _Selector('');
    addTearDown(() => FileSelectorPlatform.instance = previous);
    await tester.pumpWidget(_panel(c));
    await tester.tap(find.byTooltip('添加附件'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('发送视频'));
    await tester.pumpAndSettle();
    expect(c.kind, MessageKind.video);
    expect(c.bytes, [1, 2, 3]);
    expect(
      tester
          .widget<PopupMenuButton<String>>(find.byType(PopupMenuButton<String>))
          .enabled,
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
    c.uploadGate!.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
  testWidgets('桌面保存重名文件保留原件并提示新路径', (tester) async {
    final dir = Directory.systemTemp.createTempSync('chat-save-test-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final existing = File('${dir.path}/样例.bin')..writeAsBytesSync([9]);
    final c = _Client()..messages.add(item(MessageKind.file, 1));
    addTearDown(c.events.close);
    final previous = FileSelectorPlatform.instance;
    FileSelectorPlatform.instance = _Selector(existing.path);
    addTearDown(() => FileSelectorPlatform.instance = previous);
    await tester.pumpWidget(_panel(c));
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('保存附件'));
      for (var i = 0; i < 100 && c.saved == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(existing.readAsBytesSync(), [9]);
    expect(c.saved, '${dir.path}/样例 (1).bin');
    expect(File(c.saved!).readAsBytesSync(), [4, 5]);
    expect(find.textContaining('已保存到'), findsOneWidget);
  });
}
