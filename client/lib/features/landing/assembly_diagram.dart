import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/cobalt.dart';
import '../../theme/ink_motion.dart';

/// Spark → PRD → tree → commit mark. Plays the click-in once in the hero
/// (pop, then commit mark) unless reduced-motion is enabled.
class AssemblyDiagram extends StatefulWidget {
  const AssemblyDiagram({
    super.key,
    this.semanticsLabel,
    this.whenVisible = false,
  });

  final String? semanticsLabel;

  /// Play the click-in when the widget first enters the viewport.
  final bool whenVisible;

  @override
  State<AssemblyDiagram> createState() => _AssemblyDiagramState();
}

class _AssemblyDiagramState extends State<AssemblyDiagram>
    with SingleTickerProviderStateMixin {
  static const _span = Duration(milliseconds: 1500);
  late final AnimationController _c;
  ScrollNotificationObserverState? _scroll;
  var _started = false;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _span);
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryStart());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = ScrollNotificationObserver.maybeOf(context);
    if (_scroll != next) {
      _scroll?.removeListener(_onScroll);
      _scroll = next;
      _scroll?.addListener(_onScroll);
    }
  }

  void _onScroll(ScrollNotification _) => _tryStart();

  void _tryStart() {
    if (!mounted || _started) return;
    if (inkReduceMotion(context)) {
      _started = true;
      _c.value = 1;
      return;
    }
    if (widget.whenVisible) {
      final box = context.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top >= MediaQuery.sizeOf(context).height - 80) return;
    }
    _started = true;
    _c.forward();
  }

  @override
  void dispose() {
    _scroll?.removeListener(_onScroll);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final l10n = context.watch<Appearance>();
    final labelKeys = const [
      'landing.diagramStep1',
      'landing.diagramStep2',
      'landing.diagramStep3',
      'landing.diagramStep4',
    ];
    final labelStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    return Semantics(
      label: widget.semanticsLabel,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final ms = _c.value * _span.inMilliseconds;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AspectRatio(
                aspectRatio: 400 / 104,
                child: CustomPaint(
                  painter: _AssemblyPainter(
                    ink: palette.fgPrimary,
                    brand: palette.brand,
                    ms: ms,
                  ),
                ),
              ),
              const SizedBox(height: Cobalt.space1),
              ExcludeSemantics(
                child: Row(
                  children: [
                    for (var i = 0; i < labelKeys.length; i++)
                      Expanded(
                        child: Opacity(
                          opacity: _nodeKeyframe(ms, i).opacity.clamp(0.0, 1.0),
                          child: Text(
                            l10n.t(labelKeys[i]),
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: i == 3
                                ? labelStyle?.copyWith(color: palette.brand)
                                : labelStyle?.copyWith(
                                    color: palette.fgPrimary,
                                  ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

InkKeyframe _nodeKeyframe(double ms, int i) {
  if (i == 3) {
    final t = ((ms - 840) / 650).clamp(0.0, 1.0);
    return sealStampAt(t);
  }
  final t = ((ms - i * 280) / 500).clamp(0.0, 1.0);
  return assemblePopAt(t);
}

class _AssemblyPainter extends CustomPainter {
  _AssemblyPainter({
    required this.ink,
    required this.brand,
    required this.ms,
  });

  final Color ink;
  final Color brand;
  final double ms;

  static const cx = [50.0, 150.0, 250.0, 350.0];
  static const cy = 52.0;
  static const arrows = [(86.0, 114.0), (186.0, 214.0), (286.0, 314.0)];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 400);
    for (var i = 0; i < arrows.length; i++) {
      _arrow(canvas, i);
    }
    for (var i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(cx[i], cy);
      final kf = _nodeKeyframe(ms, i);
      canvas.scale(kf.scale);
      final paint = Paint()
        ..color = (i == 3 ? brand : ink).withValues(alpha: kf.opacity)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square
        ..strokeJoin = StrokeJoin.miter;
      switch (i) {
        case 0:
          _spark(canvas, paint);
        case 1:
          _doc(canvas, paint);
        case 2:
          _tree(canvas, paint);
        default:
          _commitMark(canvas, paint);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  double _arrowT(int i) => ((ms - (i * 2 + 1) * 140) / 350).clamp(0.0, 1.0);

  void _arrow(Canvas canvas, int i) {
    final t = _arrowT(i);
    final paint = Paint()
      ..color = ink.withValues(alpha: 0.7 * t)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.square;
    final x1 = arrows[i].$1;
    final x2 = arrows[i].$1 + (arrows[i].$2 - arrows[i].$1) * t;
    final path = Path()
      ..moveTo(x1, cy)
      ..lineTo(x2 - 6, cy);
    canvas.drawPath(path, paint);
    canvas.drawPath(
      Path()
        ..moveTo(x2 - 6, cy - 4.5)
        ..lineTo(x2, cy)
        ..lineTo(x2 - 6, cy + 4.5),
      paint,
    );
  }

  void _spark(Canvas canvas, Paint stroke) {
    final fill = Paint()..color = stroke.color;
    canvas.drawCircle(Offset.zero, 4.5, fill);
    stroke.strokeWidth = 2.5;
    const rays = [
      (9.0, 0.0, 17.0, 0.0),
      (6.4, -6.4, 12.0, -12.0),
      (0.0, -9.0, 0.0, -17.0),
      (-6.4, -6.4, -12.0, -12.0),
      (-9.0, 0.0, -17.0, 0.0),
      (-6.4, 6.4, -12.0, 12.0),
      (0.0, 9.0, 0.0, 17.0),
      (6.4, 6.4, 12.0, 12.0),
    ];
    for (final r in rays) {
      canvas.drawLine(Offset(r.$1, r.$2), Offset(r.$3, r.$4), stroke);
    }
  }

  void _doc(Canvas canvas, Paint stroke) {
    stroke.strokeWidth = 3;
    canvas.drawPath(
      Path()
        ..moveTo(-15, -21)
        ..lineTo(5, -21)
        ..lineTo(15, -11)
        ..lineTo(15, 21)
        ..lineTo(-15, 21)
        ..close(),
      stroke,
    );
    canvas.drawPath(
      Path()
        ..moveTo(5, -21)
        ..lineTo(5, -11)
        ..lineTo(15, -11),
      stroke,
    );
    stroke.strokeWidth = 2.5;
    canvas.drawLine(const Offset(-9, -3), const Offset(6, -3), stroke);
    canvas.drawLine(const Offset(-9, 4), const Offset(6, 4), stroke);
    canvas.drawLine(const Offset(-9, 11), const Offset(1, 11), stroke);
  }

  void _tree(Canvas canvas, Paint stroke) {
    stroke.strokeWidth = 2.5;
    canvas.drawPath(
      Path()
        ..moveTo(0, -26)
        ..lineTo(-20, -8)
        ..moveTo(0, -26)
        ..lineTo(20, -8)
        ..moveTo(-20, -8)
        ..lineTo(-30, 14)
        ..moveTo(-20, -8)
        ..lineTo(-10, 14)
        ..moveTo(20, -8)
        ..lineTo(10, 14)
        ..moveTo(20, -8)
        ..lineTo(30, 14)
        ..moveTo(-34, 28)
        ..lineTo(34, 28),
      stroke,
    );
    final fill = Paint()..color = stroke.color;
    for (final p in [
      const Offset(0, -26),
      const Offset(-20, -8),
      const Offset(20, -8),
      const Offset(-30, 14),
      const Offset(-10, 14),
      const Offset(10, 14),
      const Offset(30, 14),
    ]) {
      canvas.drawCircle(p, 4, fill);
    }
  }

  void _commitMark(Canvas canvas, Paint stroke) {
    stroke.strokeWidth = 3.5;
    canvas.drawRect(const Rect.fromLTRB(-19, -19, 19, 19), stroke);
    canvas.drawPath(
      Path()
        ..moveTo(-9, 1)
        ..lineTo(-2, 8)
        ..lineTo(10, -7),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _AssemblyPainter old) =>
      old.ink != ink || old.brand != brand || old.ms != ms;
}
