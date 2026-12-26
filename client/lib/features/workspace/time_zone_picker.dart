import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../theme/block_modal_close.dart';
import '../../theme/block_field.dart';
import '../../theme/block_modal.dart';
import '../../theme/cobalt.dart';

/// Lets the person look for one of [zones] by city or region. Resolves to it,
/// or to null.
Future<String?> showTimeZones(BuildContext context, List<String> zones) =>
    showBlockModal<String>(
      context: context,
      title: context.read<Appearance>().t('workspace.timeZoneOther'),
      body: _Zones(zones),
    );

class _Zones extends StatefulWidget {
  const _Zones(this.zones);

  final List<String> zones;

  @override
  State<_Zones> createState() => _ZonesState();
}

class _ZonesState extends State<_Zones> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// "new york" finds America/New_York.
  List<String> get _found {
    final words = _search.text.trim().toLowerCase().replaceAll(' ', '_');
    return [
      for (final zone in widget.zones)
        if (zone.toLowerCase().contains(words)) zone,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final found = _found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: Cobalt.space3,
      children: [
        BlockField(
          controller: _search,
          autofocus: true,
          label: t('workspace.timeZoneSearch'),
          onChanged: (_) => setState(() {}),
        ),
        SizedBox(
          height: 280,
          child: found.isEmpty
              ? Text(t('workspace.timeZoneNone'))
              : ListView.builder(
                  itemCount: found.length,
                  itemBuilder: (context, i) => InkWell(
                    onTap: () => closeModal(context, found[i]),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: Cobalt.space3,
                      ),
                      child: Text(found[i].replaceAll('_', ' ')),
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}
