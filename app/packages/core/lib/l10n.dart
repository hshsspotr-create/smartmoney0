/// الترجمة المشتركة بين التطبيق ومنطقة ولي الأمر (ADR-000 البند 1).
///
/// العربية هي اللغة الافتراضية والوحيدة المفعّلة في MVP. البنية جاهزة
/// للكردية السورانية (`ckb`) بإضافة ملف ARB، مع مفوّض Material/Cupertino
/// مخصص لأن Flutter لا يوفّر ترجمات `ckb` (ADR-001 س12).
library;

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;

import 'l10n/generated/app_localizations.dart';

export 'l10n/generated/app_localizations.dart';

/// اللغة الافتراضية للتطبيق.
const Locale defaultAppLocale = Locale('ar');

/// اللغات المفعّلة. تُؤخذ من ملفات ARB المولّدة حتى لا تتباعد القائمتان.
const List<Locale> appSupportedLocales = AppLocalizations.supportedLocales;

/// كل مفوّضي الترجمة: نصوص التطبيق، ثم Material وCupertino وWidgets.
const List<LocalizationsDelegate<Object?>> appLocalizationsDelegates =
    <LocalizationsDelegate<Object?>>[
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
    ];
