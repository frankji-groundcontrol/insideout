import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/models.dart';
import '../../app.dart';
import '../../chrome/product_dock.dart';
import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_state.dart';
import '../../theme/cobalt.dart';
import '../../theme/field_card.dart';
import '../../widgets/rich_markdown.dart';
import 'audience_selector.dart';
import 'audience_view_l10n.dart';
import 'versions_gap_text.dart';

const _audiences = ['decision', 'management', 'delivery', 'validation'];

/// Audience view page: one PRD core projected per reader (PRODUCT.md
/// "One PRD core, multiple audience views"). Rendered from
/// GET /prds/{id}/view — ordered sections with why notes, the
/// audience's readiness gaps, and the latest Commit for context.
/// Read-only by design: the projection never becomes a second document.
class AudienceViewPage extends StatefulWidget {
  const AudienceViewPage({
    super.key,
    required this.prdId,
    this.initialAudience = 'decision',
  });

  final String prdId;
  final String initialAudience;

  @override
  State<AudienceViewPage> createState() => _AudienceViewPageState();
}

class _AudienceViewPageState extends State<AudienceViewPage> {
  late Future<(Map<String, dynamic>, Prd)> _future;
  late String audience = widget.initialAudience;
  String? _locale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = context.read<Appearance>().locale;
    if (_locale == locale) return;
    _locale = locale;
    _load();
  }

  void _select(String value) {
    if (audience == value) return;
    setState(() {
      audience = value;
      _load();
    });
  }

  // The view carries the reading order and whys; the section text is the PRD's
  // own, fetched once here for every card instead of once per card.
  void _load() {
    final api = context.read<Session>().api;
    _future = (
      api.prdView(widget.prdId, audience, locale: _locale),
      api.getPrd(widget.prdId),
    ).wait;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    return AppScaffold(
      title: l10n.t('view.title'),
      paintTitle: true,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Cobalt.contentMaxWidth),
          child: FutureBuilder<(Map<String, dynamic>, Prd)>(
            // FutureBuilder retains old data and errors when its future changes.
            // Keep the selector usable but never mix two readers' sections.
            key: ObjectKey(_future),
            future: _future,
            builder: (context, snap) => ListView(
              padding: const EdgeInsets.fromLTRB(
                Cobalt.space6,
                Cobalt.space4,
                Cobalt.space6,
                ProductDock.clearance,
              ),
              children: [
                AudienceSelector(
                  audiences: _audiences,
                  selected: audience,
                  onSelected: _select,
                  labels: (a) => l10n.t('versions.audience.$a'),
                  alignment: WrapAlignment.start,
                ),
                const SizedBox(height: Cobalt.space6),
                if (snap.data case (final data, final prd))
                  ..._projection(context, data, prd)
                else
                  readGate(snap, () => setState(_load)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _projection(
    BuildContext context,
    Map<String, dynamic> data,
    Prd prd,
  ) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final title = data['title'] as String? ?? '';
    final proj = data['projection'] as Map<String, dynamic>;
    final serverLocale = data['locale'] as String?;
    // The server sends the reading order as a list of {section, why}.
    final picks = (proj['sections'] as List).cast<Map<String, dynamic>>();
    final readiness = data['readiness'] as Map<String, dynamic>;
    final gaps = (readiness['gaps'] as List? ?? const []);
    final latest = data['latestCommit'] as Map<String, dynamic>?;
    return [
      Text(title, style: theme.textTheme.headlineSmall),
      const SizedBox(height: Cobalt.space2),
      Text(
        audienceText(
          l10n,
          'view.purpose.$audience',
          proj['purpose']?.toString(),
          serverLocale,
        ),
        style: theme.textTheme.bodyMedium,
      ),
      const SizedBox(height: Cobalt.space2),
      Text(l10n.t('view.projectionNote'), style: theme.textTheme.bodySmall),
      if (latest != null)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: Cobalt.space3),
          padding: const EdgeInsets.symmetric(
            horizontal: Cobalt.space3,
            vertical: Cobalt.space2,
          ),
          decoration: BoxDecoration(
            color: palette.surfaceSunken,
            border: Border(left: BorderSide(color: palette.brand, width: 4)),
          ),
          child: Text(
            l10n.t('view.latestCommit', {
              'n': latest['revision']?.toString() ?? '',
              'name': latest['name']?.toString() ?? '',
            }),
            style: theme.textTheme.bodySmall,
          ),
        ),
      const SizedBox(height: Cobalt.space6),
      for (final pick in picks) _section(context, pick, prd, serverLocale),
      if (gaps.isNotEmpty) ..._gaps(context, gaps),
      const SizedBox(height: Cobalt.space6),
      Align(
        alignment: Alignment.centerLeft,
        child: BlockButton(
          label: l10n.t('versions.entry'),
          icon: Icons.layers_outlined,
          variant: BlockButtonVariant.secondary,
          onPressed: () => context.go('/prd/${prd.id}/versions'),
        ),
      ),
    ];
  }

  Widget _section(
    BuildContext context,
    Map<String, dynamic> pick,
    Prd prd,
    String? serverLocale,
  ) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final section = pick['section']?.toString() ?? '';
    final why = audienceText(
      l10n,
      'view.why.$audience.$section',
      pick['why']?.toString(),
      serverLocale,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space4),
      child: FieldCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.t('prd.sections.$section'),
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: Cobalt.space2),
            Text(
              '${l10n.t('view.whyYouRead')}: $why',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: Cobalt.space3),
            Divider(
              height: Cobalt.borderDivider,
              thickness: Cobalt.borderDivider,
              color: palette.strokeSubtle,
            ),
            const SizedBox(height: Cobalt.space3),
            _SectionBody(content: prd.sections[section] ?? ''),
          ],
        ),
      ),
    );
  }

  List<Widget> _gaps(BuildContext context, List<dynamic> gaps) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    final blocking = [
      for (final g in gaps)
        if (g is Map && g['priority']?.toString() == 'must_clarify_now') g,
    ];
    final later = [
      for (final g in gaps)
        if (g is! Map || g['priority']?.toString() != 'must_clarify_now') g,
    ];
    return [
      const SizedBox(height: Cobalt.space4),
      Container(
        padding: const EdgeInsets.only(bottom: Cobalt.space2),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: palette.brand,
              width: Cobalt.borderContainer,
            ),
          ),
        ),
        child: Text(
          l10n.t('view.gapsTitle'),
          style: theme.textTheme.titleMedium,
        ),
      ),
      const SizedBox(height: Cobalt.space3),
      for (final g in blocking)
        _GapRow(gap: g, blocking: true, audience: audience),
      if (later.isNotEmpty) ...[
        const SizedBox(height: Cobalt.space4),
        Text(
          l10n.t('roadmap.bandLater'),
          style: theme.textTheme.titleSmall?.copyWith(letterSpacing: 0.6),
        ),
        const SizedBox(height: Cobalt.space2),
        for (final g in later)
          _GapRow(gap: g, blocking: false, audience: audience),
      ],
    ];
  }
}

/// One readiness gap: a square mark (never a dot) plus the localized section
/// name and the reason. The raw priority enum never reaches the page.
class _GapRow extends StatelessWidget {
  const _GapRow({
    required this.gap,
    required this.blocking,
    required this.audience,
  });

  final Map<dynamic, dynamic> gap;
  final bool blocking;
  final String audience;

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    final palette = Cobalt.of(context);
    // The reason arrives as the server's fixed English sentence; gapReason
    // carries it into the reader's language, unknown pairs keep it as is.
    final reason = gapReason(
      l10n,
      audience,
      ReadinessGap(
        section: gap['section']?.toString() ?? '',
        priority: gap['priority']?.toString() ?? '',
        reason: gap['reason']?.toString() ?? '',
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: Cobalt.space2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: Cobalt.space2,
            height: Cobalt.space2,
            margin: const EdgeInsets.only(top: Cobalt.space2),
            color: blocking ? palette.brand : palette.strokeStrong,
          ),
          const SizedBox(width: Cobalt.space2),
          Expanded(
            child: Text(
              '${l10n.t('prd.sections.${gap['section']}')} — $reason',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}

/// One section's live content from the PRD itself, so the projection always
/// shows the working version's truth.
class _SectionBody extends StatelessWidget {
  const _SectionBody({required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (content.trim().isEmpty) {
      return Text(
        context.read<Appearance>().t('view.carriedOpen'),
        style: theme.textTheme.bodySmall,
      );
    }
    return RichMarkdown(content, style: theme.textTheme.bodyMedium!);
  }
}
