@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:insideout/api/errors.dart';
import 'package:insideout/coach_agent/picture_input.dart';
import 'package:insideout/coach_agent/picture_input_web.dart';
import 'package:web/web.dart' as web;

// Runs in Chrome: `flutter test --platform chrome test/web`.

/// A PNG of [width] by [height]: noise, which no format makes small, or empty,
/// which is transparent.
Future<web.File> _png(int width, int height, {bool noise = false}) async {
  final canvas = web.OffscreenCanvas(width, height);
  final pen = canvas.getContext('2d') as web.OffscreenCanvasRenderingContext2D;
  if (noise) {
    final random = Random(1);
    final pixels = Uint8ClampedList(width * height * 4);
    for (var i = 0; i < pixels.length; i++) {
      pixels[i] = i % 4 == 3 ? 255 : random.nextInt(256);
    }
    pen.putImageData(web.ImageData(pixels.toJS, width, height.toJS), 0, 0);
  }
  final blob = await canvas.convertToBlob().toDart;
  return _file(blob, 'image/png');
}

web.File _file(JSAny part, String type) =>
    web.File([part].toJS, 'file', web.FilePropertyBag(type: type));

Future<(int, int)> _size(Uint8List jpeg) async {
  final picture = await web.window
      .createImageBitmap(web.Blob([jpeg.toJS].toJS))
      .toDart;
  return (picture.width, picture.height);
}

web.DataTransfer _data(web.File? file, {Map<String, String> text = const {}}) {
  final data = web.DataTransfer();
  if (file != null) data.items.add(file);
  text.forEach((type, value) => data.setData(type, value));
  return data;
}

/// Whether the browser may still do its own thing with the event.
bool _paste(web.DataTransfer data) => web.document.body!.dispatchEvent(
  web.ClipboardEvent(
    'paste',
    web.ClipboardEventInit(
      clipboardData: data,
      bubbles: true,
      cancelable: true,
    ),
  ),
);

bool _drag(String type, web.DataTransfer data) =>
    web.document.body!.dispatchEvent(
      web.DragEvent(
        type,
        web.DragEventInit(
          dataTransfer: data,
          clientX: 7,
          clientY: 9,
          bubbles: true,
          cancelable: true,
        ),
      ),
    );

void main() {
  test('a large picture becomes a small JPEG', () async {
    final jpeg = await shrinkPicture(await _png(2400, 1200, noise: true));
    expect(jpeg.sublist(0, 3), [255, 216, 255]);
    expect(jpeg.length, lessThanOrEqualTo(500 * 1024));
    final (width, height) = await _size(jpeg);
    expect(width, lessThan(1600), reason: 'noise needs a second try');
    expect(width / height, closeTo(2, 0.01));

    expect(await _size(await shrinkPicture(await _png(3200, 800))), (
      1600,
      400,
    ));
    expect(await _size(await shrinkPicture(await _png(40, 30))), (40, 30));
  });

  test('what was transparent turns white, not black', () async {
    final jpeg = await shrinkPicture(await _png(4, 4));
    final picture = await web.window
        .createImageBitmap(web.Blob([jpeg.toJS].toJS))
        .toDart;
    final pen =
        web.OffscreenCanvas(4, 4).getContext('2d')
            as web.OffscreenCanvasRenderingContext2D;
    pen.drawImage(picture, 0, 0);
    expect(pen.getImageData(0, 0, 1, 1).data.toDart, [255, 255, 255, 255]);
  });

  test('a file that is no picture is refused', () async {
    await expectLater(
      shrinkPicture(_file('hello'.toJS, 'image/png')),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'picture_unreadable'),
      ),
    );
  });

  group('paste and drop', () {
    late List<List<PictureReader>> taken;
    late List<Offset?> asked;
    late bool accept;
    late PictureInput input;
    late web.File png;

    setUp(() async {
      taken = [];
      asked = [];
      accept = true;
      png = await _png(4, 4);
      input = openPictureInput(
        accepts: ([at]) {
          asked.add(at);
          return accept;
        },
        onPictures: taken.add,
      );
      addTearDown(input.close);
    });

    test('takes a pasted picture and leaves pasted text alone', () async {
      expect(_paste(_data(png)), isFalse);
      expect(await taken.single.single(), isNotEmpty);

      expect(_paste(_data(null, text: {'text/plain': 'hi'})), isTrue);
      const office = {'text/plain': 'A1', 'text/html': '<b>A1</b>'};
      expect(_paste(_data(png, text: office)), isTrue);
      expect(_paste(_data(_file('x'.toJS, 'text/csv'))), isTrue);
      accept = false;
      expect(_paste(_data(png)), isTrue);
      expect(taken, hasLength(1));
    });

    test('takes a drop on the coach; beside it nothing opens', () {
      expect(_drag('dragover', _data(png)), isFalse);
      expect(taken, isEmpty);
      expect(_drag('drop', _data(png)), isFalse);
      expect(taken, hasLength(1));
      expect(asked, everyElement(const Offset(7, 9)));

      accept = false;
      expect(_drag('drop', _data(png)), isFalse, reason: 'no page is lost');
      final text = _data(null, text: {'text/plain': 'hi'});
      expect(_drag('drop', text), isTrue, reason: 'text is not ours');
      expect(taken, hasLength(1));
    });

    test('stops listening when it is closed', () {
      input.close();
      expect(_paste(_data(png)), isTrue);
      expect(_drag('drop', _data(png)), isTrue);
      expect(taken, isEmpty);
    });

    test('picks several pictures through one hidden file field', () {
      web.HTMLInputElement? clicked;
      void onClick(web.Event event) {
        clicked = event.target as web.HTMLInputElement;
        event.preventDefault(); // no real dialog
      }

      final listener = onClick.toJS;
      web.document.addEventListener('click', listener, true.toJS);
      addTearDown(
        () => web.document.removeEventListener('click', listener, true.toJS),
      );
      input.pick();
      input.pick();
      expect(web.document.querySelectorAll('input[type=file]').length, 1);
      final field = clicked!;
      expect((field.accept, field.multiple), ('image/*', true));
      final data = _data(png);
      data.items.add(_file('b'.toJS, 'image/png'));
      field.files = data.files;
      field.dispatchEvent(web.Event('change'));
      expect(taken.single, hasLength(2));
      expect(field.isConnected, isFalse);
    });
  });
}
