import 'package:flutter/material.dart';

import 'slip_import_screen.dart';

/// Settings > "Slip scanning and photo access": the slip page itself, with
/// the auto-scan switch in its app bar, the box that explains it while it
/// is on, and the button that asks for photo access again.
class SlipSettingsScreen extends StatelessWidget {
  const SlipSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const SlipImportScreen(showAutoScan: true);
}
