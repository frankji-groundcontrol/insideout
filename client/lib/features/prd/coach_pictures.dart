import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../api/client.dart';
import '../../api/errors.dart';
import '../../api/models.dart';
import '../../coach_agent/picture_input.dart';

/// The bytes of a chat's pictures, kept for as long as its panel lives.
class PictureShelf {
  PictureShelf(this._api, this._conversationId);

  final ApiClient _api;
  final String _conversationId;
  final _kept = <String, Future<Uint8List>>{};

  /// A failed load stays failed until [forget], so a repaint asks nobody.
  Future<Uint8List> load(String id) =>
      _kept[id] ??= _api.chatImage(_conversationId, id);

  void forget(String id) => _kept.remove(id);

  Future<MessageImage> upload(Uint8List jpeg) async {
    final image = await _api.uploadChatImage(_conversationId, jpeg);
    _kept[image.id] = Future.value(jpeg);
    return image;
  }
}

/// One picture beside the composer.
class AttachedPicture {
  Uint8List? bytes; // null while it is read
  MessageImage? stored; // null until it is uploaded
}

/// The pictures of the message being written, and of the one being sent.
class CoachPictures extends ChangeNotifier {
  CoachPictures(this.shelf);

  /// The server's limit for one message.
  static const limit = 4;

  final PictureShelf shelf;
  final _items = <AttachedPicture>[];
  var _sending = const <AttachedPicture>[];
  Object? _error;
  bool _closed = false;

  List<AttachedPicture> get items => List.unmodifiable(_items);

  /// What went wrong with the last choice. More than [limit] can also come
  /// from a refused message that returned.
  Object? get error => _items.length > limit ? _tooMany : _error;

  /// The message can go: nothing is still uploading, and there are not too many.
  bool get ready =>
      _items.length <= limit && _items.every((p) => p.stored != null);

  List<MessageImage> get images => [for (final p in _items) ?p.stored];

  /// Uploads what was [chosen], one after the other: a phone photo opened for
  /// shrinking takes a lot of memory.
  Future<void> add(List<PictureReader> chosen) async {
    final room = math.max(0, limit - _items.length);
    _error = chosen.length > room ? _tooMany : null;
    final added = [
      for (final read in chosen.take(room)) (AttachedPicture(), read),
    ];
    _items.addAll([for (final (picture, _) in added) picture]);
    notifyListeners();
    for (final (picture, read) in added) {
      if (_closed) return;
      if (_items.contains(picture)) await _upload(picture, read);
    }
  }

  Future<void> _upload(AttachedPicture picture, PictureReader read) async {
    try {
      picture.bytes = await read();
      if (_closed || !_items.contains(picture)) return; // removed meanwhile
      notifyListeners();
      picture.stored = await shelf.upload(picture.bytes!);
    } catch (e) {
      if (_items.remove(picture)) _error = e;
    }
    if (!_closed) notifyListeners();
  }

  void remove(AttachedPicture picture) {
    _items.remove(picture);
    _error = null;
    notifyListeners();
  }

  /// Moves the pictures out: they are on their way.
  void take() {
    _sending = [..._items];
    _items.clear();
    _error = null;
    notifyListeners();
  }

  /// They arrived.
  void settle() => _sending = const [];

  /// They were refused: they go in front of those added since.
  void giveBack() {
    _items.insertAll(0, _sending);
    settle();
    notifyListeners();
  }

  @override
  void dispose() {
    _closed = true;
    super.dispose();
  }

  static ApiException get _tooMany =>
      ApiException('too many pictures', code: 'picture_too_many');
}

/// Whether the coach drawn by [context] takes a picture dropped at [at], or
/// pasted when that is null: not from behind a dialog, the list of chats or its
/// closed window, and no paste meant for another part of the page.
bool coachTakes(BuildContext context, [Offset? at]) {
  final box = context.findRenderObject()! as RenderBox;
  final pasted = at == null;
  if (pasted && !FocusScope.of(context, createDependency: false).hasFocus) {
    return false;
  }
  final hit = HitTestResult();
  WidgetsBinding.instance.hitTestInView(
    hit,
    at ?? box.localToGlobal(box.size.center(Offset.zero)),
    View.of(context).viewId,
  );
  return hit.path.any((entry) => entry.target == box);
}
