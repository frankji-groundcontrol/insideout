import 'package:flutter/material.dart';

/// Scrolls [children] and keeps all of them. A list drops what scrolls away: on
/// the web, selectable text that goes while it is laid out ends in an error
/// inside Flutter.
class WholeScroll extends StatelessWidget {
  const WholeScroll({super.key, required this.padding, required this.children});

  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: padding,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
