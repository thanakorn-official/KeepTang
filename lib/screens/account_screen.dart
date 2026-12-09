import '../widgets/pattern_background.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../services/account_service.dart';
import '../services/guest_service.dart';
import '../utils/l10n.dart';
import '../widgets/app_logo.dart';
import '../onboarding/onboarding_flow.dart';
import 'splash_screen.dart';
import '../widgets/scramble_text.dart';

enum _AccountForm { signIn, register, reset }

class AccountScreen extends StatefulWidget {
  const AccountScreen({
    super.key,
    this.embedded = false,
    this.onAuthenticated,
    this.startInRegister = false,
  });

  /// Opens on the sign-up form instead of sign in (the start-up flow does
  /// this when the user picks "account": a new user registers first, and an
  /// existing one switches to sign in with one tap).
  final bool startInRegister;

  /// True when shown inside onboarding or the Guest upgrade flow: the
  /// "continue as guest" option is hidden.
  final bool embedded;

  /// Called after a successful sign in / registration instead of opening the
  /// app. Receives this screen's context.
  final Future<void> Function(BuildContext context)? onAuthenticated;

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  late _AccountForm _mode =
      widget.startInRegister ? _AccountForm.register : _AccountForm.signIn;
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  bool _resetSent = false;

  @override
  void dispose() {
    _username.dispose();
    _email.dispose();
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _switchTo(_AccountForm mode) {
    final email = _email.text;
    _form.currentState?.reset();
    _email.text = email;
    _password.clear();
    _confirmation.clear();
    setState(() {
      _mode = mode;
      _error = null;
      _resetSent = false;
      _showPassword = false;
    });
  }

  Future<void> _submit() async {
    if (_busy || _form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _resetSent = false;
    });
    try {
      final email = _email.text.trim();
      if (_mode == _AccountForm.reset) {
        await AccountService.sendPasswordReset(email, languageNotifier.value);
        if (mounted) setState(() => _resetSent = true);
        return;
      }
      if (_mode == _AccountForm.register) {
        await AccountService.register(email, _password.text);
        // The name typed at sign-up becomes the account's display name, so
        // setup does not ask for it again.
        final name = _username.text.trim();
        if (name.isNotEmpty) {
          try {
            await AccountService.updateDisplayName(name);
          } catch (_) {
            // Setup asks for the name again if this did not stick.
          }
        }
      } else {
        await AccountService.signIn(email, _password.text);
      }
      if (!mounted) return;
      TextInput.finishAutofillContext();
      final callback = widget.onAuthenticated;
      if (callback != null) {
        await callback(context);
        return;
      }
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const SplashScreen()),
        (_) => false,
      );
    } on FirebaseAuthException catch (error) {
      if (mounted) setState(() => _error = _errorFor(error.code));
    } catch (_) {
      if (mounted) setState(() => _error = 'authUnavailable');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _errorFor(String code) => switch (code) {
        'invalid-email' => 'authInvalidEmail',
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' ||
        'user-disabled' =>
          'authInvalidCredentials',
        'email-already-in-use' => 'authEmailInUse',
        'weak-password' ||
        'password-does-not-meet-requirements' =>
          'authWeakPassword',
        'too-many-requests' => 'authTooManyAttempts',
        'network-request-failed' => 'authNetworkError',
        'operation-not-allowed' => 'authProviderDisabled',
        _ => 'authUnavailable',
      };

  Future<void> _continueAsGuest() async {
    setState(() => _busy = true);
    try {
      await AccountService.continueAsGuest();
      if (!mounted) return;
      final destination = GuestService.hasActiveGuest
          ? const SplashScreen()
          : const OnboardingFlow();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => destination),
        (_) => false,
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'authUnavailable');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A form box: the label sits above the field at all times so the
  /// example inside is visible before typing.
  InputDecoration _field(String label, String hint, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: .55),
          fontWeight: FontWeight.w400),
      labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      prefixIcon: Padding(
        padding: const EdgeInsets.only(left: 6, right: 2),
        child: Icon(icon, color: scheme.primary),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      filled: true,
      fillColor: scheme.primary.withValues(alpha: .05),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final registering = _mode == _AccountForm.register;
    final resetting = _mode == _AccountForm.reset;
    final theme = Theme.of(context);
    final title = T.get(switch (_mode) {
      _AccountForm.signIn => 'authSignIn',
      _AccountForm.register => 'authRegister',
      _AccountForm.reset => 'authResetPassword',
    });

    return PopScope(
      canPop: !_busy,
      child: PatternBackground(
          pattern: BgPattern.grid,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(actions: [
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => languageNotifier.value =
                        languageNotifier.value == 'th' ? 'en' : 'th',
                icon: const Icon(Icons.language_rounded),
                label: Text(languageNotifier.value == 'th' ? 'EN' : 'ไทย'),
              ),
            ]),
            body: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: AutofillGroup(
                      child: Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Center(child: AppLogo(size: 92)),
                            const SizedBox(height: 8),
                            Text(title,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.headlineMedium
                                    ?.copyWith(fontWeight: FontWeight.w800)),
                            const SizedBox(height: 8),
                            ScrambleText(
                              T.get(resetting
                                  ? 'authResetHelp'
                                  : 'authAccountHelp'),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: 24),
                            Container(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 20, 16, 16),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.surface,
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                    color: theme.colorScheme.outlineVariant
                                        .withValues(alpha: .6)),
                                boxShadow: [
                                  BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: .05),
                                      blurRadius: 24,
                                      offset: const Offset(0, 10)),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (registering) ...[
                                    TextFormField(
                                      controller: _username,
                                      enabled: !_busy,
                                      maxLength: 40,
                                      textCapitalization:
                                          TextCapitalization.words,
                                      autofillHints: const [AutofillHints.name],
                                      textInputAction: TextInputAction.next,
                                      validator: (value) =>
                                          (value ?? '').trim().isEmpty
                                              ? T.get('authUsernameRequired')
                                              : null,
                                      decoration: _field(
                                        T.get('authUsername'),
                                        T.get('authUsernameHint'),
                                        Icons.person_outline_rounded,
                                      ).copyWith(counterText: ''),
                                    ),
                                    const SizedBox(height: 14),
                                  ],
                                  TextFormField(
                                    controller: _email,
                                    enabled: !_busy,
                                    keyboardType: TextInputType.emailAddress,
                                    autofillHints: const [AutofillHints.email],
                                    autocorrect: false,
                                    textInputAction: resetting
                                        ? TextInputAction.done
                                        : TextInputAction.next,
                                    onFieldSubmitted:
                                        resetting ? (_) => _submit() : null,
                                    validator: (value) =>
                                        RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                                .hasMatch(value?.trim() ?? '')
                                            ? null
                                            : T.get('authInvalidEmail'),
                                    decoration: _field(
                                      T.get('authEmail'),
                                      T.get('authEmailHint'),
                                      Icons.mail_outline_rounded,
                                    ),
                                  ),
                                  if (!resetting) ...[
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      controller: _password,
                                      enabled: !_busy,
                                      obscureText: !_showPassword,
                                      enableSuggestions: false,
                                      autocorrect: false,
                                      autofillHints: [
                                        registering
                                            ? AutofillHints.newPassword
                                            : AutofillHints.password,
                                      ],
                                      textInputAction: registering
                                          ? TextInputAction.next
                                          : TextInputAction.done,
                                      onFieldSubmitted:
                                          registering ? null : (_) => _submit(),
                                      validator: (value) {
                                        if (value == null || value.isEmpty) {
                                          return T.get('authPasswordRequired');
                                        }
                                        return registering && value.length < 6
                                            ? T.get('authWeakPassword')
                                            : null;
                                      },
                                      decoration: _field(
                                        T.get('authPassword'),
                                        registering
                                            ? T.get('authPasswordHint')
                                            : '••••••',
                                        Icons.lock_outline_rounded,
                                      ).copyWith(
                                        suffixIcon: IconButton(
                                          tooltip: T.get(_showPassword
                                              ? 'authHidePassword'
                                              : 'authShowPassword'),
                                          onPressed: _busy
                                              ? null
                                              : () => setState(() =>
                                                  _showPassword =
                                                      !_showPassword),
                                          icon: Icon(_showPassword
                                              ? Icons.visibility_off_rounded
                                              : Icons.visibility_rounded),
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (registering) ...[
                                    const SizedBox(height: 14),
                                    TextFormField(
                                      controller: _confirmation,
                                      enabled: !_busy,
                                      obscureText: !_showPassword,
                                      enableSuggestions: false,
                                      autocorrect: false,
                                      autofillHints: const [
                                        AutofillHints.newPassword
                                      ],
                                      textInputAction: TextInputAction.done,
                                      onFieldSubmitted: (_) => _submit(),
                                      validator: (value) =>
                                          value == _password.text
                                              ? null
                                              : T.get('authPasswordMismatch'),
                                      decoration: _field(
                                        T.get('authConfirmPassword'),
                                        T.get('authConfirmHint'),
                                        Icons.lock_reset_rounded,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (_error != null || _resetSent) ...[
                              const SizedBox(height: 12),
                              Semantics(
                                liveRegion: true,
                                child: ScrambleText(
                                  T.get(_error ?? 'authResetSent'),
                                  style: TextStyle(
                                    color: _error == null
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.error,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(56),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18))),
                              onPressed: _busy ? null : _submit,
                              child: _busy
                                  ? const SizedBox.square(
                                      dimension: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : Text(resetting
                                      ? T.get('authSendReset')
                                      : title),
                            ),
                            if (_mode == _AccountForm.signIn) ...[
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _switchTo(_AccountForm.reset),
                                child:
                                    ScrambleText(T.get('authForgotPassword')),
                              ),
                              OutlinedButton(
                                onPressed: _busy
                                    ? null
                                    : () => _switchTo(_AccountForm.register),
                                child: ScrambleText(T.get('authRegister')),
                              ),
                              if (!widget.embedded)
                                TextButton(
                                  onPressed: _busy ? null : _continueAsGuest,
                                  child:
                                      ScrambleText(T.get('authContinueGuest')),
                                ),
                            ] else
                              TextButton(
                                onPressed: _busy
                                    ? null
                                    : () => _switchTo(_AccountForm.signIn),
                                child: ScrambleText(T.get('authBackToSignIn')),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          )),
    );
  }
}
