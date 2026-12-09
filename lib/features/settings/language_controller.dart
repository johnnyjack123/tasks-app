import 'package:flutter/widgets.dart';

import '../../l10n/app_localizations.dart';

/// The user's choice of UI language.
///
/// Every translation in `lib/l10n` is offered. Adding a language means adding
/// `app_<code>.arb` with every key and running `flutter gen-l10n`; nothing
/// else lists languages.
class LanguageController extends ChangeNotifier {
  LanguageController({this._locale});

  Locale? _locale;

  /// Null follows the system.
  Locale? get locale => _locale;

  set locale(Locale? value) {
    if (value == _locale) return;
    _locale = value;
    notifyListeners();
  }

  /// The translated languages, each named in itself ("Deutsch", "English"),
  /// so a user can find their own even in a UI they cannot read.
  static Map<Locale, String> get available => {
    for (final locale in AppLocalizations.supportedLocales)
      locale: lookupAppLocalizations(locale).languageName,
  };

  /// The language the UI shows, for a system that prefers [systemLocales].
  Locale resolve(List<Locale> systemLocales) =>
      _locale ??
      basicLocaleListResolution(
        systemLocales,
        AppLocalizations.supportedLocales,
      );
}
