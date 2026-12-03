// @date 2026-10-25
// @file app_localizations.dart
// @brief File description.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:diacritic/diacritic.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:mobile/core/l10n/translations/en.dart';
import 'package:mobile/core/l10n/translations/fr.dart';

/// Application localization manager with strict fallback:
/// 1. Current locale translation (e.g. French)
/// 2. Default English translation ('en')
/// 3. Translation key itself if missing in both
class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const Locale defaultLocale = Locale('en');

  static const List<Locale> supportedLocales = [Locale('en'), Locale('fr')];

  static const Map<String, Map<String, String>> _translations = {
    'en': enTranslations,
    'fr': frTranslations,
  };

  /// Lazily built reverse lookup maps per key prefix (e.g. `'bodyZone.'`),
  /// mapping normalized canonical suffixes and localized labels to full keys.
  static final Map<String, Map<String, String>> _prefixLookupCache = {};

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = [
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ];

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(defaultLocale);
  }

  static String _normalizeToken(String value) {
    return removeDiacritics(value.trim())
        .toLowerCase()
        .replaceAll(RegExp(r'[\s\-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_');
  }

  static Map<String, String> _indexForPrefix(String prefix) {
    return _prefixLookupCache.putIfAbsent(prefix, () {
      final index = <String, String>{};
      for (final table in _translations.values) {
        table.forEach((key, label) {
          if (!key.startsWith(prefix)) return;
          final suffix = key.substring(prefix.length);
          index.putIfAbsent(_normalizeToken(suffix), () => key);
          index.putIfAbsent(_normalizeToken(label), () => key);
        });
      }
      return index;
    });
  }

  /// Translates a [key] with optional parameter interpolation.
  ///
  /// Fallback chain:
  /// current locale -> 'en' -> raw [key]
  String tr(String key, [Map<String, String>? params]) {
    return trOrNull(key, params) ?? key;
  }

  /// Translates a [key] with optional parameter interpolation, returning `null`
  /// when the key is absent from both the current locale and English fallback.
  String? trOrNull(String key, [Map<String, String>? params]) {
    final langCode = locale.languageCode;
    final value = _translations[langCode]?[key] ?? _translations['en']?[key];
    if (value == null) return null;

    if (params == null || params.isEmpty) {
      return value;
    }

    var result = value;
    params.forEach((paramKey, paramValue) {
      result = result.replaceAll('{$paramKey}', paramValue);
    });
    return result;
  }

  /// Resolves a raw canonical or localized token (e.g. `'left_elbow'`,
  /// `'Coude gauche'`, `'elbow_left'`) against all translation keys sharing
  /// [prefix] (e.g. `'bodyZone.'`), returning the localized label if matched.
  String? trByPrefix(String prefix, String rawValue) {
    final normalized = _normalizeToken(rawValue);
    if (normalized.isEmpty) return null;

    final index = _indexForPrefix(prefix);
    String? matchedKey = index[normalized];

    if (matchedKey == null) {
      if (normalized.endsWith('_left')) {
        final flipped =
            'left_${normalized.substring(0, normalized.length - '_left'.length)}';
        matchedKey = index[flipped];
      } else if (normalized.endsWith('_right')) {
        final flipped =
            'right_${normalized.substring(0, normalized.length - '_right'.length)}';
        matchedKey = index[flipped];
      }
    }

    return matchedKey != null ? tr(matchedKey) : null;
  }
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) {
    return AppLocalizations.supportedLocales.any(
      (supported) => supported.languageCode == locale.languageCode,
    );
  }

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(AppLocalizations(locale));
  }

  @override
  bool shouldReload(covariant LocalizationsDelegate<AppLocalizations> old) =>
      false;
}

/// Convenience extension on [BuildContext] for translations.
extension LocalizationX on BuildContext {
  String tr(String key, [Map<String, String>? params]) {
    return AppLocalizations.of(this).tr(key, params);
  }

  String? trOrNull(String key, [Map<String, String>? params]) {
    return AppLocalizations.of(this).trOrNull(key, params);
  }

  String? trByPrefix(String prefix, String rawValue) {
    return AppLocalizations.of(this).trByPrefix(prefix, rawValue);
  }
}
