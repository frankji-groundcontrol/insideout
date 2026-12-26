import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../session/appearance.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/cobalt.dart';
import '../../theme/ink_motion.dart';
import '../../widgets/brand_mark.dart';
import '../auth/auth_door.dart';
import '../auth/auth_form.dart';
import 'assembly_diagram.dart';
import 'assembly_step.dart';
import 'clients_band.dart';
import 'step_peek.dart';

const _steps = [
  AssemblyStepData(
    n: 1,
    titleKey: 'landing.step1Title',
    bodyKey: 'landing.step1Body',
    kind: PeekKind.idea,
  ),
  AssemblyStepData(
    n: 2,
    titleKey: 'landing.step2Title',
    bodyKey: 'landing.step2Body',
    kind: PeekKind.prd,
  ),
  AssemblyStepData(
    n: 3,
    titleKey: 'landing.step3Title',
    bodyKey: 'landing.step3Body',
    kind: PeekKind.roadmap,
  ),
  AssemblyStepData(
    n: 4,
    titleKey: 'landing.step4Title',
    bodyKey: 'landing.step4Body',
    kind: PeekKind.shipped,
  ),
];

class LandingPage extends StatefulWidget {
  const LandingPage({super.key, this.initialPrompt, this.invite = ''});

  final AuthPrompt? initialPrompt;

  /// Invitation code handed to the register prompt (deep link carry-over).
  final String invite;

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  late AuthPrompt? _prompt = widget.initialPrompt;

  /// The door is a page of its own, so the browser's Back closes it.
  void _open(AuthPrompt prompt) => context.go('/${prompt.name}');

  /// Keeps what is typed, and the page to return to.
  void _switch() => setState(
    () => _prompt = _prompt == AuthPrompt.login
        ? AuthPrompt.register
        : AuthPrompt.login,
  );

  void _close() {
    setState(() => _prompt = null);
    final router = GoRouter.maybeOf(context);
    final path = router?.routerDelegate.currentConfiguration.uri.path;
    if (path == '/login' || path == '/register') router?.go('/');
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = context.watch<Session>().isSignedIn;
    final l10n = context.watch<Appearance>();
    final theme = Theme.of(context);
    return Stack(
      children: [
        // Behind the door the page is out of reach for the keyboard and for
        // screen readers, as it is for the mouse.
        ExcludeFocus(
          excluding: _prompt != null,
          child: ExcludeSemantics(
            excluding: _prompt != null,
            child: _buildPage(context, l10n, theme, signedIn),
          ),
        ),
        if (_prompt != null)
          AuthDoor(
            greeting: l10n.t(
              _prompt == AuthPrompt.register ? 'register.title' : 'login.title',
            ),
            onClose: _close,
            footer: PrivacyNoticeLink(
              label: l10n.t('privacy.link'),
              copiedMessage: l10n.t('privacy.linkCopied'),
            ),
            child: AuthForm(
              prompt: _prompt!,
              inviteCode: widget.invite,
              onSwitch: _switch,
            ),
          ),
      ],
    );
  }

  Widget _buildPage(
    BuildContext context,
    Appearance l10n,
    ThemeData theme,
    bool signedIn,
  ) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const BrandMark(size: 24),
            const SizedBox(width: Cobalt.space2),
            Text(l10n.t('nav.brand')),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Cobalt.space1),
            child: BlockIconButton(
              icon: Icons.translate,
              tooltip: l10n.t('lang.switchTo'),
              semanticLabel: l10n.t('lang.switchTo'),
              onPressed: l10n.toggleLocale,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Cobalt.space1),
            child: BlockIconButton(
              icon: l10n.dark
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              tooltip: l10n.t(
                l10n.dark ? 'theme.toggleLight' : 'theme.toggleDark',
              ),
              semanticLabel: l10n.t(
                l10n.dark ? 'theme.toggleLight' : 'theme.toggleDark',
              ),
              onPressed: l10n.toggleTheme,
            ),
          ),
          const SizedBox(width: Cobalt.space2),
        ],
      ),
      body: ScrollNotificationObserver(
        // Not a lazy list: a band it has built but not yet placed cannot
        // tell InkReveal where it is, and throws while scrolling.
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHero(context, l10n, theme, signedIn),
              for (var i = 0; i < _steps.length; i++)
                Center(
                  child: AssemblyStep(data: _steps[i], flip: i.isOdd),
                ),
              const ClientsBand(),
              _buildClose(context, l10n, theme, signedIn),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHero(
    BuildContext context,
    Appearance l10n,
    ThemeData theme,
    bool signedIn,
  ) {
    final wide = MediaQuery.sizeOf(context).width >= Cobalt.bpWide;
    final align = wide ? CrossAxisAlignment.start : CrossAxisAlignment.center;
    final textAlign = wide ? TextAlign.left : TextAlign.center;
    final copy = Column(
      crossAxisAlignment: align,
      children: [
        InkReveal(
          duration: const Duration(milliseconds: 700),
          child: Text(
            l10n.t('landing.heroTitle'),
            style: theme.textTheme.displaySmall,
            textAlign: textAlign,
          ),
        ),
        const SizedBox(height: Cobalt.space4),
        InkReveal(
          delay: const Duration(milliseconds: 150),
          duration: const Duration(milliseconds: 600),
          dy: 20,
          child: Text(
            l10n.t('landing.heroSubtitle'),
            style: theme.textTheme.bodyLarge,
            textAlign: textAlign,
          ),
        ),
        const SizedBox(height: Cobalt.space8),
        _buildHeroActions(context, l10n, signedIn, wide),
      ],
    );
    final diagram = AssemblyDiagram(
      semanticsLabel: l10n.t('landing.diagramAlt'),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        Cobalt.space6,
        wide ? 64 : 40,
        Cobalt.space6,
        Cobalt.space6,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: wide ? Cobalt.contentMaxWidth : 720,
          ),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 6, child: copy),
                    const SizedBox(width: Cobalt.space10),
                    Expanded(flex: 5, child: diagram),
                  ],
                )
              : Column(
                  children: [
                    copy,
                    const SizedBox(height: Cobalt.space10),
                    diagram,
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildHeroActions(
    BuildContext context,
    Appearance l10n,
    bool signedIn,
    bool wide,
  ) {
    return InkReveal(
      delay: const Duration(milliseconds: 300),
      duration: const Duration(milliseconds: 600),
      dy: 20,
      child: Wrap(
        alignment: wide ? WrapAlignment.start : WrapAlignment.center,
        spacing: Cobalt.space3,
        runSpacing: Cobalt.space3,
        children: [
          BlockButton(
            size: BlockButtonSize.lg,
            label: signedIn
                ? l10n.t('nav.dashboard')
                : l10n.t('landing.ctaPrimary'),
            onPressed: () {
              if (signedIn) {
                context.go('/dashboard');
              } else {
                _open(AuthPrompt.register);
              }
            },
          ),
          if (!signedIn)
            BlockButton(
              size: BlockButtonSize.lg,
              variant: BlockButtonVariant.secondary,
              label: l10n.t('landing.ctaSecondary'),
              onPressed: () => _open(AuthPrompt.login),
            ),
        ],
      ),
    );
  }

  Widget _buildClose(
    BuildContext context,
    Appearance l10n,
    ThemeData theme,
    bool signedIn,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Cobalt.space6,
        Cobalt.space8,
        Cobalt.space6,
        Cobalt.space4,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: InkReveal(
            whenVisible: true,
            duration: const Duration(milliseconds: 700),
            child: Column(
              children: [
                Text(
                  l10n.t('landing.ctaCloseTitle'),
                  style: theme.textTheme.headlineMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: Cobalt.space3),
                Text(
                  l10n.t('landing.ctaCloseBody'),
                  style: theme.textTheme.bodyLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: Cobalt.space6),
                BlockButton(
                  size: BlockButtonSize.lg,
                  label: signedIn
                      ? l10n.t('nav.dashboard')
                      : l10n.t('landing.ctaCloseButton'),
                  onPressed: () {
                    if (signedIn) {
                      context.go('/dashboard');
                    } else {
                      _open(AuthPrompt.register);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
