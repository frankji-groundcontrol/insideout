import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_selectable.dart';
import '../../theme/cobalt.dart';
import 'prd_editors.dart';

/// A PRD that was taken away while it was open: [gate] says so, and what the
/// person had typed and not saved stands below it, to be copied.
class PrdClosed extends StatelessWidget {
  const PrdClosed({super.key, required this.gate, required this.editors});

  final Widget gate;
  final PrdEditors editors;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final unsaved = {
      PrdEditors.titleKey: ?editors.editedTitle,
      ...editors.edited,
    }..removeWhere((_, text) => text.trim().isEmpty);
    if (unsaved.isEmpty) return gate;
    final styles = Theme.of(context).textTheme;
    String name(String key) =>
        t(key == PrdEditors.titleKey ? 'prd.titleName' : 'prd.sections.$key');
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Cobalt.space6,
        AppScaffold.utilityHeight + Cobalt.space2,
        Cobalt.space6,
        ProductDock.clearance,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: Cobalt.space3,
            children: [
              gate,
              Semantics(
                header: true,
                child: Text(t('prd.unsavedTitle'), style: styles.titleLarge),
              ),
              Text(t('prd.unsavedHint'), style: styles.bodyMedium),
              BlockButton(
                label: t('common.copy'),
                icon: Icons.copy_outlined,
                onPressed: () => _copy(
                  context,
                  [
                    for (final MapEntry(:key, value: text) in unsaved.entries)
                      '${name(key)}\n\n$text',
                  ].join('\n\n'),
                ),
              ),
              for (final MapEntry(:key, value: text) in unsaved.entries) ...[
                Text(name(key), style: styles.titleMedium),
                BlockSelectable(text, style: styles.bodyLarge),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copy(BuildContext context, String text) async {
    final t = context.read<Appearance>().t;
    final messenger = ScaffoldMessenger.of(context);
    var said = 'prd.unsavedCopied';
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } on Exception {
      said = 'common.copyFailed';
    }
    messenger.showSnackBar(SnackBar(content: Text(t(said))));
  }
}
