import 'package:flutter/material.dart';
import '../widgets/content_width.dart';

import '../services/update_service.dart';
import 'release_history_screen.dart';
import '../utils/l10n.dart';
import '../widgets/app_logo.dart';
import '../widgets/page_hint.dart';
import '../widgets/pattern_background.dart';
import '../widgets/update_sheet.dart';

/// About KeepTang: the logo and version, a check for updates, what the app
/// does, and the open-source licences.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

enum _Check { idle, checking, latest, failed }

class _AboutScreenState extends State<AboutScreen> {
  _Check _check = _Check.idle;

  String get _versionLabel {
    final build = UpdateService.currentBuild;
    final version = UpdateService.currentVersion;
    return build == null ? version : '$version ($build)';
  }

  Future<void> _checkForUpdate() async {
    setState(() => _check = _Check.checking);
    try {
      final release = await UpdateService.newer();
      if (!mounted) return;
      if (release == null) {
        setState(() => _check = _Check.latest);
      } else {
        setState(() => _check = _Check.idle);
        await showUpdateSheet(context, release);
      }
    } catch (_) {
      if (mounted) setState(() => _check = _Check.failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final features = [
      (
        Icons.document_scanner_rounded,
        'aboutFeatureSlips',
        'aboutFeatureSlipsDesc'
      ),
      (
        Icons.account_balance_wallet_rounded,
        'aboutFeatureAccounts',
        'aboutFeatureAccountsDesc'
      ),
      (Icons.donut_large_rounded, 'aboutFeatureChart', 'aboutFeatureChartDesc'),
      (Icons.lock_rounded, 'aboutFeaturePrivate', 'aboutFeaturePrivateDesc'),
    ];
    final status = switch (_check) {
      _Check.idle => null,
      _Check.checking => T.get('updateChecking'),
      _Check.latest => T.get('updateLatest'),
      _Check.failed => T.get('updateFailed'),
    };

    return PatternBackground(
      pattern: BgPattern.circuit,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text(T.get('aboutTitle'))),
        body: ContentWidth(
            child: ListView(
          padding: EdgeInsets.fromLTRB(
              20, 4, 20, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            PageHint(T.get('aboutHint')),
            const SizedBox(height: 8),
            // Who we are: the logo, the name and the version.
            Center(
              child: Column(children: [
                const AppLogo(size: 96, semanticLabel: 'KeepTang'),
                const SizedBox(height: 16),
                Text(T.get('appTitle'),
                    style: theme.textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(T.get('aboutTagline'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(color: scheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                      T
                          .get('app_version')
                          .replaceAll('{version}', _versionLabel),
                      style: theme.textTheme.labelLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
            const SizedBox(height: 20),
            if (UpdateService.supported) ...[
              SizedBox(
                height: 52,
                child: FilledButton.tonalIcon(
                  onPressed: _check == _Check.checking ? null : _checkForUpdate,
                  icon: _check == _Check.checking
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.system_update_rounded),
                  label: Text(T.get('aboutCheckUpdate'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
              AnimatedSize(
                duration: const Duration(milliseconds: 200),
                child: status == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                  _check == _Check.failed
                                      ? Icons.error_outline_rounded
                                      : Icons.check_circle_rounded,
                                  size: 18,
                                  color: _check == _Check.failed
                                      ? scheme.error
                                      : scheme.primary),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(status,
                                    style: TextStyle(
                                        color: scheme.onSurfaceVariant)),
                              ),
                            ]),
                      ),
              ),
            ],
            SectionTitle(T.get('aboutWhat'),
                padding: const EdgeInsets.fromLTRB(2, 24, 2, 10)),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final (i, f) in features.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 68),
                  ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: .12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(f.$1, size: 22, color: scheme.primary),
                    ),
                    title: Text(T.get(f.$2),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(T.get(f.$3)),
                  ),
                ],
              ]),
            ),
            SectionTitle(T.get('aboutMore'),
                padding: const EdgeInsets.fromLTRB(2, 24, 2, 10)),
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                ListTile(
                  key: const ValueKey('about-history'),
                  leading: const Icon(Icons.history_rounded),
                  title: Text(T.get('historyTitle')),
                  subtitle: Text(T.get('historySubtitle')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                          builder: (_) => const ReleaseHistoryScreen())),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.code_rounded),
                  title: Text(T.get('aboutMadeWith')),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(T.get('aboutLicenses')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: T.get('appTitle'),
                    applicationVersion: _versionLabel,
                    applicationLegalese: T.get('aboutCopyright'),
                    applicationIcon: const Padding(
                      padding: EdgeInsets.all(12),
                      child: AppLogo(size: 56),
                    ),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(T.get('aboutCopyright'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ),
          ],
        )),
      ),
    );
  }
}
