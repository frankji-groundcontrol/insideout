import 'package:flutter/material.dart';

import '../../theme/block_focus.dart';
import '../../theme/cobalt.dart';

/// Cobalt-Neo squared checkbox row used by the login form for "Remember me" and
/// by the profile.
class RememberMeRow extends StatelessWidget {
  const RememberMeRow({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
  });

  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: BlockFocus(
        onActivate: () => onChanged(!value),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => onChanged(!value),
            behavior: HitTestBehavior.opaque,
            child: Semantics(
              checked: value,
              label: label,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Cobalt.space1),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: value ? palette.brand : palette.surfaceRaised,
                        border: Border.all(
                          color: value ? Cobalt.lightInk : palette.strokeSubtle,
                          width: Cobalt.borderContainer,
                        ),
                      ),
                      child: value
                          ? Icon(Icons.check, size: 12, color: palette.btnFg)
                          : null,
                    ),
                    const SizedBox(width: Cobalt.space2),
                    Flexible(
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: palette.fgPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
