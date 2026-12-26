import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../features/prd/unsaved_edits.dart';
import '../session/alerts.dart';
import '../session/appearance.dart';
import '../session/session.dart';
import '../theme/block_chrome.dart';
import '../theme/block_focus.dart';
import '../theme/block_menu_item.dart';
import '../theme/cobalt.dart';
import '../theme/cobalt_theme.dart';

/// The buttons at the top right of every page. On a phone they are 44 px, and
/// language, theme and sign-out share one menu, so all of it fits 320 px.
class UtilityBlock extends StatelessWidget {
  const UtilityBlock({super.key, required this.actions, required this.phone});

  final List<Widget> actions;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final palette = Cobalt.of(context);
    final signedIn = context.watch<Session>().isSignedIn;
    final buttons = [
      ...actions,
      if (!phone || !signedIn)
        for (final c in _choices(context, signedIn: false))
          BlockIconButton(
            roomy: phone,
            tooltip: c.label,
            onPressed: c.act,
            icon: c.icon,
          ),
      if (signedIn) ...[
        _Bell(phone: phone),
        BlockIconButton(
          roomy: phone,
          tooltip: context.watch<Appearance>().t('nav.profile'),
          onPressed: () => context.go('/profile'),
          icon: Icons.person_outline,
        ),
        if (phone)
          _more(context)
        else
          BlockIconButton(
            tooltip: context.watch<Appearance>().t('nav.logout'),
            onPressed: () => _logout(context),
            icon: Icons.logout,
          ),
      ],
    ];
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          Cobalt.space2,
          phone ? Cobalt.space1 : Cobalt.space2,
          Cobalt.space3,
          phone ? Cobalt.space1 : Cobalt.space2,
        ),
        child: Container(
          padding: const EdgeInsets.all(Cobalt.space1),
          decoration: BoxDecoration(
            // The 95% raised surface under fgSecondary icons is the WCAG pair
            // frozen in cobalt_test.dart ("utility icon pill");
            // BlockIconButton paints both sides of it.
            color: palette.surfaceRaised.withValues(alpha: 0.95),
            border: Border.all(
              color: palette.strokeSubtle,
              width: Cobalt.borderContainer,
            ),
            boxShadow: cast(Theme.of(context).brightness),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: Cobalt.space1,
            children: buttons,
          ),
        ),
      ),
    );
  }

  static List<({String label, IconData icon, VoidCallback act})> _choices(
    BuildContext context, {
    required bool signedIn,
  }) {
    final look = context.watch<Appearance>();
    return [
      (
        label: look.t('lang.switchTo'),
        icon: Icons.translate,
        act: look.toggleLocale,
      ),
      (
        label: look.t(look.dark ? 'theme.toggleLight' : 'theme.toggleDark'),
        icon: look.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        act: look.toggleTheme,
      ),
      if (signedIn)
        (
          label: look.t('nav.logout'),
          icon: Icons.logout,
          act: () => _logout(context),
        ),
    ];
  }

  Widget _more(BuildContext context) {
    final palette = Cobalt.of(context);
    final choices = _choices(context, signedIn: true);
    return PopupMenuButton<VoidCallback>(
      tooltip: context.watch<Appearance>().t('common.moreActions'),
      onSelected: (act) => act(),
      itemBuilder: (_) => [
        for (final c in choices)
          BlockMenuItem(
            value: c.act,
            child: Row(
              spacing: Cobalt.space3,
              children: [
                Icon(c.icon, size: 16, color: palette.fgSecondary),
                Flexible(child: Text(c.label)),
              ],
            ),
          ),
      ],
      child: MenuFocusRing(
        child: Container(
          padding: const EdgeInsets.all(BlockIconButton.roomyPadding),
          decoration: BoxDecoration(
            color: palette.surfaceRaised,
            border: Border.all(
              color: palette.strokeSubtle,
              width: Cobalt.borderContainer,
            ),
          ),
          child: Icon(Icons.more_vert, size: 16, color: palette.fgSecondary),
        ),
      ),
    );
  }

  static Future<void> _logout(BuildContext context) async {
    final session = context.read<Session>();
    if (!await mayLeaveEdits(context)) return;
    if (!context.mounted) return;
    await session.logout();
    if (context.mounted) context.go('/');
  }
}

/// The way to what waits for the person, with how much does.
class _Bell extends StatelessWidget {
  const _Bell({required this.phone});

  final bool phone;

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final n = context.watch<AlertsController?>()?.now.count ?? 0;
    final palette = Cobalt.of(context);
    return Stack(
      children: [
        BlockIconButton(
          roomy: phone,
          tooltip: n == 0 ? t('alerts.title') : t('alerts.bell', {'n': n}),
          onPressed: () => context.go('/alerts'),
          icon: n == 0 ? Icons.notifications_none : Icons.notifications,
        ),
        // Inside the button: the next one is painted over what hangs out.
        if (n > 0)
          Positioned(
            top: 0,
            right: 0,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: Badge(
                  label: Text(n > 99 ? '99+' : '$n'),
                  backgroundColor: palette.brand,
                  textColor: palette.btnFg,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
