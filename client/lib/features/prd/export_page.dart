import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/loop_focus.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_field.dart';
import '../../theme/block_selectable.dart';
import '../../theme/cobalt.dart';
import '../../theme/block_state.dart';
import '../../theme/field_card.dart';
import '../access/ask_access.dart';
import '../../api/download_stub.dart'
    if (dart.library.ui_web) '../../api/download_web.dart';

import 'audience_selector.dart';
import 'history_access.dart';
import 'print_preview_text.dart';

/// The PRD's title as a file name; characters a file system refuses become
/// spaces.
String exportFileName(String title, String extension) {
  final safe = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceFirst(RegExp(r'^[. ]+'), '')
      .trim();
  // By code point, so an emoji is never cut in half.
  final short = String.fromCharCodes(safe.runes.take(80)).trim();
  return '${short.isEmpty ? 'prd' : short}.$extension';
}

class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.prdId});

  final String prdId;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  String format = 'markdown';
  String? audience;
  late Future<Prd> _prd;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// First, so a page someone cannot open says so, and for the file's name.
  void _load() {
    final focus = context.read<LoopFocus>();
    _prd = context.read<Session>().api.getPrd(widget.prdId).then((prd) {
      if (mounted) rememberPrdPlace(focus, prd);
      return prd;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return AppScaffold(
      title: l10n.t('prd.exportTitle'),
      paintTitle: true,
      body: FutureBuilder<Prd>(
        future: _prd,
        builder: (context, snap) => switch (snap.data) {
          final prd? => _page(context, l10n, prd),
          null => pageGate(
            snap,
            () => setState(_load),
            kind: PageKind.prd,
            id: widget.prdId,
          ),
        },
      ),
    );
  }

  Widget _page(BuildContext context, Appearance l10n, Prd prd) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            Cobalt.space6,
            Cobalt.space4,
            Cobalt.space6,
            ProductDock.clearance,
          ),
          children: [
            Text(prd.title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: Cobalt.space4),
            Wrap(
              spacing: Cobalt.space2,
              runSpacing: Cobalt.space2,
              children: [
                for (final (value, label) in const [
                  ('markdown', 'prd.exportMarkdown'),
                  ('print', 'prd.exportPrint'),
                ])
                  BlockChoice(
                    label: l10n.t(label),
                    selected: value == format,
                    onTap: () => setState(() {
                      format = value;
                      // The server 400s an audience projection in any
                      // format but markdown, so a pick made earlier must
                      // not ride along into Print.
                      if (format != 'markdown') audience = null;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: Cobalt.space4),
            BlockSelect<String>(
              label: l10n.t('prd.exportAudience'),
              enabled: format == 'markdown',
              value: audience ?? '',
              options: [
                (value: '', label: l10n.t('prd.exportFull')),
                for (final a in versionAudiences)
                  (value: a, label: l10n.t('versions.audience.$a')),
              ],
              onChanged: (v) => setState(() {
                audience = v == null || v.isEmpty ? null : v;
              }),
            ),
            const SizedBox(height: Cobalt.space4),
            ExportPreview(
              key: ValueKey((widget.prdId, format, audience, l10n.locale)),
              title: prd.title,
              format: format,
              audience: audience,
              generate: () => context.read<Session>().api.exportPrd(
                widget.prdId,
                format,
                audience: audience,
                locale: l10n.locale,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The document as it will be saved, read as soon as it is shown. Switching
/// format, audience or language gives the preview a new key: a late response
/// can only finish in the state that started its request.
class ExportPreview extends StatefulWidget {
  const ExportPreview({
    super.key,
    required this.title,
    required this.format,
    this.audience,
    required this.generate,
  });

  /// The PRD's, which names the file.
  final String title;
  final String format;
  final String? audience;
  final Future<String> Function() generate;

  @override
  State<ExportPreview> createState() => _ExportPreviewState();
}

class _ExportPreviewState extends State<ExportPreview> {
  final _previewScroll = ScrollController();
  late Future<String> _text = widget.generate();

  @override
  void dispose() {
    _previewScroll.dispose();
    super.dispose();
  }

  void _retry() => setState(() => _text = widget.generate());

  /// downloadTextFile is false wherever a file cannot be saved (every build
  /// but the web one); copying keeps the button from doing nothing.
  Future<void> _saveOrCopy(String text, String extension, String mime) async {
    final filename = exportFileName(widget.title, extension);
    if (downloadTextFile(filename, text, mime: mime)) return;
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.read<Appearance>().t('prd.exportCopied');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(copied)));
  }

  void _save(String text) {
    if (widget.format == 'markdown') {
      _saveOrCopy(text, 'md', 'text/markdown');
    } else if (!openPrintPage(text)) {
      _saveOrCopy(text, 'html', 'text/html');
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
    future: _text,
    builder: (context, snap) => switch (snap.data) {
      final text? when snap.connectionState == ConnectionState.done => _card(
        context,
        text,
      ),
      _ => readGate(snap, _retry),
    },
  );

  Widget _card(BuildContext context, String text) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final markdown = widget.format == 'markdown';
    return FieldCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Cobalt.space3,
            runSpacing: Cobalt.space2,
            children: [
              Text(
                widget.audience == null
                    ? l10n.t('prd.exportFull')
                    : l10n.t('versions.audience.${widget.audience}'),
                style: theme.textTheme.titleSmall,
              ),
              BlockButton(
                label: markdown
                    ? l10n.t('common.download')
                    : l10n.t('prd.exportOpenPrint'),
                icon: markdown ? Icons.download : Icons.print_outlined,
                variant: BlockButtonVariant.secondary,
                size: BlockButtonSize.sm,
                onPressed: () => _save(text),
              ),
            ],
          ),
          const SizedBox(height: Cobalt.space3),
          Divider(
            height: Cobalt.borderDivider,
            thickness: Cobalt.borderDivider,
            color: palette.strokeSubtle,
          ),
          const SizedBox(height: Cobalt.space3),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: Scrollbar(
              controller: _previewScroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _previewScroll,
                primary: false,
                child: BlockSelectable(
                  markdown ? text : printPreviewText(text),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
