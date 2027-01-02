import 'package:flutter/material.dart';

import '../services/release_notes.dart';
import '../services/update_service.dart';
import '../utils/l10n.dart';
import 'app_logo.dart';
import 'safe_sheet.dart';

/// "Version X is here": what is new, then one button that downloads the APK
/// (with a progress bar) and opens Android's installer.
Future<void> showUpdateSheet(BuildContext context, AppRelease release) =>
    showSafeSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _UpdateSheet(release: release),
    );

class _UpdateSheet extends StatefulWidget {
  const _UpdateSheet({required this.release});

  final AppRelease release;

  @override
  State<_UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<_UpdateSheet> {
  bool _downloading = false;
  double? _progress;
  String? _error;

  Future<void> _update() async {
    setState(() {
      _downloading = true;
      _progress = 0;
      _error = null;
    });
    try {
      await UpdateService.downloadAndInstall(widget.release, onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = T.get('updateFailed');
        });
      }
    }
  }

  /// The release notes, one change per line, without Markdown marks.
  /// Security first, then new, then fixes; internal chores left out.
  List<String> get _changes {
    final visible =
        ReleaseNotes.visible(widget.release.notes).map((c) => c.text);
    return (visible.isEmpty ? [T.get('historySmallChanges')] : visible)
        .take(6)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final changes = _changes;
    final percent = _progress == null ? null : (_progress! * 100).round();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const AppLogo(size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        T
                            .get('updateAvailableTitle')
                            .replaceAll('{v}', widget.release.version),
                        style: theme.textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                        T
                            .get('updateCurrent')
                            .replaceAll('{v}', UpdateService.currentVersion),
                        style: TextStyle(color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ]),
            if (changes.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text(T.get('updateWhatsNew'),
                  style: theme.textTheme.titleSmall
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (final line in changes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 7),
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                                color: scheme.primary, shape: BoxShape.circle),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(line,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(height: 1.35)),
                        ),
                      ]),
                ),
            ],
            const SizedBox(height: 20),
            if (_downloading) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: _progress, minHeight: 10),
              ),
              const SizedBox(height: 8),
              Text(
                  percent == null || percent >= 100
                      ? T.get('updateInstalling')
                      : T
                          .get('updateDownloading')
                          .replaceAll('{p}', '$percent'),
                  style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 4),
              Text(T.get('updateAllowInstall'),
                  style: TextStyle(
                      fontSize: 14.5, color: scheme.onSurfaceVariant)),
            ] else ...[
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(_error!, style: TextStyle(color: scheme.error)),
                ),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton.icon(
                  onPressed: _update,
                  icon: const Icon(Icons.system_update_rounded),
                  label: Text(T.get('updateNow'),
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(
                  child: TextButton(
                    onPressed: () async {
                      await UpdateService.skip(widget.release.version);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                    child: Text(T.get('updateSkip')),
                  ),
                ),
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(T.get('updateLater')),
                  ),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
