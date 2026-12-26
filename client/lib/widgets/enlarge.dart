import 'package:flutter/material.dart';

import '../theme/block_modal_close.dart';
import '../theme/block_chrome.dart';
import '../theme/cobalt.dart';

/// Shows [child] full screen, to pan and zoom.
Future<void> showEnlarged(BuildContext context, Widget child) =>
    showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Cobalt.of(context).surfaceRaised,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(maxScale: 12, child: child),
            ),
            Positioned(
              top: Cobalt.space4,
              right: Cobalt.space4,
              child: BlockIconButton(
                icon: Icons.close,
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => closeModal<void>(context),
              ),
            ),
          ],
        ),
      ),
    );
