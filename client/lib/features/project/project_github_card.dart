import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../api/download_stub.dart'
    if (dart.library.ui_web) '../../api/download_web.dart';
import '../../api/errors_l10n.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../../widgets/guarded_action.dart';

/// The GitHub sync card on the Evidence page: link a repo, then pull its
/// commits onto the timeline. The page owns the [repo] controller (it seeds
/// it from the loaded project) and reloads itself through [onChanged].
class ProjectGithubCard extends StatefulWidget {
  const ProjectGithubCard({
    super.key,
    required this.projectId,
    required this.repo,
    required this.onChanged,
  });

  final String projectId;
  final TextEditingController repo;
  final Future<void> Function() onChanged;

  @override
  State<ProjectGithubCard> createState() => _ProjectGithubCardState();
}

class _ProjectGithubCardState extends State<ProjectGithubCard> {
  /// Why the address was not saved, under the field that holds it.
  String? _error;
  var _saving = false;
  var _syncing = false;

  Future<void> _save() async {
    final api = context.read<Session>().api;
    final t = context.read<Appearance>().t;
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final repo = widget.repo.text.trim();
      await api.setRepo(widget.projectId, repo);
      messenger.showSnackBar(
        SnackBar(
          content: Text(t(repo.isEmpty ? 'github.removed' : 'github.saved')),
        ),
      );
      if (mounted) await widget.onChanged();
    } on Object catch (e) {
      if (mounted) setState(() => _error = localizedError(e, t));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sync() async {
    final api = context.read<Session>().api;
    final t = context.read<Appearance>().t;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _syncing = true);
    await guardWrite(context, () async {
      final result = await api.syncGithub(widget.projectId);
      final count = result['added'] ?? result['count'] ?? 0;
      messenger.hideCurrentSnackBar(); // "Repository saved" has been read
      messenger.showSnackBar(
        SnackBar(content: Text(t('github.synced', {'count': count}))),
      );
    }, failedKey: 'github.syncFailed');
    if (mounted) setState(() => _syncing = false);
  }

  /// Saves the guide as a file on the web, copies it elsewhere (PARB-11).
  Future<void> _guide(BuildContext context, Appearance l10n) async {
    final api = context.read<Session>().api;
    final messenger = ScaffoldMessenger.of(context);
    await guardWrite(context, () async {
      final text = await api.getGuide(widget.projectId);
      if (downloadTextFile('insideout.yaml', text, mime: 'text/yaml')) return;
      await Clipboard.setData(ClipboardData(text: text));
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.t('github.guideCopied'))),
      );
    }, failedKey: 'github.guideFailed');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return FieldCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.t('github.title'), style: theme.textTheme.titleMedium),
          const SizedBox(height: Cobalt.space2),
          Text(l10n.t('github.guideHint'), style: theme.textTheme.bodySmall),
          const SizedBox(height: Cobalt.space3),
          BlockField(
            controller: widget.repo,
            label: l10n.t('github.placeholder'),
            errorText: _error,
          ),
          const SizedBox(height: Cobalt.space3),
          Wrap(
            spacing: Cobalt.space2,
            runSpacing: Cobalt.space2,
            children: [
              BlockButton(
                label: l10n.t('github.save'),
                variant: BlockButtonVariant.secondary,
                busy: _saving,
                onPressed: _saving ? null : _save,
              ),
              BlockButton(
                label: l10n.t('github.sync'),
                icon: Icons.sync,
                variant: BlockButtonVariant.secondary,
                busy: _syncing,
                onPressed: _syncing ? null : _sync,
              ),
              BlockButton(
                label: l10n.t('github.guide'),
                icon: Icons.download_outlined,
                variant: BlockButtonVariant.secondary,
                onPressed: () => _guide(context, l10n),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
