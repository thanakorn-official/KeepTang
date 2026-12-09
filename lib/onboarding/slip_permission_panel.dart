import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';

import '../services/slip_reader_service.dart';
import '../utils/l10n.dart';
import '../widgets/scramble_text.dart';

const slipPermissionOption = PermissionRequestOption(
  androidPermission: AndroidPermission(
    type: RequestType.image,
    mediaLocation: false,
  ),
);

/// Photo-access status + auto-scan switch. Never requests permission until
/// the user turns the switch on, and never scans anything itself.
class SlipPermissionPanel extends StatefulWidget {
  const SlipPermissionPanel({
    super.key,
    required this.autoScan,
    required this.onAutoScanChanged,
  });
  final bool autoScan;
  final ValueChanged<bool> onAutoScanChanged;

  @override
  State<SlipPermissionPanel> createState() => _SlipPermissionPanelState();
}

class _SlipPermissionPanelState extends State<SlipPermissionPanel>
    with WidgetsBindingObserver {
  PermissionState? _state;
  bool _busy = false;

  bool get _supported => SlipReaderService.supported;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // The user may change access in system settings and come back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  /// Reads the current state WITHOUT showing a permission prompt.
  Future<void> _refresh() async {
    if (!_supported) return;
    try {
      final ps = await PhotoManager.getPermissionState(
          requestOption: slipPermissionOption);
      if (!mounted) return;
      setState(() => _state = ps);
      if (!ps.hasAccess && widget.autoScan) widget.onAutoScanChanged(false);
    } catch (_) {}
  }

  Future<void> _toggle(bool on) async {
    if (!on) {
      widget.onAutoScanChanged(false);
      return;
    }
    setState(() => _busy = true);
    try {
      final ps = await PhotoManager.requestPermissionExtend(
          requestOption: slipPermissionOption);
      if (!mounted) return;
      setState(() => _state = ps);
      widget.onAutoScanChanged(ps.hasAccess);
    } catch (_) {
      widget.onAutoScanChanged(false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _statusKey {
    if (!_supported) return 'obPermUnsupported';
    return switch (_state) {
      null => 'obPermUnknown',
      PermissionState.authorized => 'obPermGranted',
      PermissionState.limited => 'obPermLimited',
      PermissionState.notDetermined => 'obPermUnknown',
      _ => 'obPermDenied',
    };
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final denied = _supported &&
        (_state == PermissionState.denied ||
            _state == PermissionState.restricted);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: ScrambleText(T.get('obAutoScan')),
              subtitle: ScrambleText(T.get('obAutoScanDesc')),
              value: widget.autoScan && _supported,
              onChanged: (!_supported || _busy) ? null : _toggle,
            ),
            const Divider(),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _state?.hasAccess == true
                      ? Icons.check_circle_outline_rounded
                      : Icons.info_outline_rounded,
                  size: 20,
                  color: _state?.hasAccess == true
                      ? scheme.primary
                      : scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(child: ScrambleText(T.get(_statusKey))),
              ],
            ),
            if (_state == PermissionState.limited)
              TextButton(
                onPressed: () async {
                  try {
                    await PhotoManager.presentLimited();
                  } catch (_) {}
                },
                child: ScrambleText(T.get('obManageLimited')),
              ),
            if (denied)
              TextButton(
                onPressed: PhotoManager.openSetting,
                child: ScrambleText(T.get('obOpenSystemSettings')),
              ),
          ],
        ),
      ),
    );
  }
}

const _autoScanGreen = Color(0xFF1FA463);

/// The slip page's auto-scan switch: a pill whose knob carries a scanner
/// icon. On, it turns green and says so; off, it is grey.
class AutoScanToggle extends StatelessWidget {
  const AutoScanToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;

  /// Null while it cannot be used (busy, or no photo scanning here).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const duration = Duration(milliseconds: 260);
    final word = T.get(value ? 'autoScanOnShort' : 'autoScanOffShort');
    return Semantics(
      button: true,
      toggled: value,
      label: T.get('obAutoScan'),
      child: Tooltip(
        message: '${T.get('obAutoScan')}: $word',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: Opacity(
            opacity: onChanged == null ? .5 : 1,
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: 86,
              height: 38,
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                color: value ? _autoScanGreen : scheme.surfaceContainerHighest,
                border: Border.all(
                    color: value ? _autoScanGreen : scheme.outlineVariant),
              ),
              child: Stack(
                children: [
                  // The word sits on the side the knob is not on.
                  AnimatedAlign(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    alignment:
                        value ? Alignment.centerLeft : Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      child: Text(word,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: value
                                  ? Colors.white
                                  : scheme.onSurfaceVariant)),
                    ),
                  ),
                  AnimatedAlign(
                    duration: duration,
                    curve: Curves.easeOutBack,
                    alignment:
                        value ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withValues(alpha: .18),
                              blurRadius: 4,
                              offset: const Offset(0, 1)),
                        ],
                      ),
                      child: Icon(Icons.document_scanner_rounded,
                          size: 18,
                          color: value ? _autoScanGreen : scheme.outline),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown while auto scan is on: what it does in three short lines, whether
/// the app may see the photos, and a button to ask for access again (plus
/// the system's own pages when the prompt can no longer appear).
class AutoScanBox extends StatelessWidget {
  const AutoScanBox({
    super.key,
    required this.access,
    required this.busy,
    required this.onAskAgain,
  });

  /// Null until read; never asked for here without a tap.
  final PermissionState? access;
  final bool busy;
  final VoidCallback onAskAgain;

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

    Widget line(IconData icon, String key) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, size: 20, color: _autoScanGreen),
            const SizedBox(width: 10),
            Expanded(
                child: Text(T.get(key),
                    style: const TextStyle(fontSize: 15, height: 1.3))),
          ]),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            _autoScanGreen.withValues(alpha: .08), Theme.of(context).cardColor),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _autoScanGreen.withValues(alpha: .35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: _autoScanGreen,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.document_scanner_rounded,
                  color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(T.get('autoScanBoxTitle'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
            ),
          ]),
          const SizedBox(height: 4),
          line(Icons.photo_library_rounded, 'autoScanWhat1'),
          line(Icons.text_snippet_rounded, 'autoScanWhat2'),
          line(Icons.lock_rounded, 'autoScanWhat3'),
          const Divider(height: 24),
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
                onPressed: busy ? null : onAskAgain,
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.refresh_rounded),
                label: Text(T.get('autoScanAskAgain')),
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
              if (refused)
                OutlinedButton.icon(
                  onPressed: PhotoManager.openSetting,
                  icon: const Icon(Icons.settings_rounded),
                  label: Text(T.get('obOpenSystemSettings')),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}
