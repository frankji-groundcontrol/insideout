import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../api/errors.dart';
import '../../session/appearance.dart';
import '../../session/auth_redirect.dart';
import '../../session/session.dart';
import '../../theme/block_button.dart';
import '../../theme/block_chrome.dart';
import '../../theme/block_field.dart';
import '../../theme/cobalt.dart';
import 'auth_door.dart';
import 'auth_form_errors.dart';
import 'auth_login_ways.dart';
import 'auth_sent_panels.dart';
import 'mail_off_notice.dart';
import 'remember_me_row.dart';

/// Login variants offered alongside email+password: an emailed one-time
/// link, or an emailed 6-digit code typed in here.
enum _LoginMode { password, magic, code }

class AuthForm extends StatefulWidget {
  const AuthForm({
    super.key,
    required this.prompt,
    this.inviteCode = '',
    this.onSwitch,
  });

  final AuthPrompt prompt;

  /// Invitation code pre-fill from a `/register?invite=` deep link.
  final String inviteCode;

  final VoidCallback? onSwitch;

  @override
  State<AuthForm> createState() => _AuthFormState();
}

class _AuthFormState extends State<AuthForm> {
  final email = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  final code = TextEditingController();
  final invite = TextEditingController();
  String? error;

  /// The key of what is wrong with a field, shown under it.
  Map<TextEditingController, String> wrong = {};
  bool busy = false;
  bool linkSent = false;
  bool codeSent = false;
  bool inviteRequired = false;
  String? signupMode; // from /auth/config; null until it answers
  bool mailOff = false;
  String? mailWord; // the last send's mail word (PARA-05)
  bool _rememberMe = true;
  _LoginMode _mode = _LoginMode.password;

  @override
  void initState() {
    super.initState();
    _syncPromptState();
  }

  @override
  void didUpdateWidget(AuthForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.prompt != widget.prompt ||
        oldWidget.inviteCode != widget.inviteCode) {
      error = null;
      wrong = {};
      linkSent = false;
      codeSent = false;
      mailWord = null;
      _mode = _LoginMode.password;
      _syncPromptState();
    }
  }

  void _syncPromptState() {
    if (widget.prompt == AuthPrompt.register) {
      if (widget.inviteCode.isNotEmpty && invite.text.isEmpty) {
        invite.text = widget.inviteCode;
      }
      // Public config decides whether the invitation field shows; a fetch
      // failure falls back to hidden so the server's own 403 explains.
      context
          .read<Session>()
          .api
          .authConfig()
          .then((mode) {
            if (mounted && widget.prompt == AuthPrompt.register) {
              setState(() {
                signupMode = mode;
                inviteRequired = mode == 'invitation_only' || mode == 'closed';
              });
            }
          })
          .catchError((_) {});
    } else {
      mailIsOff(context).then((off) {
        if (mounted && off && widget.prompt == AuthPrompt.login) {
          setState(() => mailOff = true);
        }
      });
    }
  }

  @override
  void dispose() {
    email.dispose();
    username.dispose();
    password.dispose();
    code.dispose();
    invite.dispose();
    super.dispose();
  }

  bool get _register => widget.prompt == AuthPrompt.register;

  bool get _magic => !_register && _mode == _LoginMode.magic;

  bool get _code => !_register && _mode == _LoginMode.code;

  /// Marks each field that cannot be right; whether none is.
  bool _check() {
    final emailKey = emailErrorKey(email.text);
    final nameKey = _register ? requiredErrorKey(username.text.trim()) : null;
    final passwordKey = _magic || _code
        ? null
        : _register
        ? newPasswordErrorKey(password.text)
        : requiredErrorKey(password.text);
    setState(() {
      error = null;
      wrong = {email: ?emailKey, username: ?nameKey, password: ?passwordKey};
    });
    return wrong.isEmpty;
  }

  String? _wrong(TextEditingController field) => switch (wrong[field]) {
    final key? => context.read<Appearance>().t(key),
    null => null,
  };

  void _typed(TextEditingController field) {
    if (wrong.containsKey(field)) setState(() => wrong.remove(field));
  }

  void _failed(Object e) {
    final t = context.read<Appearance>().t;
    setState(() {
      if (!_register) {
        final refused = _code ? 'login.codeError' : 'login.error';
        final sending = _magic || _code && !codeSent;
        error = signInError(e, t, refused: sending ? null : refused);
      } else if (e is ApiException && e.status == 409) {
        wrong = {email: 'register.emailUsed'};
      } else {
        error = registerError(e, t, signupMode);
      }
    });
  }

  Future<void> _submit() async {
    if (busy || !_check()) return;
    setState(() => busy = true);
    // Read first: signing in makes the router leave this address.
    final next = afterSignIn(GoRouter.maybeOf(context)?.state.uri);
    try {
      final session = context.read<Session>();
      final address = email.text.trim();
      if (_magic || _code && !codeSent) {
        final word = await (_magic
            ? session.api.requestMagicLink(address)
            : session.api.requestLoginCode(address));
        if (!mounted) return;
        setState(() {
          linkSent = _magic;
          codeSent = _code;
          mailWord = word;
        });
        return;
      }
      if (_code) {
        await session.loginWithCode(address, code.text.trim());
      } else if (_register) {
        await session.register(
          address,
          password.text,
          username.text.trim(),
          inviteCode: invite.text.trim(),
        );
      } else {
        await session.login(address, password.text, rememberMe: _rememberMe);
      }
      if (mounted) context.go(next);
    } catch (e) {
      if (mounted) _failed(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resendCode() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final api = context.read<Session>().api;
      final word = await api.requestLoginCode(email.text.trim());
      if (mounted) setState(() => mailWord = word);
    } catch (e) {
      if (mounted) _failed(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _switchTo(_LoginMode mode) => setState(() {
    _mode = mode;
    error = null;
    wrong = {};
  });

  void _backToPassword() => setState(() {
    _mode = _LoginMode.password;
    linkSent = false;
    codeSent = false;
    error = null;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.watch<Appearance>();
    final notice = mailWord == 'logged' ? l10n.t('auth.mailLogged') : null;
    if (_magic && linkSent) {
      return MagicSentPanel(
        message: l10n.t('login.magicSent'),
        notice: notice,
        backLabel: l10n.t('login.magicBack'),
        onBack: _backToPassword,
      );
    }
    if (_code && codeSent) {
      return CodeEntryPanel(
        message: l10n.t('login.codeSent'),
        notice: notice,
        controller: code,
        codeLabel: l10n.t('login.codeField'),
        error: error,
        busy: busy,
        verifyLabel: l10n.t('login.codeVerify'),
        resendLabel: l10n.t('login.codeResend'),
        backLabel: l10n.t('login.magicBack'),
        onVerify: _submit,
        onResend: _resendCode,
        onBack: _backToPassword,
      );
    }
    return AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BlockField(
            controller: email,
            label: l10n.t(_register ? 'register.email' : 'login.username'),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            errorText: _wrong(email),
            onChanged: (_) => _typed(email),
            onSubmitted: _magic || _code ? (_) => _submit() : null,
          ),
          if (_register) ...[
            const SizedBox(height: Cobalt.space3),
            BlockField(
              controller: username,
              label: l10n.t('register.username'),
              maxLength: 60,
              errorText: _wrong(username),
              onChanged: (_) => _typed(username),
            ),
            if (inviteRequired) ...[
              const SizedBox(height: Cobalt.space3),
              BlockField(controller: invite, label: l10n.t('register.invite')),
            ],
          ],
          if (!_magic && !_code) ...[
            const SizedBox(height: Cobalt.space3),
            BlockField(
              controller: password,
              label: l10n.t(_register ? 'register.password' : 'login.password'),
              obscure: true,
              revealLabel: l10n.t('login.showPassword'),
              hideLabel: l10n.t('login.hidePassword'),
              autofillHints: [
                _register ? AutofillHints.newPassword : AutofillHints.password,
              ],
              helper: _register ? l10n.t('register.passwordHint') : null,
              errorText: _wrong(password),
              onChanged: (_) => _typed(password),
              onSubmitted: (_) => _submit(),
            ),
            if (!_register) ...[
              const SizedBox(height: Cobalt.space3),
              RememberMeRow(
                value: _rememberMe,
                label: l10n.t('login.rememberMe'),
                onChanged: (v) => setState(() => _rememberMe = v),
              ),
            ],
          ],
          if (error != null) ...[
            const SizedBox(height: Cobalt.space3),
            BlockBanner(message: error!),
          ],
          const SizedBox(height: Cobalt.space6),
          BlockButton(
            label: l10n.t(switch (_mode) {
              _LoginMode.magic => 'login.magicSubmit',
              _LoginMode.code => 'login.codeSubmit',
              _ => _register ? 'register.submit' : 'login.loginButton',
            }),
            expand: true,
            busy: busy,
            onPressed: _submit,
          ),
          if (_magic || _code) ...[
            const SizedBox(height: Cobalt.space1),
            AuthFormLink('login.magicBack', onPressed: _backToPassword),
          ] else if (_register)
            AuthFormLink('register.haveAccount', onPressed: widget.onSwitch)
          else
            AuthLoginAlternatives(
              mailOff: mailOff,
              onMagic: () => _switchTo(_LoginMode.magic),
              onCode: () => _switchTo(_LoginMode.code),
              onSwitch: widget.onSwitch,
            ),
        ],
      ),
    );
  }
}
