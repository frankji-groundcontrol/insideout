import 'dart:typed_data';

import 'package:flutter/painting.dart';

/// Reads one chosen picture as a small JPEG; throws when it cannot be opened.
typedef PictureReader = Future<Uint8List> Function();

/// The ways a picture gets into the coach: the file picker, paste and drop.
abstract interface class PictureInput {
  /// Opens the file picker; call it straight from a tap.
  void pick();

  void close();
}

/// Starts listening for paste and drop. [accepts] says whether the coach takes
/// a picture dropped at a point of the page, or pasted when there is none;
/// [onPictures] gets what was chosen, in order.
typedef OpenPictureInput =
    PictureInput Function({
      required bool Function([Offset? at]) accepts,
      required void Function(List<PictureReader> chosen) onPictures,
    });
