import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'chrome/app_nav_block.dart';
import 'chrome/loop_focus.dart';
import 'chrome/product_dock.dart';
import 'features/prd/unsaved_edits.dart';
import 'features/alerts/alerts_host.dart';
import 'session/alerts.dart';
import 'session/appearance.dart';
import 'session/boot.dart';
import 'session/session.dart';
import 'theme/block_chrome.dart';
import 'theme/cobalt.dart';
import 'theme/cobalt_theme.dart';
import 'theme/quiet_tooltips.dart';

const _materialLocales = [Locale('zh', 'CN'), Locale('en', 'US')];

class InsideOutApp extends StatelessWidget {
  const InsideOutApp({super.key, required this.router});

  final GoRouter router;

  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<Appearance>();
    final boot = context.watch<BootController>();
    final light = cobaltTheme(Cobalt.light, brightness: Brightness.light);
    final dark = cobaltTheme(Cobalt.dark, brightness: Brightness.dark);
    // Until boot settles, only the loading page mounts — no product
    // surface builds before the web fonts are ready, preserving the
    // first-frame tofu fix.
    if (!boot.done) {
      return MaterialApp(
        title: 'InsideOut',
        theme: light,
        darkTheme: dark,
        themeMode: appearance.themeMode,
        locale: appearance.materialLocale,
        supportedLocales: _materialLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const BootLoadingPage(),
      );
    }
    return MaterialApp.router(
      title: 'InsideOut',
      theme: light,
      darkTheme: dark,
      themeMode: appearance.themeMode,
      locale: appearance.materialLocale,
      supportedLocales: _materialLocales,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: router,
      builder: (context, child) => QuietTooltips(
        child: context.read<AlertsController?>() == null
            ? child!
            : AlertsHost(onGo: router.go, child: child!),
      ),
    );
  }
}

/// Signed-in product chrome: page-owned titles, top-right utilities, bottom dock.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.body,
    this.title,
    this.fab,
    this.actions,
    this.paintTitle = false,
  });

  final String? title;
  final Widget body;
  final Widget? fab;
  final List<Widget>? actions;
  final bool paintTitle;

  /// Room the utility block takes at the top right, below the safe area.
  static const utilityHeight = Cobalt.space2 * 2 + 48.0;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final appearance = context.watch<Appearance>();
    final signedIn = session.isSignedIn;
    final showNav = signedIn && AppNavBlock.visibleFor(context);
    final narrow = MediaQuery.sizeOf(context).width < Cobalt.bpNarrow;
    final palette = Cobalt.of(context);
    return Scaffold(
      backgroundColor: palette.surfaceBase,
      extendBody: true,
      body: Stack(
        children: [
          Column(
            children: [
              if (paintTitle && title != null)
                SafeArea(
                  bottom: false,
                  child: Padding(
                    // On phones, sit below the top nav/utility row across the
                    // full width so titles never crush to a sliver; on wide
                    // screens clear the top-left nav and five-button utility pill.
                    padding: narrow
                        ? const EdgeInsets.fromLTRB(
                            Cobalt.space4,
                            AppScaffold.utilityHeight,
                            Cobalt.space4,
                            Cobalt.space2,
                          )
                        : EdgeInsets.fromLTRB(
                            showNav ? 112 : Cobalt.space6,
                            Cobalt.space4,
                            signedIn ? 236 : 112,
                            0,
                          ),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title!,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                  ),
                ),
              Expanded(child: body),
            ],
          ),
          if (showNav) const Positioned(top: 0, left: 0, child: AppNavBlock()),
          Positioned(
            top: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  Cobalt.space2,
                  Cobalt.space2,
                  Cobalt.space3,
                  Cobalt.space2,
                ),
                child: Container(
                  padding: const EdgeInsets.all(Cobalt.space1),
                  decoration: BoxDecoration(
                    // The 95% raised surface under fgSecondary icons is the
                    // WCAG pair frozen in cobalt_test.dart ("utility icon
                    // pill"); BlockIconButton paints both sides of it.
                    color: palette.surfaceRaised.withValues(alpha: 0.95),
                    border: Border.all(
                      color: palette.strokeSubtle,
                      width: Cobalt.borderContainer,
                    ),
                    boxShadow: cast(Theme.of(context).brightness),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final action in actions ?? const <Widget>[]) ...[
                        action,
                        const SizedBox(width: Cobalt.space1),
                      ],
                      BlockIconButton(
                        tooltip: appearance.t('lang.switchTo'),
                        onPressed: appearance.toggleLocale,
                        icon: Icons.translate,
                      ),
                      const SizedBox(width: Cobalt.space1),
                      BlockIconButton(
                        tooltip: appearance.t(
                          appearance.dark
                              ? 'theme.toggleLight'
                              : 'theme.toggleDark',
                        ),
                        onPressed: appearance.toggleTheme,
                        icon: appearance.dark
                            ? Icons.light_mode_outlined
                            : Icons.dark_mode_outlined,
                      ),
                      if (signedIn) ...[
                        const SizedBox(width: Cobalt.space1),
                        const _Bell(),
                        const SizedBox(width: Cobalt.space1),
                        BlockIconButton(
                          tooltip: appearance.t('nav.profile'),
                          onPressed: () => context.go('/profile'),
                          icon: Icons.person_outline,
                        ),
                        const SizedBox(width: Cobalt.space1),
                        BlockIconButton(
                          tooltip: appearance.t('nav.logout'),
                          onPressed: () async {
                            if (!await mayLeaveEdits(context)) return;
                            if (!context.mounted) return;
                            context.read<LoopFocus>().clear();
                            await session.logout();
                            if (context.mounted) context.go('/');
                          },
                          icon: Icons.logout,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: fab,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: signedIn ? const ProductDock() : null,
    );
  }
}

/// The way to what waits for the person, with how much does.
class _Bell extends StatelessWidget {
  const _Bell();

  @override
  Widget build(BuildContext context) {
    final t = context.watch<Appearance>().t;
    final n = context.watch<AlertsController?>()?.now.count ?? 0;
    return Badge.count(
      count: n,
      isLabelVisible: n > 0,
      backgroundColor: Cobalt.of(context).brand,
      textColor: Cobalt.of(context).btnFg,
      child: BlockIconButton(
        tooltip: n == 0 ? t('alerts.title') : t('alerts.bell', {'n': n}),
        onPressed: () => context.go('/alerts'),
        icon: n == 0 ? Icons.notifications_none : Icons.notifications,
      ),
    );
  }
}
