import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../services/slips/slip_reader_service.dart';
import '../utils/l10n.dart';

const slipPermissionOption = PermissionRequestOption(
  androidPermission: AndroidPermission(
    type: RequestType.image,
    mediaLocation: false,
  ),
);

const _autoScanGreen = Color(0xFF1FA463);

/// The slip page's top-right "auto scan" button. It does not switch
/// anything by itself: it opens (and closes) the [AutoScanCard], where the
/// switch and the photo-access button sit together. Green while on.
class AutoScanButton extends StatelessWidget {
  const AutoScanButton({
    super.key,
    required this.on,
    required this.open,
    required this.onTap,
  });

  final bool on;

  /// The card is showing.
  final bool open;

  /// Null while it cannot be used.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = on ? Colors.white : scheme.onSurfaceVariant;
    final word = T.get(on ? 'autoScanOnShort' : 'autoScanOffShort');
    return Semantics(
      button: true,
      expanded: open,
      label: '${T.get('obAutoScan')}: $word',
      excludeSemantics: true,
      child: Tooltip(
        message: '${T.get('obAutoScan')}: $word',
        child: Opacity(
          opacity: onTap == null ? .5 : 1,
          child: Material(
            color: on ? _autoScanGreen : scheme.surfaceContainerHighest,
            shape: StadiumBorder(
              side: BorderSide(
                color: open
                    ? (on ? Colors.white70 : scheme.primary)
                    : (on ? _autoScanGreen : scheme.outlineVariant),
                width: open ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.document_scanner_rounded, size: 20, color: fg),
                  const SizedBox(width: 6),
                  Text(word,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: fg)),
                  AnimatedRotation(
                    turns: open ? .5 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: Icon(Icons.expand_more_rounded, size: 20, color: fg),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opened from [AutoScanButton]: the on/off switch and the photo-access
/// button in one card, what auto scan does, and whether the app may see
/// the photos. Nothing is asked of the system without a tap.
class AutoScanCard extends StatelessWidget {
  const AutoScanCard({
    super.key,
    required this.on,
    required this.onChanged,
    required this.access,
    required this.busy,
    required this.onAsk,
  });

  final bool on;
  final ValueChanged<bool>? onChanged;

  /// Null until read.
  final PermissionState? access;
  final bool busy;

  /// Shows the system prompt (or its settings page once refused for good).
  final VoidCallback onAsk;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final supported = SlipReaderService.supported;
    final granted = access?.hasAccess == true;
    final limited = access == PermissionState.limited;
    final refused = access == PermissionState.denied ||
        access == PermissionState.restricted;
    final statusKey = !supported
        ? 'obPermUnsupported'
        : switch (access) {
            PermissionState.authorized => 'obPermGranted',
            PermissionState.limited => 'obPermLimited',
            null || PermissionState.notDetermined => 'obPermUnknown',
            _ => 'obPermDenied',
          };
    final statusColor = granted && !limited
        ? _autoScanGreen
        : (refused || !supported ? scheme.error : Colors.orange.shade800);
    final accent = on ? _autoScanGreen : scheme.outline;

    Widget line(IconData icon, String key) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: accent),
            const SizedBox(width: 10),
            Expanded(
                child: Text(T.get(key),
                    style: const TextStyle(fontSize: 15, height: 1.3))),
          ]),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
      decoration: BoxDecoration(
        color: on
            ? Color.alphaBlend(_autoScanGreen.withValues(alpha: .08),
                Theme.of(context).cardColor)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
            color: on
                ? _autoScanGreen.withValues(alpha: .35)
                : scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The switch.
          Row(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: on ? _autoScanGreen : scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.document_scanner_rounded,
                  color: on ? Colors.white : scheme.onSurfaceVariant, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                  T.get(on ? 'autoScanBoxTitle' : 'autoScanBoxTitleOff'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            Switch(
              key: const ValueKey('auto-scan-switch'),
              value: on && supported,
              activeTrackColor: _autoScanGreen,
              onChanged: supported ? onChanged : null,
            ),
          ]),
          const SizedBox(height: 4),
          line(Icons.photo_library_rounded, 'autoScanWhat1'),
          line(Icons.text_snippet_rounded, 'autoScanWhat2'),
          line(Icons.lock_rounded, 'autoScanWhat3'),
          const Divider(height: 24),
          // Photo access: its state and the button that asks for it.
          Row(children: [
            Icon(
                granted && !limited
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                size: 20,
                color: statusColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(T.get(statusKey),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: statusColor)),
            ),
          ]),
          if (supported) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonalIcon(
                key: const ValueKey('auto-scan-ask'),
                onPressed: busy || (granted && !limited) ? null : onAsk,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(granted && !limited
                        ? Icons.check_rounded
                        : Icons.photo_library_rounded),
                label: Text(T.get(granted && !limited
                    ? 'autoScanAllowed'
                    : refused
                        ? 'obOpenSystemSettings'
                        : 'autoScanAsk')),
              ),
              if (limited)
                OutlinedButton.icon(
                  onPressed: () async {
                    try {
                      await PhotoManager.presentLimited();
                    } catch (_) {}
                  },
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(T.get('obManageLimited')),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}
