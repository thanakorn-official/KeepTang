import '../widgets/pattern_background.dart';
import 'package:flutter/material.dart';

import '../onboarding/onboarding_flow.dart';
import '../services/guest_service.dart';
import '../utils/l10n.dart';
import '../widgets/app_logo.dart';
import '../widgets/skeleton_loader.dart';
import 'dashboard_screen.dart';
import '../widgets/scramble_text.dart';

/// Entry point for Guest identities. Creating a new Guest now runs the shared
/// onboarding flow (username, categories, accounts, slips, review); this
/// screen keeps restoring an existing Guest ID.
class GuestSetupScreen extends StatefulWidget {
  const GuestSetupScreen({super.key, this.startRestoring = true});

  /// Opens directly on the restore form (the screen's remaining job).
  final bool startRestoring;

  @override
  State<GuestSetupScreen> createState() => _GuestSetupScreenState();
}

class _GuestSetupScreenState extends State<GuestSetupScreen> {
  final _guestIdController = TextEditingController();
  late bool _restoring = widget.startRestoring;
  bool _busy = false;
  String? _errorKey;

  @override
  void dispose() {
    _guestIdController.dispose();
    super.dispose();
  }

  void _createNew() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const OnboardingFlow()),
    );
  }

  Future<void> _restore() async {
    if (_busy) return;
    final id = _guestIdController.text.trim();
    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: ScrambleText(T.get('restoreGuestIdEmpty'))),
      );
      return;
    }
    setState(() {
      _busy = true;
      _errorKey = null;
    });
    try {
      final restored = await GuestService.restoreGuest(id);
      if (!mounted) return;
      if (!restored) {
        setState(() => _errorKey = 'restoreGuestIdNotFound');
        return;
      }
      await GuestService.restoreCustomSettings();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const DashboardScreen()),
        (_) => false,
      );
    } catch (_) {
      if (mounted) setState(() => _errorKey = 'restoreGuestIdError');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PatternBackground(
        pattern: BgPattern.grid,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(),
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppLogo(size: 88, semanticLabel: T.get('appTitle')),
                      const SizedBox(height: 14),
                      ScrambleText(T.get('appTitle'),
                          style: const TextStyle(
                              fontSize: 30, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      ScrambleText(
                        T.get(_restoring
                            ? 'restoreTagline'
                            : 'guestAccessPrompt'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 18),
                      if (_restoring) ...[
                        TextField(
                          controller: _guestIdController,
                          enabled: !_busy,
                          maxLength: 50,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _restore(),
                          decoration: InputDecoration(
                            labelText: T.get('restoreGuestIdLabel'),
                            prefixIcon: const Icon(Icons.vpn_key_rounded),
                            counterText: '',
                          ),
                        ),
                        if (_errorKey != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Semantics(
                              liveRegion: true,
                              child: ScrambleText(T.get(_errorKey!),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: scheme.error)),
                            ),
                          ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: FilledButton(
                            onPressed: _busy ? null : _restore,
                            child: _busy
                                ? const SkeletonPulse(
                                    child:
                                        SkeletonBlock(width: 110, height: 18))
                                : ScrambleText(T.get('restoreButton')),
                          ),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _createNew,
                          child: ScrambleText(T.get('createGuestId')),
                        ),
                      ] else ...[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _createNew,
                            icon: const Icon(Icons.person_add_rounded),
                            label: ScrambleText(T.get('createGuestId')),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => setState(() => _restoring = true),
                            icon: const Icon(Icons.key_rounded),
                            label: ScrambleText(T.get('useExistingGuestId')),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ));
  }
}
