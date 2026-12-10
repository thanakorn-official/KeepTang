import 'package:flutter/material.dart';
import '../../widgets/pattern_background.dart';

import '../../utils/l10n.dart';
import '../onboarding_state.dart';
import '../onboarding_widgets.dart';
import '../../widgets/slip_permission_panel.dart';
import '../../widgets/scramble_text.dart';

class SlipsStep extends StatelessWidget {
  const SlipsStep({
    super.key,
    required this.state,
    required this.onContinue,
    required this.onSkip,
    required this.onBack,
    required this.onGalleryImport,
  });
  final OnboardingState state;
  final VoidCallback onContinue;
  final VoidCallback onSkip;
  final VoidCallback onBack;
  final VoidCallback onGalleryImport;

  @override
  Widget build(BuildContext context) {
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.document_scanner_rounded,
      title: T.get('obSlipTitle'),
      subtitle: T.get('obSlipDesc'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: onBack,
      primaryLabel: T.get('obContinue'),
      onPrimary: onContinue,
      onSkip: onSkip,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: onGalleryImport,
            icon: const Icon(Icons.photo_library_rounded),
            label: ScrambleText(T.get('obGalleryImport')),
          ),
          const SizedBox(height: 12),
          SlipPermissionPanel(
            autoScan: state.autoScanEnabled,
            onAutoScanChanged: state.setAutoScan,
          ),
        ],
      ),
    );
  }
}
