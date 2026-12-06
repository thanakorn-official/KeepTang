import 'package:flutter/material.dart';

import '../main.dart' show languageNotifier, themeNotifier;
import '../utils/l10n.dart';
import 'theme_transition.dart';

/// Language and theme switches as icon buttons. The language change is
/// animated by the text itself (see ScrambleText); the theme change plays a
/// soft sweep over the app and the icon turns from sun to moon.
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
                    const Icon(Icons.translate, size: 26),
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
        const SizedBox(width: 8),
        ValueListenableBuilder<String>(
          valueListenable: themeNotifier,
          builder: (context, mode, _) => Builder(
            builder: (btn) => IconButton(
              tooltip: T.get('theme'),
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 450),
                transitionBuilder: (child, anim) => RotationTransition(
                  turns: Tween<double>(begin: .75, end: 1).animate(anim),
                  child: ScaleTransition(scale: anim, child: child),
                ),
                child: Icon(
                  mode == 'dark'
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                  key: ValueKey(mode),
                ),
              ),
              onPressed: () => ThemeTransition.run(
                  btn,
                  () =>
                      themeNotifier.value = mode == 'dark' ? 'light' : 'dark'),
            ),
          ),
        ),
      ],
    );
  }
}
