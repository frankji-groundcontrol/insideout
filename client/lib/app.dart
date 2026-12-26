import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'chrome/app_nav_block.dart';
import 'chrome/loop_focus.dart';
import 'chrome/page_body.dart';
import 'chrome/product_dock.dart';
import 'chrome/utility_block.dart';
import 'features/alerts/alerts_host.dart';
import 'session/alerts.dart';
import 'session/appearance.dart';
import 'session/boot.dart';
import 'session/session.dart';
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
    this.titleInset = Cobalt.space6,
    this.titleWidth = Cobalt.contentMaxWidth,
    this.topBar,
  });

  final String? title;
  final Widget body;
  final Widget? fab;
  final List<Widget>? actions;
  final bool paintTitle;

  /// The page's own side padding and column width: its title lines up with them.
  final double titleInset;
  final double titleWidth;

  /// Floats at the top of the page, between or below the corner buttons.
  final Widget? topBar;

  /// Below this the centred column reaches under the corner buttons.
  static const _stripBelow = Cobalt.contentMaxWidth + 2 * 112;

  /// Room the utility block takes at the top right, below the safe area.
  static const utilityHeight = Cobalt.space2 * 2 + 48.0;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final signedIn = session.isSignedIn;
    final showNav = signedIn && AppNavBlock.visibleFor(context);
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < Cobalt.bpNarrow;
    final palette = Cobalt.of(context);
    final theme = Theme.of(context);
    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Scaffold(
        backgroundColor: palette.surfaceBase,
        extendBody: true,
        body: Stack(
          children: [
            _stop(
              3,
              PageBody(
                docked: signedIn && !context.watch<LoopFocus>().nothingYet,
                // A painted title already keeps the page below the buttons.
                topStrip:
                    narrow || (signedIn && !paintTitle && width < _stripBelow)
                    ? utilityHeight
                    : 0,
                topBar: topBar,
                // A 52px page title fills a phone and breaks inside words.
                child: Theme(
                  data: narrow
                      ? theme.copyWith(
                          textTheme: theme.textTheme.copyWith(
                            displaySmall: theme.textTheme.displaySmall
                                ?.copyWith(fontSize: 34),
                          ),
                        )
                      : theme,
                  child: Column(
                    children: [
                      if (paintTitle && title != null)
                        SafeArea(
                          bottom: false,
                          child: Padding(
                            // On phones, sit below the top nav/utility row across the
                            // full width so titles never crush to a sliver; on wide
                            // screens clear the top-left nav and five-button utility pill.
                            padding: narrow
                                ? EdgeInsets.fromLTRB(
                                    titleInset,
                                    AppScaffold.utilityHeight,
                                    titleInset,
                                    Cobalt.space2,
                                  )
                                : EdgeInsets.fromLTRB(
                                    // In line with the centred page below it.
                                    math.max(
                                      showNav ? 112 : Cobalt.space6,
                                      (width - titleWidth) / 2 + titleInset,
                                    ),
                                    Cobalt.space4,
                                    signedIn ? 236 : 112,
                                    Cobalt.space3,
                                  ),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                title!,
                                style: Theme.of(
                                  context,
                                ).textTheme.headlineSmall,
                              ),
                            ),
                          ),
                        ),
                      Expanded(child: body),
                    ],
                  ),
                ),
              ),
            ),
            if (showNav)
              Positioned(top: 0, left: 0, child: _stop(1, const AppNavBlock())),
            Positioned(
              top: 0,
              right: 0,
              child: _stop(
                2,
                UtilityBlock(actions: actions ?? const [], phone: narrow),
              ),
            ),
          ],
        ),
        floatingActionButton: fab,
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        bottomNavigationBar: signedIn ? _stop(4, const ProductDock()) : null,
      ),
    );
  }

  /// Tab walks the chrome in this order and each part to its end.
  static Widget _stop(double order, Widget child) => FocusTraversalOrder(
    order: NumericFocusOrder(order),
    child: FocusTraversalGroup(child: child),
  );
}
