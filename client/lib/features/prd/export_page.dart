import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../api/errors_l10n.dart';
import '../../api/export_format.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../../api/download_stub.dart'
    if (dart.library.ui_web) '../../api/download_web.dart';

import 'print_preview_text.dart';

const _audiences = ['decision', 'management', 'delivery', 'validation'];

String _formatLabel(TFn t, String value) =>
    t(value == 'print' ? 'prd.exportPrint' : 'prd.exportMarkdown');

class ExportPage extends StatefulWidget {
  const ExportPage({super.key, required this.prdId});

  final String prdId;

  @override
  State<ExportPage> createState() => _ExportPageState();
}

class _ExportPageState extends State<ExportPage> {
  String format = 'markdown';
  String? audience;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final markdown = format == 'markdown';
    return AppScaffold(
      title: l10n.t('prd.exportTitle'),
      paintTitle: true,
      body: Center(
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
              Wrap(
                spacing: Cobalt.space2,
                runSpacing: Cobalt.space2,
                children: [
                  for (final option in prdExportFormats)
                    BlockButton(
                      label: _formatLabel(l10n.t, option.query),
                      variant: option.query == format
                          ? BlockButtonVariant.primary
                          : BlockButtonVariant.secondary,
                      onPressed: () => setState(() {
                        format = option.query;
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
                enabled: markdown,
                value: audience ?? '',
                options: [
                  (value: '', label: l10n.t('prd.exportFull')),
                  for (final a in _audiences)
                    (value: a, label: l10n.t('versions.audience.$a')),
                ],
                onChanged: (v) => setState(() {
                  audience = v == null || v.isEmpty ? null : v;
                }),
              ),
              const SizedBox(height: Cobalt.space4),
              ExportPreview(
                key: ValueKey((widget.prdId, format, audience, l10n.locale)),
                prdId: widget.prdId,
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
      ),
    );
  }
}

/// Switching document, format, audience or language gives the preview a new
/// key. A late response can only finish in the state that started its request.
class ExportPreview extends StatefulWidget {
  const ExportPreview({
    super.key,
    required this.prdId,
    required this.format,
    this.audience,
    required this.generate,
  });

  final String prdId;
  final String format;
  final String? audience;
  final Future<String> Function() generate;

  @override
  State<ExportPreview> createState() => _ExportPreviewState();
}

class _ExportPreviewState extends State<ExportPreview> {
  final _previewScroll = ScrollController();
  String? body;
  Object? error;
  bool running = false;

  @override
  void dispose() {
    _previewScroll.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    setState(() {
      error = null;
      body = null;
      running = true;
    });
    String? text;
    Object? failure;
    try {
      text = await widget.generate();
    } catch (e) {
      failure = e;
    }
    if (!mounted) return;
    setState(() {
      body = text;
      error = failure;
      running = false;
    });
  }

  /// downloadTextFile is false wherever a file cannot be saved (every build
  /// but the web one); copying keeps the button from doing nothing.
  Future<void> _saveOrCopy(String filename, String mime) async {
    final text = body!;
    if (downloadTextFile(filename, text, mime: mime)) return;
    final messenger = ScaffoldMessenger.of(context);
    final copied = context.read<Appearance>().t('prd.exportCopied');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(copied)));
  }

  void _save() {
    if (widget.format == 'markdown') {
      _saveOrCopy('prd-${widget.prdId}.md', 'text/markdown');
    } else if (!openTextInNewTab(body!, mime: 'text/html')) {
      _saveOrCopy('prd-${widget.prdId}.html', 'text/html');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: BlockButton(
            label: l10n.t('prd.exportRun'),
            icon: Icons.bolt,
            busy: running,
            onPressed: running ? null : _run,
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: Cobalt.space4),
            child: BlockBanner(message: localizedError(error!, l10n.t)),
          ),
        if (body != null)
          Padding(
            padding: const EdgeInsets.only(top: Cobalt.space6),
            child: _card(context, l10n),
          ),
      ],
    );
  }

  Widget _card(BuildContext context, Appearance l10n) {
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
                    : l10n.t('prd.exportPrint'),
                icon: markdown ? Icons.download : Icons.print_outlined,
                variant: BlockButtonVariant.secondary,
                size: BlockButtonSize.sm,
                onPressed: _save,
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
                child: SelectableText(
                  markdown ? body! : printPreviewText(body!),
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
