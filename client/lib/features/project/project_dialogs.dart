import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';

typedef ProjectEdit = ({
  String title,
  String description,
  String status,
  String ownerId,
});

/// The edit-project modal; true once [onSave] wrote it. [members] adds the
/// owner picker (admins only: only they may hand a project over); ownerId ''
/// is no owner.
Future<bool> showProjectEdit(
  BuildContext context,
  Project data, {
  required Future<void> Function(ProjectEdit edit) onSave,
  List<WorkspaceMember>? members,
}) {
  final t = context.read<Appearance>().t;
  final titleCtrl = TextEditingController(text: data.title);
  final descCtrl = TextEditingController(text: data.description);
  var status = data.status;
  var ownerId = data.ownerId ?? '';
  return _showSaving(
    context,
    title: t('project.edit'),
    confirm: t('common.save'),
    required: titleCtrl,
    onSave: () => onSave((
      title: titleCtrl.text.trim(),
      description: descCtrl.text,
      status: status,
      ownerId: ownerId,
    )),
    fields: (missing, setLocal) => [
      BlockField(
        controller: titleCtrl,
        label: t('project.namePlaceholder'),
        maxLength: 200,
        errorText: missing,
      ),
      const SizedBox(height: Cobalt.space4),
      BlockTextarea(
        controller: descCtrl,
        label: t('project.descPlaceholder'),
        maxLength: 2000,
      ),
      const SizedBox(height: Cobalt.space4),
      BlockSelect<String>(
        label: t('project.statusLabel'),
        value: status,
        options: [
          for (final s in const [
            'planning',
            'active',
            'paused',
            'done',
            'archived',
          ])
            (value: s, label: t('project.status.$s')),
        ],
        onChanged: (v) => setLocal(() => status = v ?? status),
      ),
      if (members != null) ...[
        const SizedBox(height: Cobalt.space4),
        BlockSelect<String>(
          key: const Key('project-owner-picker'),
          label: t('project.ownerLabel'),
          // An owner who left the workspace reads as none until changed.
          value: members.any((m) => m.userId == ownerId) ? ownerId : '',
          options: [
            (value: '', label: t('project.noOwner')),
            for (final m in members) (value: m.userId, label: m.username),
          ],
          onChanged: (v) => setLocal(() => ownerId = v ?? ownerId),
        ),
      ],
    ],
  );
}

/// The delete-project confirm; true only when the user confirmed.
Future<bool> showProjectDelete(BuildContext context) {
  final t = context.read<Appearance>().t;
  return showBlockConfirm(
    context: context,
    title: t('project.delete'),
    message: t('project.deleteConfirm'),
    confirmText: t('common.delete'),
    danger: true,
  );
}

/// The post-an-update modal; true once [onPost] wrote it.
Future<bool> showProjectAddUpdate(
  BuildContext context, {
  required Future<void> Function(String kind, String content) onPost,
}) {
  final t = context.read<Appearance>().t;
  final content = TextEditingController();
  var kind = 'note';
  return _showSaving(
    context,
    title: t('project.addUpdate'),
    confirm: t('project.post'),
    required: content,
    onSave: () => onPost(kind, content.text.trim()),
    fields: (missing, setLocal) => [
      BlockSelect<String>(
        value: kind,
        options: [
          for (final k in const ['progress', 'blocker', 'note'])
            (value: k, label: t('project.updateKind.$k')),
        ],
        onChanged: (v) => setLocal(() => kind = v ?? kind),
      ),
      const SizedBox(height: Cobalt.space4),
      BlockTextarea(
        controller: content,
        label: t('project.updatePlaceholder'),
        maxLength: 5000,
        errorText: missing,
      ),
    ],
  );
}

/// The same promise as showBlockForm, for a dialog with a picker in it: it
/// closes once [onSave] succeeded, is busy while it runs, and otherwise stays
/// with everything typed and says why. [required] may not be blank.
///
/// The controllers are not disposed: the closing dialog still shows them.
Future<bool> _showSaving(
  BuildContext context, {
  required String title,
  required String confirm,
  required TextEditingController required,
  required Future<void> Function() onSave,
  required List<Widget> Function(String? missing, StateSetter setLocal) fields,
}) async {
  final t = context.read<Appearance>().t;
  final navigator = Navigator.of(context, rootNavigator: true);
  final busy = ValueNotifier(false);
  // Closing the dialog does not stop a write under way: its result still counts.
  Future<bool>? sending;
  BuildContext? form;
  late StateSetter rebuild;
  String? missing;
  String? error;

  void show(VoidCallback change) {
    if (form?.mounted ?? false) rebuild(change);
  }

  Future<bool> send() async {
    try {
      await onSave();
      return true;
    } on Object catch (e) {
      show(() => error = localizedError(e, t));
      return false;
    }
  }

  Future<void> save() async {
    if (busy.value) return;
    final blank = required.text.trim().isEmpty;
    show(() {
      missing = blank ? t('common.fieldRequired') : null;
      error = null;
    });
    if (blank) return;
    busy.value = true;
    sending = send();
    final sent = await sending!;
    busy.value = false;
    final open = form;
    if (!sent || open == null || !open.mounted) return;
    if (ModalRoute.of(open)?.isCurrent ?? false) navigator.pop(true);
  }

  final saved = await showBlockModal<bool>(
    context: context,
    title: title,
    body: StatefulBuilder(
      builder: (ctx, setLocal) {
        form = ctx;
        rebuild = setLocal;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...fields(missing, setLocal),
            if (error case final String why) ...[
              const SizedBox(height: Cobalt.space4),
              Semantics(liveRegion: true, child: BlockBanner(message: why)),
            ],
          ],
        );
      },
    ),
    footer: [
      BlockButton(
        label: t('common.cancel'),
        variant: BlockButtonVariant.secondary,
        onPressed: () => navigator.pop(false),
      ),
      ValueListenableBuilder(
        valueListenable: busy,
        builder: (_, sending, _) => BlockButton(
          label: confirm,
          busy: sending,
          onPressed: sending ? null : save,
        ),
      ),
    ],
  );
  return (saved ?? false) || (await sending ?? false);
}
