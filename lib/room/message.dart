import '../game/mode.dart';

enum MessageKind { text, file, voice, video, game }

const roomCapacity = 10;
const attachmentLimit = 100 * 1024 * 1024;
const roomStorageLimit = 512 * 1024 * 1024;

class RoomMember {
  const RoomMember(
    this.id,
    this.name,
    this.online,
    this.inCall,
    this.camera, [
    this.session,
  ]);
  final int id;
  final String name;
  final bool online;
  final bool inCall;
  final bool camera;
  final String? session;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'online': online,
    'inCall': inCall,
    'camera': camera,
    'session': ?session,
  };

  factory RoomMember.fromJson(Map<String, dynamic> json) => RoomMember(
    json['id'] as int,
    json['name'] as String,
    json['online'] as bool,
    json['inCall'] as bool,
    json['camera'] as bool,
    json['session'] as String?,
  );
}

class RoomMessage {
  const RoomMessage({
    required this.id,
    required this.author,
    required this.name,
    required this.kind,
    required this.timestamp,
    this.text,
    this.fileName,
    this.bytes,
    this.attachment,
    this.mode,
    this.proposal,
    this.players,
  });

  final int id;
  final int author;
  final String name;
  final MessageKind kind;
  final DateTime timestamp;
  final String? text;
  final String? fileName;
  final int? bytes;
  final String? attachment;
  final GameMode? mode;
  final int? proposal;
  final int? players;

  Map<String, dynamic> toJson() => {
    'id': id,
    'author': author,
    'name': name,
    'kind': kind.name,
    'time': timestamp.millisecondsSinceEpoch,
    'text': ?text,
    'fileName': ?fileName,
    'bytes': ?bytes,
    'attachment': ?attachment,
    if (mode != null) 'mode': mode!.name,
    'proposal': ?proposal,
    'players': ?players,
  };

  factory RoomMessage.fromJson(Map<String, dynamic> json) => RoomMessage(
    id: json['id'] as int,
    author: json['author'] as int,
    name: json['name'] as String,
    kind: MessageKind.values.byName(json['kind'] as String),
    timestamp: DateTime.fromMillisecondsSinceEpoch(json['time'] as int),
    text: json['text'] as String?,
    fileName: json['fileName'] as String?,
    bytes: json['bytes'] as int?,
    attachment: json['attachment'] as String?,
    mode: GameMode.parse(json['mode']),
    proposal: json['proposal'] as int?,
    players: json['players'] as int?,
  );
}

String cleanAttachmentName(String value) {
  final name = value
      .split(RegExp(r'[/\\]'))
      .last
      .replaceAll(RegExp(r'[\x00-\x1f\x7f:*?"<>|]'), '_')
      .trim();
  if (name.isEmpty || name == '.' || name == '..' || name.length > 180) {
    throw const FormatException('文件名无效，请换一个文件名。');
  }
  return name;
}
