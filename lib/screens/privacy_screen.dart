import 'package:flutter/material.dart';

import '../services/update_service.dart';
import '../utils/l10n.dart';
import '../widgets/content_width.dart';
import '../widgets/pattern_background.dart';

/// What KeepTang keeps, where, for how long, and what the user can do about
/// it. Every line describes what the app does today (checked against the
/// code): keep it that way when the app changes.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key, this.onExport});

  /// Opens "download my data" (from Settings).
  final VoidCallback? onExport;

  /// (icon, heading key, text key) in reading order.
  static const sections = [
    (Icons.receipt_long_rounded, 'privWhatTitle', 'privWhat'),
    (Icons.cloud_rounded, 'privWhereTitle', 'privWhere'),
    (Icons.document_scanner_rounded, 'privSlipsTitle', 'privSlips'),
    (Icons.block_rounded, 'privNoAdsTitle', 'privNoAds'),
    (Icons.public_rounded, 'privOthersTitle', 'privOthers'),
    (Icons.schedule_rounded, 'privKeepTitle', 'privKeep'),
    (Icons.verified_user_rounded, 'privRightsTitle', 'privRights'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PatternBackground(
      pattern: BgPattern.circuit,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text(T.get('privacyTitle'))),
        body: ContentWidth(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                20, 4, 20, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              for (final (icon, title, text) in sections)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ExcludeSemantics(
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, size: 22, color: scheme.primary),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Semantics(
                                header: true,
                                child: Text(T.get(title),
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.w800)),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                  T
                                      .get(text)
                                      .replaceAll('{repo}', UpdateService.repo),
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      height: 1.45)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (onExport != null) ...[
                const SizedBox(height: 6),
                SizedBox(
                  height: 52,
                  child: FilledButton.tonalIcon(
                    key: const ValueKey('privacy-export'),
                    onPressed: onExport,
                    icon: const Icon(Icons.download_rounded),
                    label: Text(T.get('exportTitle'),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(T.get('privUpdated'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}
