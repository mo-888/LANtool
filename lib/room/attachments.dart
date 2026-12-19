import 'dart:async';
import 'dart:io';

import 'message.dart';

class RoomAttachments {
  RoomAttachments(this._directory);

  final Directory _directory;
  final _files = <String, File>{};
  final _transfers = <Future<void>>{};
  int _bytes = 0;
  bool _closed = false;

  Future<void> upload(
    HttpRequest request, {
    required String id,
    required bool Function() authorized,
    required void Function(String, MessageKind, int) publish,
  }) async {
    final response = request.response;
    if (!authorized()) {
      response.statusCode = HttpStatus.forbidden;
      await response.close();
      return;
    }
    final length = request.contentLength;
    final kind = MessageKind.values
        .where((value) => value.name == request.uri.queryParameters['kind'])
        .firstOrNull;
    late final String name;
    try {
      name = cleanAttachmentName(request.uri.queryParameters['name'] ?? '');
    } on FormatException {
      response.statusCode = HttpStatus.badRequest;
      await response.close();
      return;
    }
    if (kind == null ||
        ![
          MessageKind.file,
          MessageKind.voice,
          MessageKind.video,
        ].contains(kind) ||
        length < 0 ||
        length > attachmentLimit ||
        _bytes + length > roomStorageLimit ||
        _files.length >= 256 ||
        _closed ||
        _transfers.length >= roomCapacity) {
      response.statusCode = HttpStatus.requestEntityTooLarge;
      await response.close();
      return;
    }
    _bytes += length;
    final completed = Completer<void>();
    _transfers.add(completed.future);
    final file = File('${_directory.path}${Platform.pathSeparator}$id');
    var stored = false;
    try {
      var received = 0;
      final sink = file.openWrite();
      try {
        await sink.addStream(
          request.timeout(const Duration(seconds: 20)).map((chunk) {
            received += chunk.length;
            if (received > length || _closed) throw const FormatException();
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      if (received != length || _closed || !authorized()) {
        throw const FormatException();
      }
      _files[id] = file;
      stored = true;
      publish(name, kind, length);
      response.statusCode = HttpStatus.created;
    } on Object {
      if (!stored) response.statusCode = HttpStatus.badRequest;
    } finally {
      try {
        if (!stored) {
          _bytes -= length;
          if (await file.exists()) await file.delete();
        }
      } on IOException {
        // The room directory is removed when the room closes.
      } finally {
        _transfers.remove(completed.future);
        completed.complete();
      }
      await response.close();
    }
  }

  Future<void> download(HttpRequest request, String id) async {
    final file = _files[id];
    final response = request.response;
    if (file == null || _closed) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    try {
      response.headers.contentType = ContentType.binary;
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      response.contentLength = await file.length();
      await response.addStream(file.openRead());
    } on IOException {
      // The recipient may cancel a download or leave the room.
    } finally {
      await response.close();
    }
  }

  Future<void> close() async {
    _closed = true;
    await Future.wait(_transfers.toList());
    if (await _directory.exists()) await _directory.delete(recursive: true);
  }
}
