import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../widgets/enlarge.dart';
import '../../widgets/pressable_block.dart';
import 'coach_pictures.dart';

/// A picture in the transcript; a tap opens it full screen, or loads it again
/// when that failed. Its place is kept while it loads, so nothing jumps.
class CoachPicture extends StatefulWidget {
  const CoachPicture({super.key, required this.image, required this.shelf});

  final MessageImage image;
  final PictureShelf shelf;

  @override
  State<CoachPicture> createState() => _CoachPictureState();
}

class _CoachPictureState extends State<CoachPicture> {
  static const _height = 120.0;

  void _again() {
    widget.shelf.forget(widget.image.id);
    setState(() {});
  }

  void _enlarge(Uint8List bytes, String label) => showEnlarged(
    context,
    Center(child: Image.memory(bytes, semanticLabel: label)),
  );

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: widget.shelf.load(widget.image.id),
    builder: (context, load) {
      final t = context.watch<Appearance>().t;
      final palette = Cobalt.of(context);
      final bytes = load.data;
      final failed =
          load.hasError && load.connectionState == ConnectionState.done;
      final label = t(failed ? 'coach.pictureFailed' : 'coach.picture');
      final image = widget.image;
      return Tooltip(
        message: failed ? label : '',
        excludeFromSemantics: true,
        child: PressableBlock(
          onTap: bytes != null
              ? () => _enlarge(bytes, label)
              : failed
              ? _again
              : null,
          child: Semantics(
            label: label,
            image: true,
            child: Container(
              height: _height,
              width: (_height * image.width / image.height).clamp(60, 240),
              decoration: BoxDecoration(
                color: palette.surfaceRaised,
                border: Border.all(
                  color: palette.strokeSubtle,
                  width: Cobalt.borderContainer,
                ),
              ),
              child: bytes != null
                  ? Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    )
                  : failed
                  ? Icon(Icons.refresh, color: palette.fgSecondary)
                  : null,
            ),
          ),
        ),
      );
    },
  );
}
