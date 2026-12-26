part of 'roadmap_node_card.dart';

extension _NodeObserve on _NodeMenu {
  /// The validation observation form: what was observed, its source, and
  /// the day it was seen. Typed by a human — nothing invites users or
  /// collects metrics.
  Future<void> _observe(BuildContext context, Appearance l10n) async {
    final form = GlobalKey<_ObserveFormState>();
    final saved = await showWriteDialog(
      context: context,
      title: l10n.t('roadmap.observe'),
      confirmLabel: l10n.t('roadmap.observeSave'),
      body: _ObserveForm(key: form, nodeId: node.id),
      write: () async => await form.currentState?.save() ?? false,
    );
    if (saved && context.mounted) await onReload();
  }
}

class _ObserveForm extends StatefulWidget {
  const _ObserveForm({super.key, required this.nodeId});

  final String nodeId;

  @override
  State<_ObserveForm> createState() => _ObserveFormState();
}

class _ObserveFormState extends State<_ObserveForm> {
  final _detail = TextEditingController();
  final _source = TextEditingController();
  var _seen = DateTime.now();
  var _missing = false;

  @override
  void dispose() {
    _detail.dispose();
    _source.dispose();
    super.dispose();
  }

  Future<bool> save() async {
    final detail = _detail.text.trim();
    setState(() => _missing = detail.isEmpty);
    if (_missing) return false;
    await context.read<Session>().api.addValidationObservation(
      widget.nodeId,
      detail: detail,
      source: _source.text.trim(),
      observedAt: _seen,
    );
    return true;
  }

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _seen,
      firstDate: DateTime(1970),
      lastDate: DateTime.now(),
    );
    if (picked != null && mounted) setState(() => _seen = picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Cobalt.space4,
      children: [
        BlockTextarea(
          controller: _detail,
          label: t('roadmap.observeHint'),
          maxLength: 2000,
          errorText: _missing ? t('common.fieldRequired') : null,
          onChanged: (_) {
            if (_missing) setState(() => _missing = false);
          },
        ),
        BlockField(
          controller: _source,
          label: t('roadmap.observeSourceHint'),
          maxLength: 2000,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: Cobalt.space1,
          children: [
            Text(
              t('roadmap.observeDate'),
              style: Theme.of(context).textTheme.labelMedium,
            ),
            BlockButton(
              label: _seen.toIso8601String().substring(0, 10),
              icon: Icons.event_outlined,
              size: BlockButtonSize.sm,
              variant: BlockButtonVariant.secondary,
              onPressed: _pick,
            ),
          ],
        ),
      ],
    );
  }
}
