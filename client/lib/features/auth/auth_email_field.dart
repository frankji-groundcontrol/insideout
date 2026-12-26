import 'package:flutter/material.dart';

import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';

/// The first field of a sign-in form. It has the cursor from the start, but on
/// a phone, where the keyboard would cover the form.
class AuthEmailField extends StatelessWidget {
  const AuthEmailField({
    super.key,
    required this.controller,
    required this.label,
    this.errorText,
    this.onChanged,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => BlockField(
    controller: controller,
    label: label,
    autofocus: MediaQuery.sizeOf(context).width >= Cobalt.bpNarrow,
    keyboardType: TextInputType.emailAddress,
    autofillHints: const [AutofillHints.email],
    errorText: errorText,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
  );
}
