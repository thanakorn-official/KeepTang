import '../widgets/pattern_background.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../widgets/content_width.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../services/account_service.dart';
import '../services/guest_service.dart';
import '../utils/l10n.dart';
import 'account_screen.dart';
import 'guest_upgrade_screen.dart';
import 'splash_screen.dart';
import '../widgets/scramble_text.dart';
import '../utils/dispose_later.dart';

class AccountManagementScreen extends StatefulWidget {
  const AccountManagementScreen({super.key});

  @override
  State<AccountManagementScreen> createState() =>
      _AccountManagementScreenState();
}

class _AccountManagementScreenState extends State<AccountManagementScreen> {
  bool _busy = false;

  bool get _isMember => AccountService.user != null;

  void _message([String? message]) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message ?? T.get('authUnavailable'))),
    );
  }

  void _openSplash() {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (_) => false,
    );
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: GuestService.workspaceName);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: ScrambleText(T.get('changeUsername')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 30,
          decoration: InputDecoration(
            labelText: T.get('usernameLabel'),
            prefixIcon: const Icon(Icons.person_outline_rounded),
            counterText: '',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: ScrambleText(T.get('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: ScrambleText(T.get('save')),
          ),
        ],
      ),
    );
    final name = controller.text.trim();
    disposeAfterClose([controller]);
    if (saved != true || !mounted) return;
    if (name.isEmpty) {
      _message(T.get('usernameEmpty'));
      return;
    }

    try {
      if (_isMember) {
        await AccountService.updateDisplayName(name);
      } else {
        await GuestService.setUsername(name);
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) _message();
    }
  }

  Future<void> _changeEmail() async {
    final member = AccountService.user;
    if (member == null || _busy) return;

    final formKey = GlobalKey<FormState>();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    try {
      final values = await showDialog<Map<String, String>>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: ScrambleText(T.get('changeEmail')),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScrambleText(T.get('changeEmailHelp')),
                const SizedBox(height: 16),
                TextFormField(
                  controller: emailController,
                  autofocus: true,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  decoration: InputDecoration(labelText: T.get('newEmail')),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                        ? null
                        : T.get('authInvalidEmail');
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: passwordController,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(labelText: T.get('authPassword')),
                  validator: (value) => (value?.isNotEmpty ?? false)
                      ? null
                      : T.get('authPasswordRequired'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: ScrambleText(T.get('cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(dialogContext, {
                  'email': emailController.text.trim(),
                  'password': passwordController.text,
                });
              },
              child: ScrambleText(T.get('save')),
            ),
          ],
        ),
      );
      if (values == null || !mounted) return;
      if (values['email']!.toLowerCase() == member.email?.toLowerCase()) {
        _message(T.get('emailSameAsCurrent'));
        return;
      }

      setState(() => _busy = true);
      await AccountService.changeEmail(values['email']!, values['password']!);
      if (mounted) {
        _message(
          T
              .get('emailVerificationSent')
              .replaceAll('{email}', values['email']!),
        );
      }
    } on FirebaseAuthException catch (error) {
      if (mounted) {
        _message(_accountErrorMessage(error.code, emailChange: true));
      }
    } catch (_) {
      if (mounted) _message(T.get('emailChangeError'));
    } finally {
      disposeAfterClose([emailController, passwordController]);
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<void> _sendPasswordReset() async {
    final email = AccountService.user?.email;
    if (email == null || _busy) return;
    setState(() => _busy = true);
    try {
      await AccountService.sendPasswordReset(email, languageNotifier.value);
      if (mounted) _message(T.get('passwordResetSent'));
    } on FirebaseAuthException catch (error) {
      if (mounted) _message(_accountErrorMessage(error.code));
    } catch (_) {
      if (mounted) _message(T.get('authUnavailable'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteMember() async {
    if (!_isMember || _busy) return;
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    try {
      final password = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: Icon(
            Icons.delete_forever_rounded,
            color: Theme.of(dialogContext).colorScheme.error,
            size: 32,
          ),
          title: ScrambleText(T.get('deleteAccountTitle')),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ScrambleText(T.get('deleteAccountWarning')),
                const SizedBox(height: 16),
                TextFormField(
                  controller: passwordController,
                  autofocus: true,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: InputDecoration(labelText: T.get('authPassword')),
                  validator: (value) => (value?.isNotEmpty ?? false)
                      ? null
                      : T.get('authPasswordRequired'),
                ),
                const SizedBox(height: 4),
                ScrambleText(
                  T.get('reauthenticateHelp'),
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: ScrambleText(T.get('cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(dialogContext).colorScheme.error,
                foregroundColor: Theme.of(dialogContext).colorScheme.onError,
              ),
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(dialogContext, passwordController.text);
              },
              child: ScrambleText(T.get('deleteAccountConfirm')),
            ),
          ],
        ),
      );
      if (password == null || !mounted) return;

      setState(() => _busy = true);
      await AccountService.deleteCurrentAccount(password);
      if (mounted) _openSplash();
    } on AccountDeletionAfterDataRemovalException {
      if (mounted) _message(T.get('accountAuthDeleteFailed'));
    } on FirebaseAuthException catch (error) {
      if (mounted) _message(_accountErrorMessage(error.code));
    } on FirebaseException {
      if (mounted) _message(T.get('accountDataDeleteFailed'));
    } catch (_) {
      if (mounted) _message(T.get('authUnavailable'));
    } finally {
      disposeAfterClose([passwordController]);
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteGuest() async {
    if (_isMember || !GuestService.hasActiveGuest || _busy) return;
    final guestId = GuestService.guestId;
    final controller = TextEditingController();
    final formKey = GlobalKey<FormState>();
    try {
      final confirmedId = await showDialog<String>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            icon: Icon(
              Icons.delete_forever_rounded,
              color: Theme.of(dialogContext).colorScheme.error,
              size: 32,
            ),
            title: ScrambleText(T.get('deleteGuestTitle')),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ScrambleText(T.get('deleteGuestWarning')),
                  const SizedBox(height: 12),
                  SelectableText(
                    guestId,
                    style: Theme.of(dialogContext).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: controller,
                    autofocus: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: T.get('deleteGuestTypeId'),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                    validator: (value) => value == guestId
                        ? null
                        : T.get('deleteGuestIdMismatch'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: ScrambleText(T.get('cancel')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                  foregroundColor: Theme.of(dialogContext).colorScheme.onError,
                ),
                onPressed: controller.text == guestId
                    ? () {
                        if (formKey.currentState?.validate() != true) return;
                        Navigator.pop(dialogContext, controller.text);
                      }
                    : null,
                child: ScrambleText(T.get('deleteAccountConfirm')),
              ),
            ],
          ),
        ),
      );
      if (confirmedId != guestId || !mounted) return;

      setState(() => _busy = true);
      await GuestService.deleteCurrentGuest();
      if (mounted) _openSplash();
    } on FirebaseException {
      if (mounted) _message(T.get('accountDataDeleteFailed'));
    } catch (_) {
      if (mounted) _message(T.get('authUnavailable'));
    } finally {
      disposeAfterClose([controller]);
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  String _accountErrorMessage(String code, {bool emailChange = false}) =>
      switch (code) {
        'wrong-password' ||
        'invalid-credential' =>
          T.get('authCurrentPasswordIncorrect'),
        'requires-recent-login' => T.get('authReauthenticationRequired'),
        'network-request-failed' => T.get('authNetworkError'),
        'too-many-requests' => T.get('authTooManyAttempts'),
        'email-already-in-use' => T.get('emailAlreadyInUse'),
        'invalid-email' => T.get('authInvalidEmail'),
        'unsupported-provider' => T.get('unsupportedAccountProvider'),
        _ => T.get(emailChange ? 'emailChangeError' : 'authUnavailable'),
      };

  Future<void> _signOut() async {
    if (_busy) return;
    final member = _isMember;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: ScrambleText(T.get('signOutConfirmTitle')),
        content: ScrambleText(
          T.get(member ? 'authSignOutHelp' : 'signOutConfirmContent'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: ScrambleText(T.get('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: ScrambleText(T.get('signOutConfirm')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      if (member) {
        await AccountService.signOut();
      } else {
        await GuestService.signOut();
      }
      if (mounted) _openSplash();
    } catch (_) {
      if (mounted) _message();
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  void _copyGuestId() {
    Clipboard.setData(ClipboardData(text: GuestService.recoveryCode));
    _message(T.get('guestIdCopied'));
  }

  Widget _heading(String key) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 10),
        child: ScrambleText(
          T.get(key),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 14,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  Widget _identityCard() {
    final member = AccountService.user;
    final name = GuestService.workspaceName ?? '';
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF0A665E),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 29,
                backgroundColor: Colors.white,
                child: Text(
                  initial,
                  style: const TextStyle(
                    color: Color(0xFF0A665E),
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      member?.email ?? T.get('guestMode'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: const Color(0xFFE3F3F0),
                          ),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: T.get('changeUsername'),
                onPressed: _busy ? null : _editName,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.edit_rounded),
              ),
            ],
          ),
          if (member == null) ...[
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: ListTile(
                dense: true,
                title: ScrambleText(
                  T.get('guestIdLabel'),
                  style: const TextStyle(color: Colors.white70),
                ),
                subtitle: SelectableText(
                  GuestService.recoveryCode,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                trailing: IconButton(
                  tooltip: T.get('copyGuestId'),
                  onPressed: _copyGuestId,
                  color: Colors.white,
                  icon: const Icon(Icons.copy_rounded),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _memberActions() => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (_busy)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [
                    const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 10),
                    ScrambleText(T.get('accountActionWorking')),
                  ],
                ),
              ),
            ListTile(
              enabled: !_busy,
              leading: const Icon(Icons.alternate_email_rounded),
              title: ScrambleText(T.get('changeEmail')),
              subtitle: ScrambleText(T.get('emailVerificationHelpShort')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _changeEmail,
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              enabled: !_busy,
              leading: const Icon(Icons.lock_reset_rounded),
              title: ScrambleText(T.get('resetPasswordLink')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _sendPasswordReset,
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              enabled: !_busy,
              leading: Icon(Icons.delete_outline_rounded, color: colorsError),
              title: ScrambleText(
                T.get('deleteAccount'),
                style: TextStyle(color: colorsError),
              ),
              subtitle: ScrambleText(T.get('deleteAccountWarning')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _deleteMember,
            ),
          ],
        ),
      );

  Color get colorsError => Theme.of(context).colorScheme.error;

  Widget _guestActions() => Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            if (GuestService.hasActiveGuest) ...[
              ListTile(
                enabled: !_busy,
                leading: const Icon(Icons.upgrade_rounded),
                title: ScrambleText(T.get('obSettingsUpgrade')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const GuestUpgradeScreen()),
                ),
              ),
              const Divider(height: 1, indent: 56),
            ],
            ListTile(
              enabled: !_busy,
              leading: const Icon(Icons.person_add_alt_1_rounded),
              title: ScrambleText(T.get('authSignInOrRegister')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AccountScreen()),
              ),
            ),
            const Divider(height: 1, indent: 56),
            ListTile(
              enabled: !_busy,
              leading: Icon(Icons.delete_outline_rounded, color: colorsError),
              title: ScrambleText(
                T.get('deleteGuestAccount'),
                style: TextStyle(color: colorsError),
              ),
              subtitle: ScrambleText(T.get('deleteGuestSubtitle')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _deleteGuest,
            ),
          ],
        ),
      );

  Widget _dangerAction() => Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          enabled: !_busy,
          leading: _busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.logout_rounded),
          title: ScrambleText(T.get('signOut')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _signOut,
        ),
      );

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: languageNotifier,
        builder: (context, _, __) => PatternBackground(
            pattern: BgPattern.circuit,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              appBar: AppBar(title: ScrambleText(T.get('accountManagement'))),
              body: ContentWidth(
                  child: ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  16,
                  20,
                  MediaQuery.of(context).padding.bottom + 28,
                ),
                children: [
                  _identityCard(),
                  _heading(
                      _isMember ? 'accountSecurity' : 'guestAccountActions'),
                  _isMember ? _memberActions() : _guestActions(),
                  _heading('accountSession'),
                  _dangerAction(),
                ],
              )),
            )),
      );
}
