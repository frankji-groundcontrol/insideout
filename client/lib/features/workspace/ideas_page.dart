import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_form.dart';
import '../../theme/block_modal.dart';
import '../../theme/block_state.dart';
import '../../widgets/guarded_action.dart';
import 'ideas_wall.dart';

/// The server's limit for an idea's title.
const _titleMax = 200;

/// A longer thought is cut to this for its title and goes whole into the text.
const _titleCut = 80;

/// The title of a captured [text]: all of it, or its first sentence, or as many
/// words as fit.
String _titleOf(String text) {
  if (text.runes.length <= _titleCut) return text;
  final sentence = RegExp(
    r'^(.{8,78}?(?:[!?](?=\s)|(?=\.\s)|[！？]|(?=。)))',
  ).stringMatch(text);
  if (sentence != null) return sentence;
  final cut = String.fromCharCodes(text.runes.take(_titleCut - 1));
  final space = cut.lastIndexOf(' ');
  return '${(space > _titleCut ~/ 2 ? cut.substring(0, space) : cut).trimRight()}…';
}

class IdeasPage extends StatefulWidget {
  const IdeasPage({super.key, required this.workspaceId});

  final String workspaceId;

  @override
  State<IdeasPage> createState() => _IdeasPageState();
}

class _IdeasPageState extends State<IdeasPage> {
  late Future<List<Idea>> _future;
  final _capture = TextEditingController();
  final _captureFocus = FocusNode();
  final _scroll = ScrollController();
  late final LoopFocus _focus = context.read<LoopFocus>();
  String? _workspaceTitle;
  var _lastPulse = 0;
  var _capturing = false;
  var _converting = false;
  var _captured = 0; // how many were captured here

  /// The dock's Capture/Ideas tap while this wall is on screen (FE-08): back
  /// to the top, into the capture field. The counter filters other notices.
  void _onIdeasPulse() {
    if (_focus.ideasPulse == _lastPulse || !mounted) return;
    _lastPulse = _focus.ideasPulse;
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _captureFocus.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    _lastPulse = _focus.ideasPulse;
    _focus
      ..rememberWorkspace(widget.workspaceId)
      ..addListener(_onIdeasPulse);
    _future = context.read<Session>().api.listIdeas(widget.workspaceId);
    _loadWorkspaceTitle();
    _seedProject();
  }

  Future<void> _loadWorkspaceTitle() async {
    try {
      final ws = await context.read<Session>().api.getWorkspace(
        widget.workspaceId,
      );
      if (mounted) setState(() => _workspaceTitle = ws.title);
    } catch (_) {}
  }

  Future<void> _seedProject() async {
    final focus = context.read<LoopFocus>();
    if (focus.projectFor(widget.workspaceId) != null) return;
    try {
      final projects = await context.read<Session>().api.listProjects(
        widget.workspaceId,
      );
      if (!mounted ||
          focus.projectFor(widget.workspaceId) != null ||
          projects.isEmpty) {
        return;
      }
      focus.rememberProject(projects.first.id, workspaceId: widget.workspaceId);
    } catch (_) {}
  }

  @override
  void dispose() {
    _focus.removeListener(_onIdeasPulse);
    _captureFocus.dispose();
    _scroll.dispose();
    _capture.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    // Block body on purpose: `() => _future = …` returns the Future, which
    // the framework flags ("setState() callback argument returned a Future").
    setState(() {
      _future = context.read<Session>().api.listIdeas(widget.workspaceId);
    });
  }

  Future<void> _captureNow() async {
    final text = _capture.text.trim();
    if (text.isEmpty || _capturing) return;
    final title = _titleOf(text);
    setState(() => _capturing = true);
    // 4.2: on failure the SnackBar shows and the typed text stays in the
    // field for a retry — only a successful write clears it.
    final ok = await guardWrite(
      context,
      () => context.read<Session>().api.createIdea(
        widget.workspaceId,
        title,
        title == text ? '' : text,
      ),
    );
    if (!mounted) return;
    setState(() => _capturing = false);
    if (!ok) return;
    // What was typed meanwhile is the next idea.
    if (_capture.text.trim() == text) _capture.clear();
    _captured++;
    await _reload();
  }

  // USER-09: drop is a terminal action on a one-tap menu item — confirm
  // with the translated prompt before the card disappears for good.
  Future<void> _drop(Idea idea) async {
    final t = context.read<Appearance>().t;
    final ok = await showBlockConfirm(
      context: context,
      title: t('common.confirmTitle'),
      message: t('idea.dropConfirm'),
      confirmText: t('idea.drop'),
      danger: true,
    );
    if (!ok || !mounted) return;
    final done = await guardWrite(
      context,
      () => context.read<Session>().api.dropIdea(idea.id),
    );
    if (done && mounted) await _reload();
  }

  Future<void> _edit(Idea idea) async {
    final t = context.read<Appearance>().t;
    final api = context.read<Session>().api;
    final values = await showBlockForm(
      context: context,
      title: t('common.edit'),
      confirmLabel: t('common.save'),
      fields: [
        BlockFormField(
          label: t('idea.titlePlaceholder'),
          initial: idea.title,
          required: true,
          maxLength: _titleMax,
        ),
        BlockFormField(
          label: t('idea.contentPlaceholder'),
          initial: idea.content,
          multiline: true,
        ),
      ],
      onSubmit: (values) =>
          api.updateIdea(idea.id, title: values[0].trim(), content: values[1]),
    );
    if (values != null && mounted) await _reload();
  }

  Future<void> _convert(Idea idea) async {
    if (_converting) return;
    _converting = true;
    // 4.2: on failure the guard shows the error and the idea card stays as-is,
    // so retrying is safe.
    await guardWrite(context, () async {
      // The minted conversation coaches in the app's language.
      final ids = await context.read<Session>().api.convertIdea(
        idea.id,
        locale: context.read<Appearance>().locale,
      );
      final prdId = ids['prdId'];
      if (prdId != null && mounted) {
        context.read<LoopFocus>().rememberPrd(prdId);
        context.go('/prd/$prdId');
      }
    });
    _converting = false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return AppScaffold(
      body: FutureBuilder<List<Idea>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) return readGate(snap, _reload);
          return IdeasWall(
            workspaceId: widget.workspaceId,
            workspaceTitle: _workspaceTitle,
            ideas: snap.data!,
            capture: _capture,
            captureFocus: _captureFocus,
            scroll: _scroll,
            capturing: _capturing,
            captured: _captured,
            onCapture: _captureNow,
            onEdit: _edit,
            onDrop: _drop,
            onConvert: _convert,
            onOpenPrd: (idea) {
              if (idea.prdId == null) return;
              context.read<LoopFocus>().rememberPrd(idea.prdId!);
              context.go('/prd/${idea.prdId}');
            },
            emptyLabel: l10n.t('idea.empty'),
          );
        },
      ),
    );
  }
}
