import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('es')];

  /// Nombre de la aplicación.
  ///
  /// In es, this message translates to:
  /// **'NearTalk'**
  String get appTitle;

  /// Etiqueta accesible del indicador de carga.
  ///
  /// In es, this message translates to:
  /// **'Cargando'**
  String get stateLoading;

  /// No description provided for @stateEmptyTitle.
  ///
  /// In es, this message translates to:
  /// **'Nada por aquí todavía'**
  String get stateEmptyTitle;

  /// No description provided for @stateEmptyMessage.
  ///
  /// In es, this message translates to:
  /// **'Cuando haya algo que mostrar, aparecerá aquí.'**
  String get stateEmptyMessage;

  /// No description provided for @stateErrorTitle.
  ///
  /// In es, this message translates to:
  /// **'Algo salió mal'**
  String get stateErrorTitle;

  /// No description provided for @stateErrorMessage.
  ///
  /// In es, this message translates to:
  /// **'No se pudo completar la acción. Inténtalo de nuevo.'**
  String get stateErrorMessage;

  /// No description provided for @stateOfflineTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin red local'**
  String get stateOfflineTitle;

  /// No description provided for @stateOfflineMessage.
  ///
  /// In es, this message translates to:
  /// **'Conéctate a una Wi-Fi o a un hotspot para hablar con tus contactos.'**
  String get stateOfflineMessage;

  /// Aviso cuando solo hay datos parciales.
  ///
  /// In es, this message translates to:
  /// **'Parte de la información no está disponible.'**
  String get statePartial;

  /// No description provided for @retry.
  ///
  /// In es, this message translates to:
  /// **'Reintentar'**
  String get retry;

  /// Título cuando un permiso del sistema fue denegado.
  ///
  /// In es, this message translates to:
  /// **'Falta el permiso de {permission}'**
  String permissionTitle(String permission);

  /// No description provided for @permissionMessageAsk.
  ///
  /// In es, this message translates to:
  /// **'NearTalk solo lo usa para esta función. Puedes concederlo ahora.'**
  String get permissionMessageAsk;

  /// No description provided for @permissionMessageSettings.
  ///
  /// In es, this message translates to:
  /// **'Lo denegaste antes. Puedes activarlo en los ajustes del sistema.'**
  String get permissionMessageSettings;

  /// No description provided for @permissionActionAllow.
  ///
  /// In es, this message translates to:
  /// **'Permitir'**
  String get permissionActionAllow;

  /// No description provided for @permissionActionSettings.
  ///
  /// In es, this message translates to:
  /// **'Abrir ajustes'**
  String get permissionActionSettings;

  /// No description provided for @permissionMicrophone.
  ///
  /// In es, this message translates to:
  /// **'micrófono'**
  String get permissionMicrophone;

  /// No description provided for @permissionCamera.
  ///
  /// In es, this message translates to:
  /// **'cámara'**
  String get permissionCamera;

  /// No description provided for @permissionNotifications.
  ///
  /// In es, this message translates to:
  /// **'notificaciones'**
  String get permissionNotifications;

  /// No description provided for @permissionNearbyDevices.
  ///
  /// In es, this message translates to:
  /// **'dispositivos cercanos'**
  String get permissionNearbyDevices;

  /// No description provided for @onboardingTitle.
  ///
  /// In es, this message translates to:
  /// **'Bienvenido a NearTalk'**
  String get onboardingTitle;

  /// No description provided for @onboardingLiveTitle.
  ///
  /// In es, this message translates to:
  /// **'Voz en vivo, sin grabaciones'**
  String get onboardingLiveTitle;

  /// No description provided for @onboardingLiveBody.
  ///
  /// In es, this message translates to:
  /// **'Mantén pulsado para hablar. Si nadie escucha en ese momento, el audio se pierde: no hay notas de voz ni historial.'**
  String get onboardingLiveBody;

  /// No description provided for @onboardingControlTitle.
  ///
  /// In es, this message translates to:
  /// **'Tú decides quién suena'**
  String get onboardingControlTitle;

  /// No description provided for @onboardingControlBody.
  ///
  /// In es, this message translates to:
  /// **'Autorizas a cada contacto y puedes activar No molestar o desconectarte con un toque. Nadie puede saltarse tu elección.'**
  String get onboardingControlBody;

  /// No description provided for @onboardingLocalTitle.
  ///
  /// In es, this message translates to:
  /// **'Sin servidores ni cuentas'**
  String get onboardingLocalTitle;

  /// No description provided for @onboardingLocalBody.
  ///
  /// In es, this message translates to:
  /// **'Funciona en tu red local, incluso sin Internet. La voz viaja cifrada de extremo a extremo.'**
  String get onboardingLocalBody;

  /// No description provided for @onboardingContinue.
  ///
  /// In es, this message translates to:
  /// **'Continuar'**
  String get onboardingContinue;

  /// No description provided for @homeNoContactsTitle.
  ///
  /// In es, this message translates to:
  /// **'Aún no tienes contactos'**
  String get homeNoContactsTitle;

  /// No description provided for @homeNoContactsMessage.
  ///
  /// In es, this message translates to:
  /// **'Para hablar con alguien, emparejen sus teléfonos en persona escaneando un código QR.'**
  String get homeNoContactsMessage;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
