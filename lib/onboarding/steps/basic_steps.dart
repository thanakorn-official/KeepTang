import 'package:flutter/material.dart';
import '../../widgets/pattern_background.dart';

import '../../main.dart' show themeNotifier, accentNotifier;
import '../../utils/app_theme.dart';
import '../../utils/l10n.dart';
import '../../widgets/theme_mode_tile.dart';
import '../../widgets/theme_transition.dart';
import '../../widgets/app_logo.dart';
import '../../widgets/glow_badge.dart';
import '../../widgets/preference_buttons.dart';
import '../onboarding_config.dart';
import '../onboarding_state.dart';
import '../onboarding_widgets.dart';
import '../../widgets/scramble_text.dart';

class WelcomeStep extends StatelessWidget {
  const WelcomeStep({
    super.key,
    required this.config,
    required this.onStart,
    required this.onSignIn,
    required this.onRestore,
  });
  final OnboardingConfig config;
  final VoidCallback onStart;
  final VoidCallback onSignIn;
  final VoidCallback onRestore;

  /// One of three equal tiles: icon on top, short label below.
  Widget _feature(BuildContext context, IconData icon, String label) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainer.withValues(alpha: .85),
          borderRadius: BorderRadius.circular(20),
          border:
              Border.all(color: scheme.outlineVariant.withValues(alpha: .6)),
        ),
        child: Column(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: .14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 22, color: scheme.primary),
          ),
          const SizedBox(height: 10),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w700, height: 1.25)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PatternBackground(
      pattern: BgPattern.grid,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    28, 12, 28, 20 + MediaQuery.viewPaddingOf(context).bottom),
                child: Column(
                  children: [
                    const Align(
                      alignment: Alignment.centerRight,
                      child: PreferenceButtons(),
                    ),
                    const Spacer(),
                    RiseIn(
                      child: GlowBadge(
                        size: 104,
                        child: BareLogo(
                            size: 104, semanticLabel: T.get('appTitle')),
                      ),
                    ),
                    const SizedBox(height: 8),
                    RiseIn(
                      delay: const Duration(milliseconds: 100),
                      child: ScrambleText(
                        T.get(config.headlineKey),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800, height: 1.15),
                      ),
                    ),
                    const SizedBox(height: 12),
                    RiseIn(
                      delay: const Duration(milliseconds: 180),
                      child: ScrambleText(
                        T.get(config.subtitleKey),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 22),
                    RiseIn(
                      delay: const Duration(milliseconds: 260),
                      child: IntrinsicHeight(
                          child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _feature(context, Icons.document_scanner_outlined,
                              T.get('obFeatSlip')),
                          const SizedBox(width: 10),
                          _feature(context, Icons.donut_large_rounded,
                              T.get('obFeatChart')),
                          const SizedBox(width: 10),
                          _feature(context, Icons.lock_outline_rounded,
                              T.get('obFeatPrivate')),
                        ],
                      )),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 58,
                      child: FilledButton(
                        onPressed: onStart,
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            ScrambleText(T.get('obGetStarted'),
                                style: const TextStyle(fontSize: 17)),
                            const SizedBox(width: 8),
                            const Icon(Icons.arrow_forward_rounded, size: 20),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                        onPressed: onSignIn,
                        child: ScrambleText(T.get('obHaveAccount'))),
                    TextButton(
                        onPressed: onRestore,
                        child: ScrambleText(T.get('obRestoreGuest'))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class UserTypeStep extends StatelessWidget {
  const UserTypeStep({
    super.key,
    required this.state,
    required this.onContinue,
    required this.onBack,
  });
  final OnboardingState state;
  final VoidCallback onContinue;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.waving_hand_rounded,
      title: T.get('obChooseTitle'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: onBack,
      primaryLabel: T.get('obContinue'),
      onPrimary: state.canContinue() ? onContinue : null,
      child: Column(
        children: [
          ChoiceCard(
            icon: Icons.person_outline,
            title: T.get('obGuestTitle'),
            description: T.get('obGuestDesc'),
            selected: state.userType == UserType.guest,
            onTap: () => state.selectUserType(UserType.guest),
          ),
          ChoiceCard(
            icon: Icons.verified_user_outlined,
            title: T.get('obAccountTitle'),
            description: T.get('obAccountDesc'),
            selected: state.userType == UserType.account,
            onTap: () => state.selectUserType(UserType.account),
          ),
        ],
      ),
    );
  }
}

class UsernameStep extends StatefulWidget {
  const UsernameStep({
    super.key,
    required this.state,
    required this.busy,
    required this.onContinue,
    required this.onBack,
    this.errorKey,
  });
  final OnboardingState state;
  final bool busy;
  final VoidCallback onContinue;
  final VoidCallback onBack;
  final String? errorKey;

  @override
  State<UsernameStep> createState() => _UsernameStepState();
}

class _UsernameStepState extends State<UsernameStep> {
  late final _controller = TextEditingController(text: widget.state.username);
  bool _touched = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? get _error {
    if (!_touched) return null;
    return switch (OnboardingState.validateUsername(_controller.text)) {
      NameError.empty => T.get('obNameEmpty'),
      NameError.tooLong => T.get('obNameLong'),
      NameError.invalidChars => T.get('obNameInvalid'),
      null => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.badge_outlined,
      title: T.get('obUsernameTitle'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: widget.onBack,
      busy: widget.busy,
      primaryLabel: T.get('obContinue'),
      onPrimary: () {
        setState(() => _touched = true);
        if (state.canContinue()) widget.onContinue();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            autofocus: true,
            enabled: !widget.busy,
            maxLength: 40,
            textInputAction: TextInputAction.done,
            onChanged: (v) {
              state.setUsername(v);
              setState(() => _touched = true);
            },
            onSubmitted: (_) {
              setState(() => _touched = true);
              if (state.canContinue()) widget.onContinue();
            },
            decoration: obDecoration(T.get('obUsernameHint'),
                    error: _error, helper: T.get('obUsernameHelp'))
                .copyWith(prefixIcon: const Icon(Icons.person_outline)),
          ),
          if (widget.errorKey != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ScrambleText(T.get(widget.errorKey!),
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Light / dark and the accent colour, chosen right after the name. Changes
/// apply at once, so the rest of setup already looks the way it will stay.
class ThemeStep extends StatelessWidget {
  const ThemeStep({
    super.key,
    required this.state,
    required this.onContinue,
    required this.onBack,
  });
  final OnboardingState state;
  final VoidCallback onContinue;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.palette_outlined,
      title: T.get('obThemeTitle'),
      subtitle: T.get('obThemeDesc'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: onBack,
      primaryLabel: T.get('obContinue'),
      onPrimary: onContinue,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ValueListenableBuilder<String>(
            valueListenable: themeNotifier,
            builder: (context, mode, _) => Row(children: [
              for (final key in const ['light', 'dark']) ...[
                Expanded(
                  child: ThemeModeTile(
                    dark: key == 'dark',
                    label: T.get(key == 'dark' ? 'darkMode' : 'lightMode'),
                    selected: mode == key,
                    onTap: () {
                      if (mode == key) return;
                      ThemeTransition.run(
                          context, () => themeNotifier.value = key);
                    },
                  ),
                ),
                if (key == 'light') const SizedBox(width: 12),
              ],
            ]),
          ),
          const SizedBox(height: 24),
          Text(T.get('appColor'),
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          ValueListenableBuilder<int>(
            valueListenable: accentNotifier,
            builder: (context, accent, _) => Wrap(
              spacing: 14,
              runSpacing: 14,
              children: [
                for (var i = 0; i < AppThemes.accents.length; i++)
                  Semantics(
                    button: true,
                    selected: accent == i,
                    label: T.get('accent$i'),
                    child: GestureDetector(
                      onTap: () => accentNotifier.value = i,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppThemes.accents[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: accent == i
                                ? scheme.onSurface
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                        child: accent == i
                            ? const Icon(Icons.check_rounded,
                                color: Colors.white)
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
