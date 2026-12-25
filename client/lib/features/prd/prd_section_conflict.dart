import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../widgets/rich_markdown.dart';

/// Under a section that was changed while the person was editing it: the
/// [other] version, and the choice between the two.
class PrdSectionConflict extends StatelessWidget {
  const PrdSectionConflict({
    super.key,
    required this.other,
    required this.onUse,
    required this.onKeep,
  });

  final String other;
  final VoidCallback onUse;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: Cobalt.space3),
        Semantics(
          liveRegion: true,
          child: BlockBanner(
            message: t('prd.conflict.notice'),
            tone: BlockTone.warning,
          ),
        ),
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxHeight: 240),
          decoration: BoxDecoration(
            border: Border.all(color: Cobalt.of(context).strokeSubtle),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Cobalt.space3),
            child: RichMarkdown(
              other,
              style: Theme.of(context).textTheme.bodyLarge!,
            ),
          ),
        ),
        const SizedBox(height: Cobalt.space3),
        Wrap(
          spacing: Cobalt.space3,
          runSpacing: Cobalt.space3,
          children: [
            BlockButton(
              label: t('prd.conflict.use'),
              variant: BlockButtonVariant.secondary,
              size: BlockButtonSize.sm,
              onPressed: onUse,
            ),
            BlockButton(
              label: t('prd.conflict.keep'),
              variant: BlockButtonVariant.secondary,
              size: BlockButtonSize.sm,
              onPressed: onKeep,
            ),
          ],
        ),
      ],
    );
  }
}
