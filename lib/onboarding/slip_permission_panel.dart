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
