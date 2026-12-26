import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/alerts.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../deadlines/due.dart';

/// Around the whole app: urgent alerts stand before it at every login until
/// each is marked as read. Opening one moves the rest into a bar on top,
/// which stays as long as any is unread.
class AlertsHost extends StatelessWidget {
  const AlertsHost({super.key, required this.onGo, required this.child});

  /// Opens a place in the app; the host stands above its navigator.
  final void Function(String path) onGo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final alerts = context.watch<AlertsController>();
    final n = alerts.now.loudCount;
    final full = n > 0 && alerts.greeting;
    // The app keeps its place in the tree, so nothing it shows starts over.
    return Stack(
      children: [
        Column(
          children: [
            if (n > 0 && !full) _Bar(count: n),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: n > 0 && !full,
                child: ExcludeFocus(
                  key: const ValueKey('app'),
                  excluding: full,
                  child: ExcludeSemantics(excluding: full, child: child),
                ),
              ),
            ),
          ],
        ),
        if (full) Positioned.fill(child: _Greeting(alerts, onGo)),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final palette = Cobalt.of(context);
    return Material(
      color: palette.brand,
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: () => context.read<AlertsController>().greet(true),
          child: Semantics(
            button: true,
            liveRegion: true,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Cobalt.space4,
                vertical: Cobalt.space2,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: Cobalt.space2,
                children: [
                  Icon(
                    Icons.notification_important_outlined,
                    size: 16,
                    color: palette.btnFg,
                  ),
                  Flexible(
                    child: Text(
                      t(count == 1 ? 'alerts.barOne' : 'alerts.bar', {
                        'n': count,
                      }),
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(color: palette.btnFg),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Greeting extends StatefulWidget {
  const _Greeting(this.alerts, this.onGo);

  final AlertsController alerts;
  final void Function(String path) onGo;

  @override
  State<_Greeting> createState() => _GreetingState();
}

class _GreetingState extends State<_Greeting> {
  Object? _error;
  final _busy = <String>{};

  Future<void> _read(String id) async {
    setState(() {
      _busy.add(id);
      _error = null;
    });
    try {
      await widget.alerts.markRead(id);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
    if (mounted) setState(() => _busy.remove(id));
  }

  void _open(String path) {
    widget.alerts.greet(false);
    widget.onGo(path);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final text = Theme.of(context).textTheme;
    final now = widget.alerts.now;
    return Material(
      color: Cobalt.of(context).surfaceBase,
      child: SafeArea(
        child: Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: t('alerts.greeting'),
          child: FocusScope(
            autofocus: true,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(Cobalt.space4),
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        t('alerts.greeting'),
                        style: text.headlineSmall,
                      ),
                    ),
                    const SizedBox(height: Cobalt.space1),
                    Text(t('alerts.greetingHint'), style: text.bodySmall),
                    if (_error case final error?) ...[
                      const SizedBox(height: Cobalt.space3),
                      Text(
                        t('write.failed', {'error': localizedError(error, t)}),
                        style: text.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    for (final n in now.loud) ...[
                      const SizedBox(height: Cobalt.space4),
                      _urgent(n, t, text),
                    ],
                    if (now.lateLoud) ...[
                      const SizedBox(height: Cobalt.space4),
                      _late(now.late, t, text),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _urgent(Notice n, TFn t, TextTheme text) => _card(
    id: n.id,
    open: t('alerts.openTask'),
    path: n.path,
    children: [
      BlockTag(label: t('alerts.urgent')),
      const SizedBox(height: Cobalt.space2),
      Text(n.title, style: text.titleLarge),
      Text(n.projectName, style: text.bodySmall),
      const SizedBox(height: Cobalt.space2),
      Text(
        t('alerts.reason', {'name': n.from, 'reason': n.note}),
        style: text.bodyLarge,
      ),
    ],
  );

  Widget _late(List<DeadlineItem> late, TFn t, TextTheme text) => _card(
    id: 'late',
    open: t('alerts.openLate'),
    path: '/my-work?view=date',
    children: [
      Text(
        late.length == 1
            ? t('alerts.lateOne')
            : t('alerts.late', {'n': late.length}),
        style: text.titleLarge,
      ),
      for (final i in late.take(5))
        Padding(
          padding: const EdgeInsets.only(top: Cobalt.space2),
          child: Row(
            spacing: Cobalt.space2,
            children: [
              Expanded(child: Text(i.title, style: text.bodyLarge)),
              DueChip(daysLeft: i.daysLeft!, date: i.deadline!),
            ],
          ),
        ),
      if (late.length > 5)
        Padding(
          padding: const EdgeInsets.only(top: Cobalt.space2),
          child: Text(
            t('alerts.more', {'n': late.length - 5}),
            style: text.bodySmall,
          ),
        ),
    ],
  );

  Widget _card({
    required String id,
    required String open,
    required String path,
    required List<Widget> children,
  }) => FieldCard(
    padding: const EdgeInsets.all(Cobalt.space4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...children,
        const SizedBox(height: Cobalt.space4),
        Wrap(
          spacing: Cobalt.space3,
          runSpacing: Cobalt.space3,
          children: [
            IntrinsicWidth(
              child: BlockButton(
                label: open,
                expand: true,
                onPressed: () => _open(path),
              ),
            ),
            IntrinsicWidth(
              child: BlockButton(
                label: context.read<Appearance>().t('alerts.markRead'),
                expand: true,
                variant: BlockButtonVariant.secondary,
                onPressed: _busy.contains(id) ? null : () => _read(id),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
