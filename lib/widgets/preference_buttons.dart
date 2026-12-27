import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart' show languageNotifier;
import '../utils/app_tokens.dart';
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
          builder: (context, lang, _) => Semantics(
            button: true,
            label: T.get('language'),
            child: Tooltip(
              message: T.get('language'),
              child: InkResponse(
                radius: AppSizes.minTap / 2,
                onTap: () {
                  HapticFeedback.selectionClick();
                  languageNotifier.value = lang == 'th' ? 'en' : 'th';
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: AppSizes.minTap,
                    minHeight: AppSizes.minTap,
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.sm),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(Icons.translate_rounded, size: 26),
                          Positioned(
                            right: -10,
                            bottom: -6,
                            child: Text(
                              lang == 'th' ? 'TH' : 'EN',
                              // Part of the icon, like the letters in it.
                              textScaler: TextScaler.noScaling,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
