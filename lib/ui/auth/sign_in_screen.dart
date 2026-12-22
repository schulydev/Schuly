import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:forui/forui.dart';

import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../update/check_for_updates.dart';
import '../core/ui/kit.dart';
import '../core/ui/motion.dart';
import 'provider_buttons.dart';
import '../privacy/privacy_notice_screen.dart';
import '../../utils/device_strings.dart';

enum _Step { signIn, register, code, verifyEmail, forgot }

/// Native sign-in against the Schuly server: sign in, create an account, the
/// two-factor code step and a password reset request. Pops with true once signed in.
class SignInScreen extends StatefulWidget {
  final bool register;

  const SignInScreen({this.register = false, super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  late _Step _step = widget.register ? _Step.register : _Step.signIn;
  final _identifier = TextEditingController();
  final _userName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  TwoFactorChallenge? _challenge;
  EmailVerificationChallenge? _emailChallenge;
  Timer? _resendTimer;
  int _resendLeft = 0;
  String? _emailNotice;
  bool _rememberDevice = true;
  bool _usingRecoveryCode = false;
  bool _busy = false;
  String? _error;
  String? _notice;
  List<SignInProvider> _providers = const [];

  @override
  void initState() {
    super.initState();
    AuthService.providers().then((providers) {
      if (mounted) setState(() => _providers = providers);
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    for (final c in [_identifier, _userName, _email, _password, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  void _go(_Step step) {
    if (step != _Step.verifyEmail) _stopResendTimer();
    setState(() {
      _step = step;
      _error = null;
      _notice = null;
      _emailNotice = null;
      _code.clear();
    });
  }

  void _stopResendTimer() {
    _resendTimer?.cancel();
    _resendTimer = null;
    _resendLeft = 0;
  }

  void _startResendCountdown(Duration wait) {
    _resendTimer?.cancel();
    setState(() => _resendLeft = wait.inSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _resendLeft <= 1) {
        timer.cancel();
        if (mounted) setState(() => _resendLeft = 0);
        return;
      }
      setState(() => _resendLeft--);
    });
  }

  void _enterEmailVerification(EmailVerificationChallenge pending) {
    _emailChallenge = pending;
    _code.clear();
    _error = null;
    _emailNotice = null;
    _step = _Step.verifyEmail;
    _startResendCountdown(const Duration(seconds: 60));
  }

  /// Continues after a sign-in step: done, a two-factor code, or an email code.
  void _continue(AuthNext? next) {
    if (next == null) {
      if (mounted) Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      final verification = next.emailVerification;
      if (verification != null) {
        _enterEmailVerification(verification);
      } else {
        _stopResendTimer();
        _challenge = next.twoFactor;
        _code.clear();
        _step = _Step.code;
      }
    });
  }

  String _emailErrorText(AppLocalizations l, EmailCodeException e) => switch (e.kind) {
        EmailCodeErrorKind.invalidCode => l.verifyEmailInvalidCode,
        EmailCodeErrorKind.codeExpired => l.verifyEmailExpired,
        EmailCodeErrorKind.invalidGrant => l.verifyEmailGone,
        EmailCodeErrorKind.rateLimited => l.verifyEmailRateLimited,
        EmailCodeErrorKind.notificationFailed => l.verifyEmailSendFailed,
        EmailCodeErrorKind.other => l.verifyEmailGeneric,
      };

  Future<void> _verifyEmail() async {
    final l = AppLocalizations.of(context)!;
    final pending = _emailChallenge!;
    setState(() {
      _busy = true;
      _error = null;
      _emailNotice = null;
    });
    try {
      final next = await AuthService.verifyEmailCode(pending, _code.text.trim());
      _continue(next);
    } on EmailCodeException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _emailErrorText(l, e);
        if (e.kind == EmailCodeErrorKind.invalidCode || e.kind == EmailCodeErrorKind.codeExpired) _code.clear();
      });
      if (e.kind == EmailCodeErrorKind.invalidGrant) {
        _stopResendTimer();
        setState(() {
          _step = _Step.signIn;
          _error = _emailErrorText(l, e);
        });
      }
      if (e.kind == EmailCodeErrorKind.rateLimited && e.retryAfter != null) _startResendCountdown(e.retryAfter!);
    } catch (_) {
      if (mounted) setState(() => _error = l.verifyEmailGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendEmail() async {
    final l = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _error = null;
      _emailNotice = null;
    });
    try {
      await AuthService.resendEmailCode(_emailChallenge!);
      if (!mounted) return;
      setState(() => _emailNotice = l.verifyEmailResent);
      _startResendCountdown(const Duration(seconds: 60));
    } on EmailCodeException catch (e) {
      if (!mounted) return;
      setState(() => _error = _emailErrorText(l, e));
      if (e.kind == EmailCodeErrorKind.rateLimited) _startResendCountdown(e.retryAfter ?? const Duration(seconds: 60));
      if (e.kind == EmailCodeErrorKind.invalidGrant) {
        _stopResendTimer();
        setState(() => _step = _Step.signIn);
      }
    } catch (_) {
      if (mounted) setState(() => _error = l.verifyEmailGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = AppLocalizations.of(context)!.signInUnreachable);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit() async {
    switch (_step) {
      case _Step.signIn:
        await _run(() async {
          _continue(await AuthService.signIn(_identifier.text.trim(), _password.text));
        });
      case _Step.verifyEmail:
        await _verifyEmail();
      case _Step.code:
        await _run(() async {
          try {
            await AuthService.verifyCode(_challenge!, _code.text.trim(), rememberDevice: _rememberDevice);
          } on AuthException catch (e) {
            _code.clear();
            if (e.statusCode == 429 || _usingRecoveryCode) rethrow;
            throw AuthException(deviceStrings().authCodeRejected);
          }
          if (mounted) Navigator.of(context).pop(true);
        });
      case _Step.register:
        await _run(() async {
          final pending = await AuthService.register(_userName.text.trim(), _email.text.trim(), _password.text);
          if (pending != null) {
            setState(() => _enterEmailVerification(pending));
          } else if (mounted) {
            Navigator.of(context).pop(true);
          }
        });
      case _Step.forgot:
        await _run(() async {
          await AuthService.requestPasswordReset(_email.text.trim());
          if (mounted) setState(() => _notice = AppLocalizations.of(context)!.signInResetSent(_email.text.trim()));
        });
    }
  }

  Future<void> _signInWith(SignInProvider provider) => _run(() async {
        _continue(await AuthService.signInWithProvider(provider.key));
      });

  String get _title {
    final t = AppLocalizations.of(context)!;
    return switch (_step) {
      _Step.signIn => t.signInTitleSignIn,
      _Step.register => t.signInTitleRegister,
      _Step.code => t.signInTitleCode,
      _Step.verifyEmail => t.verifyEmailTitle,
      _Step.forgot => t.signInTitleForgot,
    };
  }

  String get _subtitle {
    final t = AppLocalizations.of(context)!;
    return switch (_step) {
      _Step.signIn => t.signInSubSignIn,
      _Step.register => t.signInSubRegister,
      _Step.code => _usingRecoveryCode ? t.signInSubRecovery : t.signInSubCode,
      _Step.verifyEmail => _emailChallenge!.isCode ? t.verifyEmailBody(_emailChallenge!.email) : t.verifyEmailLinkBody,
      _Step.forgot => t.signInSubForgot,
    };
  }

  String get _action {
    final t = AppLocalizations.of(context)!;
    return switch (_step) {
      _Step.signIn => t.signInActionContinue,
      _Step.register => t.signInActionRegister,
      _Step.code => t.signInActionVerify,
      _Step.verifyEmail => t.verifyEmailVerify,
      _Step.forgot => t.signInActionReset,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final t = AppLocalizations.of(context)!;
    return FScaffold(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: BarButton(
                icon: FIcons.arrowLeft,
                semanticsLabel: t.back,
                onPress: () => _step == _Step.code || _step == _Step.verifyEmail || _step == _Step.forgot ? _go(_Step.signIn) : Navigator.of(context).pop(false),
              ),
            ),
            const SizedBox(height: 28),
            FadeSwap(
              child: Column(
                key: ValueKey(_step),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_title, style: theme.typography.xl2.copyWith(fontWeight: FontWeight.w600, letterSpacing: -1.1)),
                  const SizedBox(height: 6),
                  Text(_subtitle, style: theme.typography.lg.copyWith(color: theme.colors.mutedForeground)),
                ],
              ),
            ),
            const SizedBox(height: 28),
            AutofillGroup(
              child: RiseIn(
                key: ValueKey(_step),
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  if (_step == _Step.signIn) ...[
                    FTextField(
                      control: FTextFieldControl.managed(controller: _identifier),
                      label: Text(t.signInIdentifier),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.username, AutofillHints.email],
                      autocorrect: false,
                    ),
                    FTextField(
                      control: FTextFieldControl.managed(controller: _password),
                      label: Text(t.signInPassword),
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.password],
                      onSubmit: (_) => _busy ? null : _submit(),
                    ),
                  ],
                  if (_step == _Step.register) ...[
                    FTextField(
                      control: FTextFieldControl.managed(controller: _userName),
                      label: Text(t.signInUsername),
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newUsername],
                      autocorrect: false,
                    ),
                    FTextField(
                      control: FTextFieldControl.managed(controller: _email),
                      label: Text(t.signInEmail),
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                    ),
                    FTextField(
                      control: FTextFieldControl.managed(controller: _password),
                      label: Text(t.signInPassword),
                      description: Text(t.signInPasswordHint),
                      obscureText: true,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.newPassword],
                    ),
                  ],
                  if (_step == _Step.code) ...[
                    FTextField(
                      control: FTextFieldControl.managed(controller: _code),
                      label: Text(_usingRecoveryCode ? t.signInRecoveryCode : t.signInAuthCode),
                      keyboardType: _usingRecoveryCode ? TextInputType.text : TextInputType.number,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      autocorrect: false,
                      onSubmit: (_) => _busy ? null : _submit(),
                    ),
                    FCheckbox(
                      label: Text(t.signInRemember),
                      value: _rememberDevice,
                      onChange: (value) => setState(() => _rememberDevice = value),
                    ),
                  ],
                  if (_step == _Step.verifyEmail && _emailChallenge!.isCode)
                    FTextField(
                      control: FTextFieldControl.managed(
                        controller: _code,
                        onChange: (value) {
                          if (value.text.length == 6 && !_busy) _verifyEmail();
                        },
                      ),
                      label: Text(AppLocalizations.of(context)!.verifyEmailCodeLabel),
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      autofillHints: const [AutofillHints.oneTimeCode],
                      autocorrect: false,
                      autofocus: true,
                      onSubmit: (_) => _busy ? null : _verifyEmail(),
                    ),
                  if (_step == _Step.forgot)
                    FTextField(
                      control: FTextFieldControl.managed(controller: _email),
                      label: Text(t.signInEmail),
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      autocorrect: false,
                    ),
                  if (_error != null) Text(_error!, style: theme.typography.sm.copyWith(color: theme.colors.destructive)),
                  if (_emailNotice != null) Text(_emailNotice!, style: theme.typography.sm.copyWith(color: theme.colors.foreground)),
                  if (_notice != null) Text(_notice!, style: theme.typography.sm.copyWith(color: theme.colors.foreground)),
                  FButton(
                    style: blockButton(FButtonStyle.primary),
                    onPress: _busy || (_step == _Step.verifyEmail && !_emailChallenge!.isCode) ? null : _submit,
                    child: _busy ? const SizedBox(width: 16, height: 16, child: FCircularProgress()) : Text(_action),
                  ),
                  if (_step == _Step.signIn) ...[
                    if (_providers.isNotEmpty) ProviderButtons(providers: _providers, busy: _busy, onSelect: _signInWith),
                    FButton(style: FButtonStyle.ghost(), onPress: () => _go(_Step.forgot), child: Text(t.signInForgotLink)),
                    FButton(style: blockButton(FButtonStyle.outline), onPress: () => _go(_Step.register), child: Text(t.signInCreateLink)),
                  ],
                  if (_step == _Step.register && _providers.isNotEmpty) ProviderButtons(providers: _providers, busy: _busy, onSelect: _signInWith),
                  if (_step == _Step.register) const PrivacyNoticeText(),
                  if (_step == _Step.register) FButton(style: FButtonStyle.ghost(), onPress: () => _go(_Step.signIn), child: Text(t.signInHaveAccount)),
                  if (_step == _Step.signIn || _step == _Step.register) const CheckForUpdatesLink(),
                  if (_step == _Step.verifyEmail) ...[
                    FButton(
                      style: blockButton(FButtonStyle.outline),
                      onPress: _busy || _resendLeft > 0 ? null : _resendEmail,
                      child: Text(_resendLeft > 0 ? AppLocalizations.of(context)!.verifyEmailResendIn(_resendLeft) : AppLocalizations.of(context)!.verifyEmailResend),
                    ),
                    FButton(style: FButtonStyle.ghost(), onPress: () => _go(_Step.signIn), child: Text(AppLocalizations.of(context)!.verifyEmailBack)),
                  ],
                  if (_step == _Step.code)
                    FButton(
                      style: FButtonStyle.ghost(),
                      onPress: () => setState(() {
                        _usingRecoveryCode = !_usingRecoveryCode;
                        _code.clear();
                        _error = null;
                      }),
                      child: Text(_usingRecoveryCode ? t.signInUseAuthenticator : t.signInUseRecovery),
                    ),
                ],
              )),
            ),
          ],
        ),
      ),
    );
  }
}
