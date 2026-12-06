import 'package:flutter/material.dart';
import '../../widgets/pattern_background.dart';

import '../../utils/l10n.dart';
import '../../widgets/app_logo.dart';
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PatternBackground(
      pattern: BgPattern.rings,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  children: [
                    const Align(
                      alignment: Alignment.centerRight,
                      child: PreferenceButtons(),
                    ),
                    const Spacer(),
                    BareLogo(size: 136, semanticLabel: T.get('appTitle')),
                    const SizedBox(height: 28),
                    ScrambleText(
                      T.get(config.headlineKey),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium
                          ?.copyWith(fontWeight: FontWeight.w800, height: 1.15),
                    ),
                    const SizedBox(height: 12),
                    ScrambleText(
                      T.get(config.subtitleKey),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge
                          ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        onPressed: onStart,
                        child: ScrambleText(T.get('obGetStarted'),
                            style: const TextStyle(fontSize: 16)),
                      ),
                    ),
                    const SizedBox(height: 8),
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
      pattern: BgPattern.stripes,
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
