import 'package:flutter/material.dart';

import '../main.dart' show languageNotifier;
import '../utils/l10n.dart';

/// The language switch as an icon button. The change is animated by the
/// text itself (see ScrambleText). The theme is chosen in setup and in
/// settings.
class PreferenceButtons extends StatelessWidget {
  const PreferenceButtons({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ValueListenableBuilder<String>(
          valueListenable: languageNotifier,
          builder: (context, lang, _) => Tooltip(
            message: T.get('language'),
            child: InkResponse(
              radius: 24,
              onTap: () => languageNotifier.value = lang == 'th' ? 'en' : 'th',
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(Icons.translate_rounded, size: 26),
                    Positioned(
                      right: -10,
                      bottom: -6,
                      child: Text(
                        lang == 'th' ? 'TH' : 'EN',
                        style: const TextStyle(
                            fontSize: 10, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
