import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../main.dart' show languageNotifier;
import '../services/release_notes.dart';
import '../services/update_service.dart';
import '../utils/l10n.dart';
import '../widgets/content_width.dart';
import '../widgets/pattern_background.dart';
import '../widgets/state_message.dart';
import '../widgets/update_sheet.dart';

String _date(DateTime? at) => at == null
    ? ''
    : DateFormat('d MMM yyyy', languageNotifier.value).format(at.toLocal());

/// About › What's new: every version, newest first. The list read last time
/// shows at once (and offline); a fresh one replaces it when GitHub answers.
class ReleaseHistoryScreen extends StatefulWidget {
  const ReleaseHistoryScreen({
    super.key,
    this.load = UpdateService.releases,
    this.cached = UpdateService.cachedReleases,
    this.currentVersion,
  });

  final Future<List<AppRelease>> Function() load;
  final Future<List<AppRelease>> Function() cached;

  /// This build's version (tests set it).
  final String? currentVersion;

  @override
  State<ReleaseHistoryScreen> createState() => _ReleaseHistoryScreenState();
}

class _ReleaseHistoryScreenState extends State<ReleaseHistoryScreen> {
  List<AppRelease> _list = const [];
  bool _loading = true;
  bool _failed = false;

  String get _current => widget.currentVersion ?? UpdateService.currentVersion;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final cached = await widget.cached();
    if (mounted && cached.isNotEmpty) setState(() => _list = cached);
    await _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final fresh = await widget.load();
      if (mounted) setState(() => _list = fresh);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Widget body;
    if (_list.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_list.isEmpty) {
      body = Center(
        child: StateMessage(
          kind: _failed ? StateKind.error : StateKind.empty,
          icon: _failed ? Icons.wifi_off_rounded : Icons.history_rounded,
          title: T.get(_failed ? 'historyOffline' : 'historyEmpty'),
          message: _failed ? T.get('historyOfflineHint') : null,
          actionLabel: _failed ? T.get('retry') : null,
          onAction: _failed ? _reload : null,
        ),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: EdgeInsets.fromLTRB(
              16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            if (_failed)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Icon(Icons.wifi_off_rounded,
                      size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(T.get('historyShowingSaved'),
                        style: TextStyle(color: scheme.onSurfaceVariant)),
                  ),
                ]),
              ),
            for (final r in _list) _card(context, r),
          ],
        ),
      );
    }
    return PatternBackground(
      pattern: BgPattern.circuit,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text(T.get('historyTitle'))),
        body: ContentWidth(child: body),
      ),
    );
  }

  Widget _card(BuildContext context, AppRelease r) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cmp = UpdateService.compare(r.version, _current);
    final changes = ReleaseNotes.visible(r.notes);
    final summary =
        changes.isEmpty ? T.get('historySmallChanges') : changes.first.text;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('release-${r.version}'),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => ReleaseDetailScreen(
            release: r,
            isNewer: cmp > 0,
            isLatest: identical(r, _list.first),
          ),
        )),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('v${r.version}',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800)),
                      if (cmp == 0)
                        _pill(T.get('historyThisVersion'), scheme.primary),
                      if (cmp > 0) _pill(T.get('historyNew'), Colors.red),
                      if (ReleaseNotes.hasSecurity(r.notes))
                        Icon(Icons.shield_rounded,
                            size: 18,
                            color: Colors.green.shade700,
                            semanticLabel: T.get('historySecurity')),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(_date(r.publishedAt),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  Text(summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }
}

Widget _pill(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(text,
          style: TextStyle(
              color: color, fontSize: 12, fontWeight: FontWeight.w700)),
    );

/// One version: its changes grouped as security, new and fixed.
class ReleaseDetailScreen extends StatelessWidget {
  const ReleaseDetailScreen({
    super.key,
    required this.release,
    this.isNewer = false,
    this.isLatest = false,
  });

  final AppRelease release;
  final bool isNewer;
  final bool isLatest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final changes = ReleaseNotes.visible(release.notes);
    final internal = ReleaseNotes.internalCount(release.notes);
    final groups = [
      (
        ChangeKind.security,
        Icons.shield_rounded,
        Colors.green.shade700,
        'historySecurity'
      ),
      (
        ChangeKind.feature,
        Icons.auto_awesome_rounded,
        scheme.primary,
        'historyFeatures'
      ),
      (
        ChangeKind.fix,
        Icons.build_rounded,
        Colors.orange.shade800,
        'historyFixes'
      ),
    ];
    return PatternBackground(
      pattern: BgPattern.circuit,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: Text('v${release.version}')),
        body: ContentWidth(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
                16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
            children: [
              Text(_date(release.publishedAt),
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              if (isNewer && isLatest && UpdateService.supported) ...[
                SizedBox(
                  height: 52,
                  child: FilledButton.icon(
                    key: const ValueKey('release-update'),
                    onPressed: () => showUpdateSheet(context, release),
                    icon: const Icon(Icons.arrow_upward_rounded),
                    label: Text(T.get('historyUpdateNow'),
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              for (final (kind, icon, color, title) in groups)
                if (changes.any((c) => c.kind == kind))
                  Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(icon, color: color, size: 22),
                            const SizedBox(width: 8),
                            Semantics(
                              header: true,
                              child: Text(T.get(title),
                                  style: theme.textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w800)),
                            ),
                          ]),
                          const SizedBox(height: 8),
                          for (final c in changes.where((c) => c.kind == kind))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 7),
                                    child: Icon(Icons.circle,
                                        size: 6, color: color),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(c.text,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(height: 1.4)),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              if (changes.isEmpty)
                Text(T.get('historySmallChanges'),
                    style: theme.textTheme.bodyMedium),
              if (internal > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      T.get('historyInternal').replaceAll('{n}', '$internal'),
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: scheme.onSurfaceVariant)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
