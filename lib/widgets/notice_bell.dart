import 'dart:async';

import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../services/notice_service.dart';
import '../services/onboarding_service.dart';
import '../services/update_service.dart';
import '../utils/l10n.dart';
import 'safe_sheet.dart';
import 'slip_permission_panel.dart';
import 'state_message.dart';
import 'update_sheet.dart';

/// The bell next to Settings on the main page. A red dot while something in
/// it has not been seen. It looks again when the app comes back to the
/// front, and keeps trying every couple of minutes while GitHub cannot be
/// reached, so a new version shows soon after the phone is back online.
class NoticeBell extends StatefulWidget {
  const NoticeBell({
    super.key,
    required this.slipsWaiting,
    required this.onOpenSlipInbox,
    required this.onOpenSlipPage,
    this.checkUpdate = UpdateService.knownNewer,
    this.countNewPhotos = NoticeBell.newPhotosSinceLastScan,
  });

  /// How many slips wait in the inbox.
  final Future<int> Function() slipsWaiting;
  final VoidCallback onOpenSlipInbox;
  final VoidCallback onOpenSlipPage;

  /// Throws while offline (see [UpdateService.knownNewer]).
  final Future<AppRelease?> Function() checkUpdate;
  final Future<(int, DateTime?)> Function() countNewPhotos;

  /// Photos taken since auto scan last looked, when auto scan is on and the
  /// app may already see the photos (never asks for permission here).
  static Future<(int, DateTime?)> newPhotosSinceLastScan() async {
    if (!await OnboardingService.autoScanEnabled()) return (0, null);
    final state = await PhotoManager.getPermissionState(
        requestOption: slipPermissionOption);
    if (!state.hasAccess) return (0, null);
    final now = DateTime.now();
    final last = await OnboardingService.lastAutoScan();
    final since = last == null || last.isAfter(now)
        ? now.subtract(const Duration(days: 7))
        : last;
    final count = await PhotoManager.getAssetCount(
      type: RequestType.image,
      filterOption: FilterOptionGroup(
        createTimeCond: DateTimeCond(min: since, max: now),
      ),
    );
    return (count, since);
  }

  @override
  State<NoticeBell> createState() => _NoticeBellState();
}

class _NoticeBellState extends State<NoticeBell> with WidgetsBindingObserver {
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _retry?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    await Future.wait([_refreshSlips(), _refreshUpdate()]);
  }

  Future<void> _refreshSlips() async {
    var waiting = 0;
    var photos = 0;
    DateTime? since;
    try {
      waiting = await widget.slipsWaiting();
    } catch (_) {}
    try {
      (photos, since) = await widget.countNewPhotos();
    } catch (_) {}
    await NoticeService.setSlips(
        waiting: waiting, newPhotos: photos, since: since);
  }

  Future<void> _refreshUpdate() async {
    try {
      final release = await widget.checkUpdate();
      _retry?.cancel();
      _retry = null;
      await NoticeService.setUpdate(release);
    } catch (_) {
      // Offline: look again in a while, until GitHub answers.
      _retry ??= Timer.periodic(const Duration(minutes: 2), (_) {
        if (mounted) _refreshUpdate();
      });
    }
  }

  Future<void> _open() async {
    unawaited(_refreshSlips());
    await NoticeService.markAllSeen();
    if (!mounted) return;
    final chosen = await showSafeSheet<AppNotice>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const NoticeSheet(),
    );
    if (chosen == null || !mounted) return;
    switch (chosen.kind) {
      case NoticeKind.securityUpdate:
      case NoticeKind.update:
        await showUpdateSheet(context, chosen.release!);
      case NoticeKind.slipsWaiting:
        widget.onOpenSlipInbox();
      case NoticeKind.newPhotos:
        widget.onOpenSlipPage();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: NoticeService.unread,
      builder: (context, unread, _) => IconButton(
        key: const ValueKey('notice-bell'),
        tooltip: T.get(unread ? 'noticeBellNew' : 'noticeTitle'),
        onPressed: _open,
        icon: Badge(
          key: const ValueKey('notice-dot'),
          isLabelVisible: unread,
          smallSize: 9,
          backgroundColor: Colors.red,
          child: Icon(unread
              ? Icons.notifications_active_rounded
              : Icons.notifications_none_rounded),
        ),
      ),
    );
  }
}

/// The list behind the bell, most important first. Pops the tapped notice.
class NoticeSheet extends StatelessWidget {
  const NoticeSheet({super.key});

  static (IconData, Color, String, String) look(
      AppNotice n, ColorScheme scheme) {
    final v = n.release?.version ?? '';
    return switch (n.kind) {
      NoticeKind.securityUpdate => (
          Icons.arrow_upward_rounded,
          Colors.red.shade600,
          T.get('noticeSecurityUpdate').replaceAll('{v}', v),
          T.get('noticeSecurityUpdateDesc'),
        ),
      NoticeKind.update => (
          Icons.arrow_upward_rounded,
          scheme.primary,
          T.get('noticeUpdate').replaceAll('{v}', v),
          T.get('noticeUpdateDesc'),
        ),
      NoticeKind.slipsWaiting => (
          Icons.receipt_long_rounded,
          Colors.orange.shade700,
          T.get('noticeSlipsWaiting').replaceAll('{n}', '${n.count}'),
          T.get('noticeSlipsWaitingDesc'),
        ),
      NoticeKind.newPhotos => (
          Icons.receipt_long_rounded,
          Colors.teal.shade600,
          T.get('noticeNewPhotos'),
          T.get('noticeNewPhotosDesc').replaceAll('{n}', '${n.count}'),
        ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return SafeArea(
      child: ValueListenableBuilder<List<AppNotice>>(
        valueListenable: NoticeService.notices,
        builder: (context, list, _) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: Semantics(
                  header: true,
                  child: Text(T.get('noticeTitle'),
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
              ),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: StateMessage(
                    kind: StateKind.empty,
                    icon: Icons.notifications_none_rounded,
                    title: T.get('noticeEmpty'),
                    message: T.get('noticeEmptyHint'),
                    compact: true,
                  ),
                ),
              for (final n in list)
                Builder(builder: (context) {
                  final (icon, color, title, desc) = look(n, scheme);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    clipBehavior: Clip.antiAlias,
                    child: ListTile(
                      key: ValueKey('notice-${n.kind.name}'),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      leading: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: .14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(icon, color: color),
                      ),
                      title: Text(title,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(desc),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.pop(context, n),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
