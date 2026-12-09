import '../widgets/pattern_background.dart';
import 'package:flutter/material.dart';

import '../services/account_service.dart';
import '../services/guest_migration_service.dart';
import '../services/guest_service.dart';
import '../utils/l10n.dart';
import 'account_screen.dart';
import 'splash_screen.dart';
import '../widgets/scramble_text.dart';

/// Converts the active Guest into a registered account. Guest data is copied,
/// verified, and only then does the app switch to the account. The Guest's
/// cloud data is never deleted by this flow.
class GuestUpgradeScreen extends StatefulWidget {
  const GuestUpgradeScreen({super.key});

  @override
  State<GuestUpgradeScreen> createState() => _GuestUpgradeScreenState();
}

class _GuestUpgradeScreenState extends State<GuestUpgradeScreen> {
  bool _migrating = false;
  MigrationReport? _report;

  Future<void> _start() async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AccountScreen(
          embedded: true,
          onAuthenticated: (ctx) async => Navigator.of(ctx).pop(true),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _migrate();
  }

  Future<void> _migrate() async {
    setState(() {
      _migrating = true;
      _report = null;
    });
    final report = await GuestMigrationService.migrateActiveGuest();
    if (!mounted) return;
    if (!report.ok) {
      // Leave the Guest session untouched: sign the account out so the app
      // keeps opening the (intact) Guest workspace, then allow a retry.
      await AccountService.signOut();
      await AccountService.continueAsGuest();
    }
    setState(() {
      _migrating = false;
      _report = report;
    });
  }

  Future<void> _finish() async {
    // Only now, after verification succeeded, end the local Guest session.
    // The cloud Guest data is kept (restorable with its Guest ID).
    await GuestService.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SplashScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_migrating,
      child: PatternBackground(
          pattern: BgPattern.circuit,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(title: ScrambleText(T.get('obUpgradeTitle'))),
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: _migrating
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(),
                              const SizedBox(height: 16),
                              ScrambleText(T.get('obMigrating')),
                            ],
                          )
                        : report == null || !report.ok
                            ? Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  ScrambleText(T.get('obUpgradeDesc')),
                                  if (report != null) ...[
                                    const SizedBox(height: 16),
                                    Semantics(
                                      liveRegion: true,
                                      child: ScrambleText(
                                          T.get('obMigrationFailed'),
                                          style:
                                              TextStyle(color: scheme.error)),
                                    ),
                                  ],
                                  const SizedBox(height: 24),
                                  FilledButton(
                                    onPressed: _start,
                                    child: ScrambleText(T.get(report == null
                                        ? 'obUpgradeStart'
                                        : 'obRetry')),
                                  ),
                                ],
                              )
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Icon(Icons.check_circle_rounded,
                                      size: 72, color: scheme.primary),
                                  const SizedBox(height: 12),
                                  ScrambleText(T.get('obMigrationDone'),
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge),
                                  const SizedBox(height: 12),
                                  Text(
                                      '${T.get('obMigrationCopied')}: ${report.copied}'),
                                  Text(
                                      '${T.get('obMigrationAlready')}: ${report.alreadyPresent}'),
                                  Text(
                                      '${T.get('obMigrationDup')}: ${report.duplicates}'),
                                  const SizedBox(height: 24),
                                  FilledButton(
                                    onPressed: _finish,
                                    child: ScrambleText(T.get('obEnterApp')),
                                  ),
                                ],
                              ),
                  ),
                ),
              ),
            ),
          )),
    );
  }
}
