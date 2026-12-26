import 'package:flutter/material.dart';

import '../../theme/block_selectable.dart';
import '../../theme/cobalt.dart';
import '../enlarge.dart';
import 'diagram_kinds.dart';
import 'diagram_scene.dart';

/// A Mermaid diagram, shrunk to the width there is; a tap opens it full
/// screen, to pan and zoom. What cannot be drawn shows as its text.
class DiagramView extends StatelessWidget {
  const DiagramView({super.key, required this.source});

  final String source;

  void _enlarge(BuildContext context) => showEnlarged(
    context,
    Padding(
      padding: const EdgeInsets.all(Cobalt.space10),
      child: _Drawing(source: source, alignment: Alignment.center),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Cobalt.space3),
      decoration: BoxDecoration(
        color: palette.surfaceRaised,
        border: Border.all(
          color: palette.strokeSubtle,
          width: Cobalt.borderDivider,
        ),
      ),
      child: _Drawing(
        source: source,
        alignment: Alignment.centerLeft,
        onTap: () => _enlarge(context),
      ),
    );
  }
}

/// The laid-out diagram, kept until its source, colours or type change.
class _Drawing extends StatefulWidget {
  const _Drawing({required this.source, required this.alignment, this.onTap});

  final String source;
  final Alignment alignment;
  final VoidCallback? onTap;

  @override
  State<_Drawing> createState() => _DrawingState();
}

class _DrawingState extends State<_Drawing> {
  DiagramScene? _scene;
  DiagramStyle? _style;

  @override
  void initState() {
    super.initState();
    // Fonts load late, and change how wide every label is.
    PaintingBinding.instance.systemFonts.addListener(_rebuild);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final style = DiagramStyle(
      palette: Cobalt.of(context),
      dark: Theme.of(context).brightness == Brightness.dark,
      font: Theme.of(context).textTheme.bodyMedium!,
      scaler: MediaQuery.textScalerOf(context),
    );
    if (style == _style) return;
    _style = style;
    _build();
  }

  @override
  void didUpdateWidget(_Drawing old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) _build();
  }

  void _rebuild() => setState(_build);

  void _build() {
    _scene?.dispose();
    _scene = buildDiagram(widget.source, _style!);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_rebuild);
    _scene?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    if (scene == null) return _SourceText(widget.source);
    final onTap = widget.onTap;
    return Semantics(
      container: true,
      image: true,
      button: onTap != null,
      label: scene.description,
      // Its own Material: the frame's colour would hide the focus and the ink.
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: widget.alignment,
            child: CustomPaint(size: scene.size, painter: _ScenePainter(scene)),
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene);

  final DiagramScene scene;

  @override
  void paint(Canvas canvas, Size size) => scene.paint(canvas);

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene;
}

class _SourceText extends StatelessWidget {
  const _SourceText(this.source);

  final String source;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: BlockSelectable(
      source.trimRight(),
      style: TextStyle(
        fontFamily: 'monospace',
        fontSize: 14,
        height: 1.45,
        color: Cobalt.of(context).fgPrimary,
      ),
    ),
  );
}
