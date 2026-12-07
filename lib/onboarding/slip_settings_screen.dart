import '../widgets/pattern_background.dart';
import 'package:flutter/material.dart';

import '../services/onboarding_service.dart';
import '../utils/l10n.dart';
import 'slip_import_screen.dart';
import 'slip_permission_panel.dart';
import '../widgets/scramble_text.dart';

/// Settings: auto-scan preference, photo permission guidance and a manual
/// gallery import entry point.
class SlipSettingsScreen extends StatefulWidget {
  const SlipSettingsScreen({super.key});

  @override
  State<SlipSettingsScreen> createState() => _SlipSettingsScreenState();
}

class _SlipSettingsScreenState extends State<SlipSettingsScreen> {
  bool? _autoScan;

  @override
  void initState() {
    super.initState();
    OnboardingService.autoScanEnabled().then((v) {
      if (mounted) setState(() => _autoScan = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return PatternBackground(
        pattern: BgPattern.circuit,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(title: ScrambleText(T.get('obSettingsSlips'))),
          body: _autoScan == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                      16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
                  children: [
                    ScrambleText(T.get('obSlipDesc')),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => SlipImportScreen(
                                  autoScanEnabled: _autoScan!))),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: ScrambleText(T.get('obGalleryImport')),
                    ),
                    const SizedBox(height: 12),
                    SlipPermissionPanel(
                      autoScan: _autoScan!,
                      onAutoScanChanged: (v) {
                        setState(() => _autoScan = v);
                        OnboardingService.setAutoScan(v);
                      },
                    ),
                  ],
                ),
        ));
  }
}
