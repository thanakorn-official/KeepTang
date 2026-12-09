import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../utils/l10n.dart';
import '../widgets/scramble_text.dart';

/// Opens the original slip image full screen (pinch to zoom).
Future<void> showSlipViewer(BuildContext context, String path, {String? bank}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(bank == null
            ? T.get('obSlipSample')
            : '${T.get('obSlipSample')} · $bank'),
      ),
      body: Center(
        child: InteractiveViewer(
          maxScale: 5,
          child: Image.file(
            File(path),
            errorBuilder: (_, __, ___) => Padding(
              padding: const EdgeInsets.all(24),
              child: ScrambleText(T.get('obSlipImageGone'),
                  style: const TextStyle(color: Colors.white)),
            ),
          ),
        ),
      ),
    ),
  ));
}

/// The same full-screen viewer for a slip that is still only in memory.
Future<void> showSlipBytesViewer(BuildContext context, Uint8List bytes) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(T.get('obSlipSample')),
      ),
      body: Center(
        child: InteractiveViewer(maxScale: 5, child: Image.memory(bytes)),
      ),
    ),
  ));
}

/// Small tappable thumbnail of a slip.
class SlipThumb extends StatelessWidget {
  const SlipThumb({super.key, required this.path, this.bank, this.size = 56});
  final String path;
  final String? bank;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: T.get('obViewSlip'),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => showSlipViewer(context, path, bank: bank),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: size,
            height: size * 1.3,
            child: Image.file(
              File(path),
              fit: BoxFit.cover,
              cacheWidth: 200,
              errorBuilder: (_, __, ___) => ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: const Icon(Icons.receipt_long_rounded),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
