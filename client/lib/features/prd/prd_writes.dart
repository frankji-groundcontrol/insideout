import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../api/client.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_form.dart';
import '../../theme/block_modal.dart';
import '../../widgets/guarded_action.dart';
import 'prd_build_flow.dart';
import 'prd_editors.dart';
import 'snapshot_flow.dart';

/// What the PRD page writes. Whatever records, sends on or decides about the
/// PRD saves first, so it is about the text on the screen; it stops where an
/// edit could not be saved, and the page goes to that edit.
mixin PrdWrites<T extends StatefulWidget> on State<T> {
  String get prdId;
  Prd? get prd;
  bool get canEdit;

  /// Shows a PRD the server sent back.
  void showPrd(Prd fresh);

  final editors = PrdEditors();

  /// Where a save that left an edit out takes the person.
  final places = {
    for (final key in [PrdEditors.titleKey, ...prdSectionKeys])
      key: GlobalKey(),
  };

  bool saving = false;

  /// Something was saved in this visit, so the page says "Saved".
  bool savedOnce = false;
  bool drafting = false; // the roadmap

  /// The status on its way to the server.
  String? moving;
  bool _asking = false;

  /// Why they reject it, kept while a refused decision is made again.
  String _reason = '';
  Future<bool>? _running;

  ApiClient get _api => context.read<Session>().api;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_saveKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_saveKey);
    super.dispose();
  }

  /// Ctrl+S or Cmd+S, wherever the cursor is. Taken without edits too, or the
  /// browser offers to save the web page.
  bool _saveKey(KeyEvent e) {
    final keys = HardwareKeyboard.instance;
    const save = LogicalKeyboardKey.keyS;
    if (!canEdit ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        !(const SingleActivator(save, control: true).accepts(e, keys) ||
            const SingleActivator(save, meta: true).accepts(e, keys))) {
      return false;
    }
    saveEdits();
    return true;
  }

  /// Saves what the person changed; without a change there is no request.
  /// False when some of it is not saved: the page has said why.
  Future<bool> saveEdits({bool titleOnly = false}) async {
    if (!await _store(sections: !titleOnly)) return false;
    final held = editors.held
        .where((key) => !titleOnly || key == PrdEditors.titleKey)
        .firstOrNull;
    if (held != null) _pointAt(held);
    return held == null;
  }

  /// Before a message goes out, so the coach reads what the person wrote.
  /// Sections in conflict stay out of it, and so does the title.
  Future<bool> saveForCoach() async {
    if (!await _store(title: false)) return false;
    final held = editors.held.where(
      (key) =>
          key != PrdEditors.titleKey && !editors.conflicts.containsKey(key),
    );
    if (held.isNotEmpty) _pointAt(held.first);
    return held.isEmpty;
  }

  /// One save at a time: a second waits, and then has nothing left to send.
  Future<bool> _store({bool title = true, bool sections = true}) async {
    while (_running != null) {
      await _running;
    }
    if (!mounted) return false;
    if (!(title && editors.editedTitle != null) &&
        !(sections && editors.edited.isNotEmpty)) {
      return true;
    }
    setState(() => saving = true);
    final done = await (_running = guardWrite(
      context,
      () => _sendEdits(title: title, sections: sections),
    ));
    _running = null;
    if (!mounted) return false;
    setState(() {
      saving = false;
      savedOnce |= done;
    });
    return done;
  }

  /// Sends the edits, after a look at the stored PRD: text changed there
  /// meanwhile waits for the person's choice instead of being replaced.
  Future<void> _sendEdits({required bool title, required bool sections}) async {
    final api = _api;
    showPrd(await api.getPrd(prdId));
    if (!mounted) return;
    final held = editors.held.toSet();
    final newTitle = title && !held.contains(PrdEditors.titleKey)
        ? editors.editedTitle
        : null;
    final mine = {
      if (sections)
        for (final e in editors.edited.entries)
          if (!held.contains(e.key)) e.key: e.value,
    };
    if (newTitle == null && mine.isEmpty) return;
    editors.sending = {...mine, PrdEditors.titleKey: ?newTitle};
    try {
      showPrd(
        await api.updatePrd(
          prdId,
          title: newTitle,
          sections: mine.isEmpty ? null : mine,
        ),
      );
    } finally {
      editors.sending = const {};
    }
  }

  /// Says why the edit of [key] is not saved, and goes there.
  void _pointAt(String key) {
    final t = context.read<Appearance>().t;
    final section = _name(key);
    final why = editors.conflicts.containsKey(key)
        ? t('prd.held.changed', {'section': section})
        : editors.length(key) == 0
        ? t('prd.held.noTitle')
        : t('prd.held.tooLong', {
            'section': section,
            'n': editors.length(key),
            'max': PrdEditors.limit(key),
          });
    _tell(why, key);
  }

  String _name(String key) => context.read<Appearance>().t(
    key == PrdEditors.titleKey ? 'prd.titleName' : 'prd.sections.$key',
  );

  /// Whether the text is no longer the one they [read]: says where, and goes
  /// there.
  bool _changedSince(Map<String, String> read) {
    final now = editors.texts;
    final keys = [
      for (final key in read.keys)
        if (now[key] != read[key]) key,
    ];
    if (keys.isEmpty) return false;
    final t = context.read<Appearance>().t;
    final names = keys.map((key) => '“${_name(key)}”').join(', ');
    _tell(t('prd.changedSince', {'sections': names}), keys.first);
    return true;
  }

  void _tell(String why, String key) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(why)));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = places[key]!.currentContext;
      if (at != null) Scrollable.ensureVisible(at, alignment: 0.3);
    });
  }

  /// Shows what is stored now; what the person is still editing stays. A failed
  /// read is made up for by the next.
  Future<void> refreshPrd() async {
    try {
      showPrd(await _api.getPrd(prdId));
    } catch (_) {}
  }

  Future<void> snapshot() async {
    if (!await saveEdits() || !mounted) return;
    await showSnapshotRevision(context, prdId: prdId, onCreated: refreshPrd);
  }

  Future<void> buildRoadmap() async {
    if (drafting) return;
    setState(() => drafting = true);
    Map<String, dynamic>? tree;
    if (await saveEdits() && mounted) tree = await draftRoadmap(context, prdId);
    if (!mounted) return;
    setState(() => drafting = false);
    if (tree != null) await applyDraftedRoadmap(context, prdId, tree);
  }

  Future<void> setStatus(String status) async {
    if (_asking || moving != null) return;
    _asking = true;
    // An admin decides about the text in front of them. Saving their own edits
    // first brings in what others wrote meanwhile.
    final read = const {'approved', 'rejected'}.contains(status)
        ? editors.texts
        : const <String, String>{};
    final go =
        await saveEdits() &&
        mounted &&
        !_changedSince(read) &&
        await _sure(status) &&
        mounted &&
        !_changedSince(read); // the question stood open meanwhile
    _asking = false;
    if (!go || !mounted) return;
    setState(() => moving = status);
    final done = await guardWrite(
      context,
      () async => showPrd(
        status == 'rejected'
            ? await _api.rejectPrd(prdId, _reason, prd?.updatedAt)
            : await _api.updatePrdStatus(
                prdId,
                status,
                read.isEmpty ? null : prd?.updatedAt,
              ),
      ),
      failedKey: 'prd.moveFailed',
    );
    if (!mounted) return;
    setState(() => moving = null);
    if (done) return;
    await refreshPrd(); // someone may have changed or moved it meanwhile
    if (mounted) _changedSince(read);
  }

  Future<bool> _askReason() async {
    final t = context.read<Appearance>().t;
    final values = await showBlockForm(
      context: context,
      title: t('prd.rejectTitle'),
      confirmLabel: t('prd.reject'),
      fields: [
        BlockFormField(
          label: t('prd.rejectReason'),
          initial: _reason,
          multiline: true,
          required: true,
          maxLength: 500, // api/prd_status.go maxRejectReason
        ),
      ],
    );
    if (values != null) _reason = values.first.trim();
    return values != null;
  }

  /// Asks why a PRD is rejected, before one with empty sections goes to review,
  /// and before a new review ends an approval.
  Future<bool> _sure(String status) async {
    if (status == 'rejected') return _askReason();
    if (status != 'reviewing') return true;
    final t = context.read<Appearance>().t;
    final approved = prd?.status == 'approved';
    final empty = [
      for (final key in prdSectionKeys)
        if ((prd?.sections[key] ?? '').trim().isEmpty)
          '• ${t('prd.sections.$key')}',
    ];
    if (!approved && empty.isEmpty) return true;
    return showBlockConfirm(
      context: context,
      title: t('prd.requestReview'),
      message: approved
          ? t('prd.reviewAgain')
          : '${t('prd.reviewEmpty')}\n\n${empty.join('\n')}',
      confirmText: t('prd.requestReview'),
    );
  }
}
