import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// No tooltip bubbles on the web while a screen reader is on; the names they
/// carry are still read out. When a bubble comes or goes the web engine puts the
/// whole page into the document anew, and the text box just clicked loses the
/// focus, so typing goes nowhere (Flutter 3.44).
class QuietTooltips extends StatefulWidget {
  const QuietTooltips({super.key, required this.child});

  final Widget child;

  @override
  State<QuietTooltips> createState() => _QuietTooltipsState();
}

class _QuietTooltipsState extends State<QuietTooltips> {
  @override
  void initState() {
    super.initState();
    SemanticsBinding.instance.addSemanticsEnabledListener(_changed);
  }

  @override
  void dispose() {
    SemanticsBinding.instance.removeSemanticsEnabledListener(_changed);
    super.dispose();
  }

  void _changed() => setState(() {});

  @override
  Widget build(BuildContext context) => TooltipTheme(
    data: kIsWeb && SemanticsBinding.instance.semanticsEnabled
        ? const TooltipThemeData(
            waitDuration: Duration(days: 1),
            triggerMode: TooltipTriggerMode.manual,
          )
        : const TooltipThemeData(),
    child: widget.child,
  );
}
