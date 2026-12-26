import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../session/appearance.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';
import 'audience_selector.dart';
import 'commit_basis.dart';

class CommitFormResult {
  CommitFormResult(this.name, this.audience, this.summary, this.note);

  final String name;
  final String audience;
  final String summary;
  final String note;
}

/// The Commit form as a modal **body** on the shared block chrome:
/// [showVersionsCommit] hands it to `showBlockModal` and sends it from the
/// footer.
class VersionsCommitForm extends StatefulWidget {
  const VersionsCommitForm({
    super.key,
    required this.prdId,
    required this.initialAudience,
    required this.carryCounts,
  });

  final String prdId;
  final String initialAudience;

  /// The open items a commit would carry, per audience: the notice follows the
  /// audience chosen in the form, not the one it opened on.
  final Map<String, int> carryCounts;

  @override
  State<VersionsCommitForm> createState() => VersionsCommitFormState();
}

class VersionsCommitFormState extends State<VersionsCommitForm> {
  late final TextEditingController _name;
  late final TextEditingController _summary;
  late final TextEditingController _note;
  late String _audience;
  bool _nameMissing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController();
    _summary = TextEditingController();
    _note = TextEditingController();
    _audience = widget.initialAudience;
  }

  @override
  void dispose() {
    _name.dispose();
    _summary.dispose();
    _note.dispose();
    super.dispose();
  }

  /// False, with the name field saying why, when the version has no name; the
  /// confirm button asks before it closes the modal.
  bool validate() {
    final missing = _name.text.trim().isEmpty;
    setState(() => _nameMissing = missing);
    return !missing;
  }

  /// Whether the dialog is still the one on top.
  bool get open => mounted && (ModalRoute.of(context)?.isCurrent ?? false);

  /// Runs [write] on what is typed; false, with the reason shown, when it
  /// fails.
  Future<bool> send(Future<void> Function(CommitFormResult form) write) async {
    setState(() => _error = null);
    try {
      await write(_result());
      return true;
    } on Object catch (e) {
      if (mounted) {
        final t = context.read<Appearance>().t;
        setState(() => _error = localizedError(e, t));
      }
      return false;
    }
  }

  CommitFormResult _result() => CommitFormResult(
    _name.text.trim(),
    _audience,
    _summary.text.trim(),
    _note.text.trim(),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        CommitBasis(prdId: widget.prdId),
        BlockField(
          label: l10n.t('versions.nameLabel'),
          controller: _name,
          maxLength: 200,
          textInputAction: TextInputAction.next,
          errorText: _nameMissing ? l10n.t('versions.nameRequired') : null,
          onChanged: (_) {
            if (_nameMissing) setState(() => _nameMissing = false);
          },
        ),
        const SizedBox(height: Cobalt.space4),
        BlockSelect<String>(
          label: l10n.t('versions.audienceLabel'),
          value: _audience,
          options: [
            for (final a in versionAudiences)
              (value: a, label: l10n.t('versions.audience.$a')),
          ],
          onChanged: (v) => setState(() => _audience = v ?? _audience),
        ),
        const SizedBox(height: Cobalt.space4),
        BlockTextarea(
          label: l10n.t('versions.summaryLabel'),
          controller: _summary,
          maxLength: 2000,
          minLines: 2,
          maxLines: 5,
        ),
        const SizedBox(height: Cobalt.space4),
        BlockTextarea(
          key: const Key('commit-note'),
          label: l10n.t('versions.noteLabel'),
          controller: _note,
          maxLength: 2000,
          minLines: 2,
          maxLines: 5,
        ),
        if ((widget.carryCounts[_audience] ?? 0) > 0) ...[
          const SizedBox(height: Cobalt.space4),
          BlockBanner(
            tone: BlockTone.info,
            message: l10n.t('versions.carryInfo', {
              'n': widget.carryCounts[_audience],
            }),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: Cobalt.space4),
          Semantics(liveRegion: true, child: BlockBanner(message: _error!)),
        ],
      ],
    );
  }
}

/// Opens the Commit modal and closes it once [write] has succeeded; a refused
/// commit keeps it open with everything typed and the reason. Whether a
/// version was committed.
Future<bool> showVersionsCommit({
  required BuildContext context,
  required String prdId,
  required String initialAudience,
  required Map<String, int> carryCounts,
  required Future<void> Function(CommitFormResult form) write,
}) async {
  final formKey = GlobalKey<VersionsCommitFormState>();
  final t = context.read<Appearance>().t;
  final navigator = Navigator.of(context, rootNavigator: true);
  final busy = ValueNotifier(false);
  // Closing the dialog does not stop a commit under way: it still counts.
  Future<bool>? sending;
  Future<void> confirm() async {
    final form = formKey.currentState;
    if (form == null || busy.value || !form.validate()) return;
    busy.value = true;
    sending = form.send(write);
    final sent = await sending!;
    busy.value = false;
    if (sent && form.open) navigator.pop(true);
  }

  final done = await showBlockModal<bool>(
    context: context,
    title: t('versions.commitTitle'),
    body: VersionsCommitForm(
      key: formKey,
      prdId: prdId,
      initialAudience: initialAudience,
      carryCounts: carryCounts,
    ),
    footer: [
      BlockButton(
        label: t('common.cancel'),
        variant: BlockButtonVariant.secondary,
        onPressed: navigator.pop,
      ),
      ValueListenableBuilder(
        valueListenable: busy,
        builder: (_, sending, _) => BlockButton(
          key: const Key('commit-confirm'),
          label: t('versions.commitNow'),
          icon: Icons.verified_outlined,
          busy: sending,
          onPressed: sending ? null : confirm,
        ),
      ),
    ],
  );
  return done ?? await sending ?? false;
}
