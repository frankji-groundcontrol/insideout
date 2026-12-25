import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../session/appearance.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import 'coach_column.dart';
import 'coach_pictures.dart';

/// The pictures of the message being written, each with a way to take it out,
/// and what the person should know about them before sending.
class CoachPictureRow extends StatelessWidget {
  const CoachPictureRow({
    super.key,
    required this.pictures,
    required this.seesImages,
  });

  final CoachPictures pictures;
  final bool seesImages;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final error = pictures.error;
    final items = pictures.items;
    if (error == null && items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Cobalt.space4,
        Cobalt.space2,
        Cobalt.space4,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: Cobalt.space2,
        children: [
          if (error != null)
            Semantics(
              liveRegion: true,
              child: CoachNotice(
                message: localizedError(error, t),
                accent: Cobalt.hue200,
              ),
            ),
          if (items.isNotEmpty && !seesImages)
            Semantics(
              liveRegion: true,
              child: CoachNotice(
                message: t('coach.noSight'),
                accent: Cobalt.warnAmber,
              ),
            ),
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            children: [
              for (final (i, picture) in items.indexed)
                _Tile(
                  key: ObjectKey(picture),
                  picture: picture,
                  number: i + 1,
                  onRemove: () => pictures.remove(picture),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.picture,
    required this.number,
    required this.onRemove,
  });

  final AttachedPicture picture;
  final int number;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    final bytes = picture.bytes;
    final uploading = picture.stored == null;
    return SizedBox.square(
      dimension: 72,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            image: true,
            label: t(
              uploading ? 'coach.pictureUploading' : 'coach.pictureReady',
              {'n': number},
            ),
            child: Container(
              decoration: BoxDecoration(
                color: palette.surfaceRaised,
                border: Border.all(
                  color: palette.strokeSubtle,
                  width: Cobalt.borderContainer,
                ),
              ),
              child: bytes == null
                  ? null
                  : Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      opacity: AlwaysStoppedAnimation(uploading ? 0.4 : 1),
                    ),
            ),
          ),
          if (uploading)
            const Align(
              alignment: Alignment.bottomCenter,
              child: ExcludeSemantics(child: LinearProgressIndicator()),
            ),
          Align(
            alignment: Alignment.topRight,
            child: BlockIconButton(
              icon: Icons.close,
              tooltip: t('coach.pictureRemove', {'n': number}),
              onPressed: onRemove,
            ),
          ),
        ],
      ),
    );
  }
}
