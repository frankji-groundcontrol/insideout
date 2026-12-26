import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../session/appearance.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';
import '../../widgets/write_dialog.dart';

/// What the edit-project dialog sends; ownerId '' is no owner.
typedef ProjectEdits = ({
  String title,
  String description,
  String status,
  String ownerId,
});

/// The edit-project modal; the page owns the write ([save]). True once it
/// succeeded: until then the dialog stays with everything typed. [members]
/// adds the owner picker (admins only: only they may hand a project over).
Future<bool> showProjectEdit(
  BuildContext context,
  Project data, {
  List<WorkspaceMember>? members,
  required Future<void> Function(ProjectEdits edits) save,
}) {
  final t = context.read<Appearance>().t;
  // Not disposed: the closing animation still shows the fields.
  final titleCtrl = TextEditingController(text: data.title);
  final descCtrl = TextEditingController(text: data.description);
  final missing = ValueNotifier(false);
  var status = data.status;
  var ownerId = data.ownerId ?? '';
  return showWriteDialog(
    context: context,
    title: t('project.edit'),
    confirmLabel: t('common.save'),
    write: () async {
      final title = titleCtrl.text.trim();
      missing.value = title.isEmpty;
      if (title.isEmpty) return false;
      await save((
        title: title,
        description: descCtrl.text,
        status: status,
        ownerId: ownerId,
      ));
      return true;
    },
    body: StatefulBuilder(
      builder: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Cobalt.space4,
        children: [
          ValueListenableBuilder(
            valueListenable: missing,
            builder: (_, blank, _) => BlockField(
              controller: titleCtrl,
              label: t('project.namePlaceholder'),
              maxLength: 200,
              errorText: blank ? t('common.fieldRequired') : null,
              onChanged: (_) => missing.value = false,
            ),
          ),
          BlockTextarea(
            controller: descCtrl,
            label: t('project.descPlaceholder'),
            maxLength: 2000,
          ),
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
          if (members != null)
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
      ),
    ),
  );
}

/// The delete-project confirm, naming it and how many [tasks] go with it (null
/// when that is not known); true only when the user confirmed.
Future<bool> showProjectDelete(BuildContext context, String title, int? tasks) {
  final t = context.read<Appearance>().t;
  return showBlockConfirm(
    context: context,
    title: t('project.delete'),
    message: t(
      switch (tasks) {
        null || 0 => 'project.deleteConfirm',
        1 => 'project.deleteConfirmOne',
        _ => 'project.deleteConfirmMany',
      },
      {'title': title, 'n': tasks},
    ),
    confirmText: t('common.delete'),
    danger: true,
  );
}

/// The post-an-update modal; the page owns the write ([post]) of the kind and
/// the trimmed text. True once it succeeded.
Future<bool> showProjectAddUpdate(
  BuildContext context, {
  required Future<void> Function(String kind, String content) post,
}) {
  final t = context.read<Appearance>().t;
  // Not disposed: the closing animation still shows the field.
  final content = TextEditingController();
  final missing = ValueNotifier(false);
  var kind = 'note';
  return showWriteDialog(
    context: context,
    title: t('project.addUpdate'),
    confirmLabel: t('project.post'),
    write: () async {
      final text = content.text.trim();
      missing.value = text.isEmpty;
      if (text.isEmpty) return false;
      await post(kind, text);
      return true;
    },
    body: StatefulBuilder(
      builder: (ctx, setLocal) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Cobalt.space4,
        children: [
          BlockSelect<String>(
            value: kind,
            options: [
              for (final k in const ['progress', 'blocker', 'note'])
                (value: k, label: t('project.updateKind.$k')),
            ],
            onChanged: (v) => setLocal(() => kind = v ?? kind),
          ),
          ValueListenableBuilder(
            valueListenable: missing,
            builder: (_, blank, _) => BlockTextarea(
              controller: content,
              label: t('project.updatePlaceholder'),
              maxLength: 5000,
              errorText: blank ? t('common.fieldRequired') : null,
              onChanged: (_) => missing.value = false,
            ),
          ),
        ],
      ),
    ),
  );
}
