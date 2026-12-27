import '../main.dart' show languageNotifier;
import '../onboarding/onboarding_config.dart';

final _english = <String, String>{
  for (final spec in OnboardingConfig.defaultCategorySpecs)
    spec.name: spec.nameEn,
  OnboardingConfig.standard.reservedCategoryName: 'Unspecified',
};
final _thai = <String, String>{
  for (final entry in _english.entries) entry.value: entry.key,
};

/// How a stored category or account name reads in the chosen language. Only
/// the app's own names have two languages; what the user typed is shown as
/// typed. Entries keep the stored name, so nothing saved ever changes.
String shownName(String stored) =>
    (languageNotifier.value == 'en' ? _english : _thai)[stored] ?? stored;
