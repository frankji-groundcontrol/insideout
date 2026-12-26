part of 'roadmap_node_card.dart';

/// Where a task may go from each status, as the server allows it
/// (legalStatusTransitions); validating is its own menu item.
const _nextStatuses = {
  'locked': ['pending'],
  'pending': ['locked', 'in_progress', 'done'],
  'in_progress': ['pending', 'done'],
  'done': ['in_progress'],
  'validated': ['in_progress'],
};

/// The node edit form: title, description, acceptance, owner ([members], null
/// when the caller may not change it), status and deadline.
class _NodeEditForm extends StatefulWidget {
  const _NodeEditForm({
    super.key,
    required this.node,
    required this.members,
    required this.inheritedOwner,
  });

  final RoadmapNode node;
  final List<WorkspaceMember>? members;
  final ({String name, String via})? inheritedOwner;

  @override
  State<_NodeEditForm> createState() => _NodeEditFormState();
}

String _day(String? date) => (date ?? '').isEmpty ? '' : isoDate(date!);

class _NodeEditFormState extends State<_NodeEditForm> {
  RoadmapNode get node => widget.node;
  late final _title = TextEditingController(text: node.title);
  late final _description = TextEditingController(text: node.description);
  late final _acceptance = TextEditingController(text: node.acceptance);
  final _why = TextEditingController();
  late var _status = node.status;
  late var _deadline = node.deadline;
  late var _ownerId = node.ownerId;
  String? _reason;
  var _titleMissing = false;
  var _whyMissing = false;

  /// The texts this edit started from, and what somebody else has put there
  /// since, with their name; both by field.
  late final _base = {..._texts(node)};
  var _others = <String, String>{};
  var _otherName = '';

  static Map<String, String> _texts(RoadmapNode n) => {
    'title': n.title,
    'description': n.description,
    'acceptance': n.acceptance,
  };

  /// An agreed date moves with a reason only.
  bool get _moved =>
      (node.agreement?.agreed ?? false) &&
      _day(_deadline) != _day(node.deadline);

  @override
  void dispose() {
    for (final c in [_title, _description, _acceptance, _why]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Sends what changed; false, with the field saying why, when one is missing.
  Future<bool> save() async {
    final title = _title.text.trim();
    final why = _moved ? _why.text.trim() : null;
    setState(() {
      _titleMissing = title.isEmpty;
      _whyMissing = why != null && why.isEmpty;
    });
    if (_titleMissing || _whyMissing) return false;
    // Only what changed goes out (rv5-PARC-06): an untouched owner who has
    // since left the workspace would otherwise fail the whole save.
    String? changed(String now, String before) => now == before ? null : now;
    final edits = (
      title: changed(title, _base['title']!),
      description: changed(_description.text, _base['description']!),
      status: changed(_status, node.status),
      deadline: changed(_day(_deadline), _day(node.deadline)) == null
          ? null
          : _deadline ?? '',
      acceptance: changed(_acceptance.text.trim(), _base['acceptance']!),
      ownerId: changed(_ownerId ?? '', node.ownerId ?? ''),
    );
    if (edits == _noEdits) return true;
    final written = {
      if (edits.title != null) 'title',
      if (edits.description != null) 'description',
      if (edits.acceptance != null) 'acceptance',
    };
    final api = context.read<Session>().api;
    try {
      await api.updateRoadmapNode(
        node.id,
        title: edits.title,
        description: edits.description,
        status: edits.status,
        deadline: edits.deadline,
        deadlineReason: why,
        acceptance: edits.acceptance,
        ownerId: edits.ownerId,
        completionReason: edits.status == 'done' ? _reason : null,
        base: written.isEmpty ? null : {for (final f in written) f: _base[f]!},
      );
      return true;
    } on ApiException catch (e) {
      if (e.code != 'node_changed') rethrow;
      await _showOthers(api, written);
      return false;
    }
  }

  /// Somebody else changed a text meanwhile: it stands under the field, and
  /// the next save starts from it, so it is replaced on purpose or not at all.
  Future<void> _showOthers(ApiClient api, Set<String> written) async {
    final now = (await api.readRoadmapNode(node.id)).node;
    if (!mounted) return;
    setState(() {
      _otherName = now.editorName ?? '';
      _others = {
        for (final MapEntry(:key, :value) in _texts(now).entries)
          if (written.contains(key) && value != _base[key]) key: value,
      };
      _base.addAll(_others);
    });
  }

  Widget _other(String field, TFn t) {
    final text = _others[field]!;
    return Semantics(
      liveRegion: true,
      child: SelectionArea(
        child: BlockBanner(
          tone: BlockTone.warning,
          message: t(
            text.isEmpty
                ? 'roadmap.clearedMeanwhile'
                : 'roadmap.changedMeanwhile',
            {
              'name': _otherName.isEmpty ? t('roadmap.someone') : _otherName,
              'text': text,
            },
          ),
        ),
      ),
    );
  }

  static const _noEdits = (
    title: null,
    description: null,
    status: null,
    deadline: null,
    acceptance: null,
    ownerId: null,
  );

  void _pickStatus(String? picked) => pickRoadmapDoneStatus(
    context: context,
    node: node,
    current: _status,
    picked: picked,
    reason: _reason,
    loadEvidence: () => context.read<Session>().api.listNodeEvidence(node.id),
    t: context.read<Appearance>().t,
    apply: (next, reason) => setState(() {
      _status = next;
      _reason = reason;
    }),
  );

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Cobalt.space4,
      children: [
        BlockField(
          controller: _title,
          label: t('roadmap.titleLabel'),
          maxLength: 200,
          errorText: _titleMissing ? t('common.fieldRequired') : null,
          onChanged: (_) {
            if (_titleMissing) setState(() => _titleMissing = false);
          },
        ),
        if (_others.containsKey('title')) _other('title', t),
        BlockTextarea(
          controller: _description,
          label: t('roadmap.description'),
        ),
        if (_others.containsKey('description')) _other('description', t),
        BlockField(
          key: const Key('acceptance-field'),
          controller: _acceptance,
          label: t('roadmap.acceptanceHint'),
        ),
        if (_others.containsKey('acceptance')) _other('acceptance', t),
        if (widget.members case final members?) _ownerPicker(members, t),
        BlockSelect<String>(
          key: const Key('status-picker'),
          label: t('roadmap.statusLabel'),
          value: _status,
          options: [
            for (final s in _nextStatuses.keys)
              if (s == node.status || _nextStatuses[node.status]!.contains(s))
                (value: s, label: t('roadmap.status.$s')),
          ],
          onChanged: _pickStatus,
        ),
        _deadlinePicker(context, t),
        if (_moved)
          BlockField(
            key: const Key('deadline-why'),
            controller: _why,
            label: t('deadline.whyMove'),
            maxLength: 500,
            errorText: _whyMissing ? t('deadline.whyNeeded') : null,
            onChanged: (_) {
              if (_whyMissing) setState(() => _whyMissing = false);
            },
          ),
      ],
    );
  }

  Widget _ownerPicker(List<WorkspaceMember> members, TFn t) {
    final owner = node.ownerId;
    return BlockSelect<String?>(
      key: const Key('owner-picker'),
      label: t('roadmap.owner'),
      value: _ownerId,
      options: [
        // Without an owner of its own the task keeps the one above it.
        (
          value: null,
          label: owner == null
              ? roadmapOwnerLabel(t, node, widget.inheritedOwner) ??
                    t('roadmap.ownerNone')
              : t('roadmap.ownerNone'),
        ),
        // One who left the workspace stays named until someone else is picked.
        if (owner != null && !members.any((m) => m.userId == owner))
          (
            value: owner,
            label: node.ownerName.isEmpty
                ? t('roadmap.someone')
                : node.ownerName,
          ),
        for (final m in members) (value: m.userId, label: m.username),
      ],
      onChanged: (v) => setState(() => _ownerId = v),
    );
  }

  Widget _deadlinePicker(BuildContext context, TFn t) {
    final theme = Theme.of(context);
    // Cleared is '' (the API's remove value), not null.
    final day = _day(_deadline);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Cobalt.space1,
      children: [
        Text(t('roadmap.deadline'), style: theme.textTheme.labelMedium),
        if (node.agreement?.maySet ?? true)
          Row(
            children: [
              BlockButton(
                label: day.isEmpty ? t('roadmap.setDeadline') : day,
                icon: Icons.event_outlined,
                size: BlockButtonSize.sm,
                variant: BlockButtonVariant.secondary,
                onPressed: _pickDeadline,
              ),
              if (day.isNotEmpty) ...[
                const SizedBox(width: Cobalt.space2),
                BlockIconButton(
                  icon: Icons.event_busy,
                  tooltip: t('roadmap.clearDeadline'),
                  onPressed: () => setState(() => _deadline = ''),
                ),
              ],
            ],
          )
        else
          Text(t('deadline.notYours'), style: theme.textTheme.bodySmall),
      ],
    );
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    // Match the label's calendar day even when the stored instant falls on a
    // different day in this time zone.
    final initial =
        DateTime.tryParse(_day(_deadline)) ?? now.add(const Duration(days: 7));
    final first = DateTime(now.year - 2);
    final last = DateTime(now.year + 3, 12, 31);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: initial.isBefore(first) ? initial : first,
      lastDate: initial.isAfter(last) ? initial : last,
    );
    if (picked == null || !mounted) return;
    // Encode the chosen day as noon UTC, as the API does.
    setState(
      () => _deadline = DateTime.utc(
        picked.year,
        picked.month,
        picked.day,
        12,
      ).toIso8601String(),
    );
  }
}
