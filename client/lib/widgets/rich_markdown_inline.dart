import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:provider/provider.dart';

import '../api/open_url_stub.dart'
    if (dart.library.ui_web) '../api/open_url_web.dart';
import '../session/appearance.dart';
import '../theme/cobalt.dart';

/// Opens the app's own addresses (`/projects/…`) in the text below it. Without
/// one they are plain words.
class MarkdownPaths extends InheritedWidget {
  const MarkdownPaths({super.key, required this.open, required super.child});

  final void Function(String path) open;

  static MarkdownPaths? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MarkdownPaths>();

  @override
  bool updateShouldNotify(MarkdownPaths old) => false;
}

/// One run of text with its bold, italic, code and links.
class MarkdownInline extends StatefulWidget {
  const MarkdownInline({
    super.key,
    required this.nodes,
    required this.style,
    this.textAlign,
  });

  final List<md.Node> nodes;
  final TextStyle style;
  final TextAlign? textAlign;

  @override
  State<MarkdownInline> createState() => _MarkdownInlineState();
}

class _MarkdownInlineState extends State<MarkdownInline> {
  /// Deeper nesting than this is an attack on the stack, not writing.
  static const _maxDepth = 32;

  /// Kept across rebuilds, so one between press and release loses no tap.
  final _taps = <md.Node, TapGestureRecognizer>{};

  void _clearTaps() {
    for (final tap in _taps.values) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void didUpdateWidget(MarkdownInline old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.nodes, widget.nodes)) _clearTaps();
  }

  @override
  void dispose() {
    _clearTaps();
    super.dispose();
  }

  /// A browser opens https only, and the apps open nothing: there the address
  /// is copied instead, and says so.
  Future<void> _open(String url) async {
    if (openExternalUrl(url)) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final copied = context.read<Appearance>().t('privacy.linkCopied');
    await Clipboard.setData(ClipboardData(text: url));
    messenger?.showSnackBar(SnackBar(content: Text(copied)));
  }

  /// [text] opens [url], or is plain text when that is no web or mail address.
  InlineSpan _link(
    md.Element node,
    String? url, {
    String? text,
    required int depth,
    GestureRecognizer? outer,
  }) {
    const schemes = {'http', 'https', 'mailto'};
    final paths = url != null && url.startsWith('/projects/')
        ? MarkdownPaths.maybeOf(context)
        : null;
    final linked =
        paths != null || schemes.contains(Uri.tryParse(url ?? '')?.scheme);
    final tap = linked
        ? _taps[node] ??= (TapGestureRecognizer()
            ..onTap = () => paths != null ? paths.open(url!) : _open(url!))
        : outer;
    return TextSpan(
      text: text,
      style: linked
          ? TextStyle(
              color: Cobalt.of(context).fgBrand,
              decoration: TextDecoration.underline,
              decorationColor: Cobalt.of(context).fgBrand,
            )
          : null,
      recognizer: text == null ? null : tap,
      children: _spans(node.children, depth, tap),
    );
  }

  List<InlineSpan> _spans(
    List<md.Node>? nodes,
    int depth,
    GestureRecognizer? tap,
  ) => [for (final node in nodes ?? const <md.Node>[]) _span(node, depth, tap)];

  /// [tap] is the link around [node]: only the span holding the text takes it.
  InlineSpan _span(md.Node node, int depth, GestureRecognizer? tap) {
    if (node is! md.Element || depth > _maxDepth) {
      return TextSpan(text: node.textContent, recognizer: tap);
    }
    TextSpan styled(TextStyle? style) =>
        TextSpan(style: style, children: _spans(node.children, depth + 1, tap));
    final attributes = node.attributes;
    switch (node.tag) {
      case 'strong':
        return styled(const TextStyle(fontWeight: FontWeight.w700));
      case 'em':
        return styled(const TextStyle(fontStyle: FontStyle.italic));
      case 'del':
        return styled(const TextStyle(decoration: TextDecoration.lineThrough));
      case 'code':
        return styled(
          TextStyle(
            fontFamily: 'monospace',
            backgroundColor: Cobalt.of(
              context,
            ).strokeSubtle.withValues(alpha: 0.35),
          ),
        );
      case 'br':
        return const TextSpan(text: '\n');
      case 'sup':
        return TextSpan(text: '[${node.textContent}]');
      case 'a' when attributes['class'] == 'footnote-backref':
        return const TextSpan();
      case 'a':
        return _link(node, attributes['href'], depth: depth + 1, outer: tap);
      case 'img':
        final url = attributes['src'] ?? '';
        final alt = attributes['alt'] ?? '';
        // An embedded `data:` picture is pages of letters.
        final text = url.startsWith('data:') || url.isEmpty ? alt : url;
        if (tap != null) return TextSpan(text: text, recognizer: tap);
        return _link(node, url, text: text, depth: depth + 1);
      default:
        return styled(null);
    }
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(children: _spans(widget.nodes, 0, null)),
    // The page's own line colour would vanish on the coach's dark slab.
    style: widget.style.copyWith(decorationColor: widget.style.color),
    textAlign: widget.textAlign,
  );
}
