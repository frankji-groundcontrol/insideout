import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:web/web.dart' as web;

import '../api/errors.dart';
import 'picture_input.dart';

const OpenPictureInput openPictureInput = _WebPictureInput.new;

class _WebPictureInput implements PictureInput {
  _WebPictureInput({required this.accepts, required this.onPictures}) {
    // Capturing: the text field must not see a paste that is taken here.
    web.document.addEventListener('paste', _paste, true.toJS);
    web.document.addEventListener('dragover', _drag, true.toJS);
    web.document.addEventListener('drop', _drag, true.toJS);
  }

  final bool Function([Offset? at]) accepts;
  final void Function(List<PictureReader> chosen) onPictures;

  late final _paste = _onPaste.toJS;
  late final _drag = _onDrag.toJS;
  web.HTMLInputElement? _picker;

  @override
  void close() {
    web.document.removeEventListener('paste', _paste, true.toJS);
    web.document.removeEventListener('dragover', _drag, true.toJS);
    web.document.removeEventListener('drop', _drag, true.toJS);
    _picker?.remove();
  }

  @override
  void pick() {
    _picker?.remove(); // of a choice that was cancelled
    final picker = _picker = web.HTMLInputElement()
      ..type = 'file'
      ..accept = 'image/*'
      ..multiple = true
      ..style.display = 'none';
    picker.addEventListener(
      'change',
      ((web.Event _) {
        _take(_list(picker.files));
        picker.remove();
      }).toJS,
    );
    web.document.body!.append(picker); // Safari forgets a detached one
    picker.click();
  }

  void _onPaste(web.ClipboardEvent event) {
    final data = event.clipboardData;
    if (data == null) return;
    // Office programs add a picture of the text that was copied.
    if (data.getData('text/plain').isNotEmpty &&
        data.getData('text/html').isNotEmpty) {
      return;
    }
    final pictures = [
      for (final file in _list(data.files))
        if (file.type.startsWith('image/')) file,
    ];
    if (pictures.isEmpty || !accepts()) return;
    event.preventDefault();
    event.stopPropagation();
    _take(pictures);
  }

  void _onDrag(web.DragEvent event) {
    final data = event.dataTransfer;
    if (data == null || !data.types.toDart.any((t) => t.toDart == 'Files')) {
      return;
    }
    // Everywhere: else the browser opens the file in place of the app, and
    // unsaved text is lost.
    event.preventDefault();
    final here = accepts(
      Offset(event.clientX.toDouble(), event.clientY.toDouble()),
    );
    if (event.type == 'dragover') {
      data.dropEffect = here ? 'copy' : 'none';
    } else if (here) {
      _take(_list(data.files));
    }
  }

  void _take(List<web.File> files) {
    if (files.isEmpty) return;
    onPictures([for (final file in files) () => shrinkPicture(file)]);
  }

  static List<web.File> _list(web.FileList? files) => [
    for (var i = 0; i < (files?.length ?? 0); i++) files!.item(i)!,
  ];
}

const _longestSide = 1600;
const _maxBytes = 500 * 1024;

/// [file] as an upright JPEG of at most 1600 pixels a side and 500 KB, whatever
/// format the browser could open.
Future<Uint8List> shrinkPicture(web.Blob file) async {
  final web.ImageBitmap picture;
  try {
    picture = await web.window
        .createImageBitmap(
          file,
          web.ImageBitmapOptions(imageOrientation: 'from-image'),
        )
        .toDart;
  } catch (_) {
    throw _unreadable;
  }
  try {
    final longest = math.max(picture.width, picture.height);
    for (var scale = math.min(1.0, _longestSide / longest); ; scale *= 0.7) {
      final blob = await _jpeg(picture, scale);
      if (blob.size > _maxBytes) continue;
      return (await blob.arrayBuffer().toDart).toDart.asUint8List();
    }
  } finally {
    picture.close();
  }
}

Future<web.Blob> _jpeg(web.ImageBitmap picture, double scale) {
  final canvas = web.HTMLCanvasElement()
    ..width = math.max(1, (picture.width * scale).round())
    ..height = math.max(1, (picture.height * scale).round());
  (canvas.getContext('2d') as web.CanvasRenderingContext2D)
    ..fillStyle = '#fff'
        .toJS // a JPEG has no transparency
    ..fillRect(0, 0, canvas.width, canvas.height)
    ..imageSmoothingQuality = 'high'
    ..drawImage(picture, 0, 0, canvas.width, canvas.height);
  final done = Completer<web.Blob>();
  canvas.toBlob(
    ((web.Blob? blob) => blob == null
            ? done.completeError(_unreadable)
            : done.complete(blob))
        .toJS,
    'image/jpeg',
    0.85.toJS,
  );
  return done.future;
}

ApiException get _unreadable =>
    ApiException('not a picture', code: 'picture_unreadable');
