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

  /// No description provided for @cancel.
  ///
  /// In es, this message translates to:
  /// **'Cancelar'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In es, this message translates to:
  /// **'Cerrar'**
  String get close;

  /// No description provided for @recoveryTitle.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron leer tus datos'**
  String get recoveryTitle;

  /// No description provided for @recoveryTransientMessage.
  ///
  /// In es, this message translates to:
  /// **'El almacén seguro del teléfono no respondió. Inténtalo de nuevo en un momento.'**
  String get recoveryTransientMessage;

  /// No description provided for @recoveryPermanentMessage.
  ///
  /// In es, this message translates to:
  /// **'La clave que protege tus datos ya no está disponible, por ejemplo tras cambiar el bloqueo de pantalla. Tu identidad y tus contactos no se pueden recuperar.'**
  String get recoveryPermanentMessage;

  /// No description provided for @recoveryStartOver.
  ///
  /// In es, this message translates to:
  /// **'Empezar de cero'**
  String get recoveryStartOver;

  /// No description provided for @recoveryStartOverTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Empezar de cero?'**
  String get recoveryStartOverTitle;

  /// No description provided for @recoveryStartOverMessage.
  ///
  /// In es, this message translates to:
  /// **'Se borrarán tu identidad y tus contactos de este teléfono. Tendrás que volver a emparejarte con cada persona.'**
  String get recoveryStartOverMessage;

  /// No description provided for @recoveryStartOverConfirm.
  ///
  /// In es, this message translates to:
  /// **'Borrar y empezar'**
  String get recoveryStartOverConfirm;

  /// No description provided for @homePair.
  ///
  /// In es, this message translates to:
  /// **'Emparejar contacto'**
  String get homePair;

  /// No description provided for @contactUnnamed.
  ///
  /// In es, this message translates to:
  /// **'Contacto sin nombre'**
  String get contactUnnamed;

  /// No description provided for @contactPending.
  ///
  /// In es, this message translates to:
  /// **'Emparejamiento sin completar'**
  String get contactPending;

  /// No description provided for @contactUnpaired.
  ///
  /// In es, this message translates to:
  /// **'Desemparejado por la otra persona · vuelve a emparejar'**
  String get contactUnpaired;

  /// No description provided for @pairingTitle.
  ///
  /// In es, this message translates to:
  /// **'Emparejar'**
  String get pairingTitle;

  /// No description provided for @pairingIntro.
  ///
  /// In es, this message translates to:
  /// **'Los dos teléfonos deben estar en la misma Wi-Fi o hotspot. Uno muestra su código y el otro lo escanea.'**
  String get pairingIntro;

  /// No description provided for @pairingNameLabel.
  ///
  /// In es, this message translates to:
  /// **'Tu nombre (opcional)'**
  String get pairingNameLabel;

  /// No description provided for @pairingNameHelper.
  ///
  /// In es, this message translates to:
  /// **'La otra persona lo verá como sugerencia de nombre.'**
  String get pairingNameHelper;

  /// No description provided for @pairingShowCode.
  ///
  /// In es, this message translates to:
  /// **'Mostrar mi código'**
  String get pairingShowCode;

  /// No description provided for @pairingScanCode.
  ///
  /// In es, this message translates to:
  /// **'Escanear un código'**
  String get pairingScanCode;

  /// No description provided for @pairingQrLabel.
  ///
  /// In es, this message translates to:
  /// **'Código QR de emparejamiento'**
  String get pairingQrLabel;

  /// No description provided for @pairingInviteHint.
  ///
  /// In es, this message translates to:
  /// **'Pide a la otra persona que lo escanee con NearTalk. Caduca en 2 minutos.'**
  String get pairingInviteHint;

  /// No description provided for @pairingOtherDevice.
  ///
  /// In es, this message translates to:
  /// **'Otro dispositivo intentó usar este código. Si no fue la persona que tienes delante, cancela.'**
  String get pairingOtherDevice;

  /// No description provided for @pairingScanHint.
  ///
  /// In es, this message translates to:
  /// **'Apunta al código que muestra el otro teléfono.'**
  String get pairingScanHint;

  /// No description provided for @pairingCameraErrorTitle.
  ///
  /// In es, this message translates to:
  /// **'No se pudo abrir la cámara'**
  String get pairingCameraErrorTitle;

  /// No description provided for @pairingCameraErrorMessage.
  ///
  /// In es, this message translates to:
  /// **'Permite el uso de la cámara para escanear el código. Solo se usa en esta pantalla.'**
  String get pairingCameraErrorMessage;

  /// No description provided for @pairingInvalidTitle.
  ///
  /// In es, this message translates to:
  /// **'Este código no es de NearTalk'**
  String get pairingInvalidTitle;

  /// No description provided for @pairingInvalidMessage.
  ///
  /// In es, this message translates to:
  /// **'Escanea el código que muestra NearTalk en el otro teléfono.'**
  String get pairingInvalidMessage;

  /// No description provided for @pairingIncompatibleTitle.
  ///
  /// In es, this message translates to:
  /// **'Versión incompatible'**
  String get pairingIncompatibleTitle;

  /// No description provided for @pairingIncompatibleMessage.
  ///
  /// In es, this message translates to:
  /// **'Este código es de una versión de NearTalk incompatible: actualiza la app en ambos teléfonos.'**
  String get pairingIncompatibleMessage;

  /// No description provided for @pairingBlockedTitle.
  ///
  /// In es, this message translates to:
  /// **'Contacto bloqueado'**
  String get pairingBlockedTitle;

  /// No description provided for @pairingBlockedInviterMessage.
  ///
  /// In es, this message translates to:
  /// **'Este código es de un contacto que bloqueaste. Mientras siga bloqueado, no se puede volver a emparejar.'**
  String get pairingBlockedInviterMessage;

  /// No description provided for @pairingPeerBlockedMessage.
  ///
  /// In es, this message translates to:
  /// **'Este teléfono es de un contacto que bloqueaste. No verá nada y el emparejamiento no se completará.'**
  String get pairingPeerBlockedMessage;

  /// No description provided for @pairingConnecting.
  ///
  /// In es, this message translates to:
  /// **'Conectando…'**
  String get pairingConnecting;

  /// No description provided for @pairingVerifyTitle.
  ///
  /// In es, this message translates to:
  /// **'Comprueben el código de seguridad'**
  String get pairingVerifyTitle;

  /// No description provided for @pairingVerifyMessage.
  ///
  /// In es, this message translates to:
  /// **'Comparen los 15 dígitos con la otra pantalla. Si alguno es distinto, pulsa «No coinciden».'**
  String get pairingVerifyMessage;

  /// No description provided for @pairingVerifyPeer.
  ///
  /// In es, this message translates to:
  /// **'Con {name}'**
  String pairingVerifyPeer(String name);

  /// No description provided for @pairingRepairing.
  ///
  /// In es, this message translates to:
  /// **'Ya es tu contacto: confirmar actualiza su nombre y conserva tus permisos.'**
  String get pairingRepairing;

  /// No description provided for @pairingMatch.
  ///
  /// In es, this message translates to:
  /// **'Coinciden'**
  String get pairingMatch;

  /// No description provided for @pairingMismatch.
  ///
  /// In es, this message translates to:
  /// **'No coinciden'**
  String get pairingMismatch;

  /// No description provided for @pairingWaiting.
  ///
  /// In es, this message translates to:
  /// **'Esperando a que la otra persona confirme…'**
  String get pairingWaiting;

  /// No description provided for @pairingDoneTitle.
  ///
  /// In es, this message translates to:
  /// **'Emparejados'**
  String get pairingDoneTitle;

  /// No description provided for @pairingDoneMessage.
  ///
  /// In es, this message translates to:
  /// **'{name} ya está en tus contactos, con permisos prudentes que podrás cambiar.'**
  String pairingDoneMessage(String name);

  /// No description provided for @pairingDone.
  ///
  /// In es, this message translates to:
  /// **'Listo'**
  String get pairingDone;

  /// No description provided for @pairingFailedTitle.
  ///
  /// In es, this message translates to:
  /// **'No se completó el emparejamiento'**
  String get pairingFailedTitle;

  /// No description provided for @pairingFailedExpired.
  ///
  /// In es, this message translates to:
  /// **'El código caducó. Genera uno nuevo.'**
  String get pairingFailedExpired;

  /// No description provided for @pairingFailedCancelled.
  ///
  /// In es, this message translates to:
  /// **'Cancelaste el emparejamiento.'**
  String get pairingFailedCancelled;

  /// No description provided for @pairingFailedPeerCancelled.
  ///
  /// In es, this message translates to:
  /// **'La otra persona canceló o los códigos no coincidían.'**
  String get pairingFailedPeerCancelled;

  /// No description provided for @pairingFailedTimeout.
  ///
  /// In es, this message translates to:
  /// **'Se agotó el tiempo de espera.'**
  String get pairingFailedTimeout;

  /// No description provided for @pairingFailedNoNetwork.
  ///
  /// In es, this message translates to:
  /// **'Conéctate a una Wi-Fi o activa el hotspot para mostrar tu código.'**
  String get pairingFailedNoNetwork;

  /// No description provided for @pairingFailedUnreachable.
  ///
  /// In es, this message translates to:
  /// **'No se pudo conectar con el otro teléfono. Comprueben que están en la misma red y que el código sigue en pantalla.'**
  String get pairingFailedUnreachable;

  /// No description provided for @pairingFailedOtherDevice.
  ///
  /// In es, this message translates to:
  /// **'Otro dispositivo usó este código y se canceló por seguridad. Genera uno nuevo.'**
  String get pairingFailedOtherDevice;

  /// No description provided for @pairingFailedCollision.
  ///
  /// In es, this message translates to:
  /// **'Este teléfono se presenta como otro de tus contactos. Por seguridad no se emparejó.'**
  String get pairingFailedCollision;

  /// No description provided for @pairingFailedTooManyPending.
  ///
  /// In es, this message translates to:
  /// **'Tienes demasiados emparejamientos sin completar. Complétalos o elimínalos antes de añadir otro.'**
  String get pairingFailedTooManyPending;

  /// No description provided for @pairingFailedStorage.
  ///
  /// In es, this message translates to:
  /// **'No se pudo guardar el contacto. Inténtalo de nuevo.'**
  String get pairingFailedStorage;

  /// No description provided for @pairingFailedProtocol.
  ///
  /// In es, this message translates to:
  /// **'La conexión con el otro teléfono falló. Inténtalo de nuevo.'**
  String get pairingFailedProtocol;

  /// No description provided for @pairingFailedIncomplete.
  ///
  /// In es, this message translates to:
  /// **'Se perdió la conexión al final. El emparejamiento se completará la próxima vez que coincidan en la misma red.'**
  String get pairingFailedIncomplete;

  /// No description provided for @pairingRetry.
  ///
  /// In es, this message translates to:
  /// **'Volver a intentar'**
  String get pairingRetry;

  /// No description provided for @contactRenameTitle.
  ///
  /// In es, this message translates to:
  /// **'Nombre del contacto'**
  String get contactRenameTitle;

  /// No description provided for @contactRenameLabel.
  ///
  /// In es, this message translates to:
  /// **'Nombre local'**
  String get contactRenameLabel;

  /// No description provided for @contactRenameSave.
  ///
  /// In es, this message translates to:
  /// **'Guardar'**
  String get contactRenameSave;

  /// No description provided for @contactRenameFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudo guardar el nombre. Inténtalo de nuevo.'**
  String get contactRenameFailed;

  /// No description provided for @receiveStateAvailable.
  ///
  /// In es, this message translates to:
  /// **'Disponible'**
  String get receiveStateAvailable;

  /// No description provided for @receiveStateFavoritesOnly.
  ///
  /// In es, this message translates to:
  /// **'Solo favoritos'**
  String get receiveStateFavoritesOnly;

  /// No description provided for @receiveStateDoNotDisturb.
  ///
  /// In es, this message translates to:
  /// **'No molestar'**
  String get receiveStateDoNotDisturb;

  /// No description provided for @receiveStateOffline.
  ///
  /// In es, this message translates to:
  /// **'Desconectado'**
  String get receiveStateOffline;

  /// No description provided for @receiveStateCannotReceive.
  ///
  /// In es, this message translates to:
  /// **'Sin red local para recibir'**
  String get receiveStateCannotReceive;

  /// No description provided for @contactFavorite.
  ///
  /// In es, this message translates to:
  /// **'Favorito'**
  String get contactFavorite;

  /// No description provided for @contactUnfavorite.
  ///
  /// In es, this message translates to:
  /// **'Quitar de favoritos'**
  String get contactUnfavorite;

  /// No description provided for @contactBlock.
  ///
  /// In es, this message translates to:
  /// **'Bloquear contacto'**
  String get contactBlock;

  /// No description provided for @contactUnblock.
  ///
  /// In es, this message translates to:
  /// **'Desbloquear contacto'**
  String get contactUnblock;

  /// No description provided for @contactBlockedBadge.
  ///
  /// In es, this message translates to:
  /// **'Bloqueado'**
  String get contactBlockedBadge;

  /// No description provided for @contactFavoriteBadge.
  ///
  /// In es, this message translates to:
  /// **'Favorito'**
  String get contactFavoriteBadge;

  /// No description provided for @contactOptions.
  ///
  /// In es, this message translates to:
  /// **'Opciones de {name}'**
  String contactOptions(String name);

  /// No description provided for @contactDelete.
  ///
  /// In es, this message translates to:
  /// **'Eliminar contacto'**
  String get contactDelete;

  /// No description provided for @contactDeleteTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Eliminar a {name}?'**
  String contactDeleteTitle(String name);

  /// No description provided for @contactDeleteMessage.
  ///
  /// In es, this message translates to:
  /// **'Se eliminará de tus contactos y se desemparejará este teléfono. Para volver a hablar, tendrán que volver a emparejarse en persona.'**
  String get contactDeleteMessage;

  /// No description provided for @contactDeleteConfirm.
  ///
  /// In es, this message translates to:
  /// **'Eliminar contacto'**
  String get contactDeleteConfirm;

  /// No description provided for @contactPermissionsTitle.
  ///
  /// In es, this message translates to:
  /// **'Permisos de {name}'**
  String contactPermissionsTitle(String name);

  /// No description provided for @contactLiveVoice.
  ///
  /// In es, this message translates to:
  /// **'Voz en vivo'**
  String get contactLiveVoice;

  /// No description provided for @contactLiveVoiceAllow.
  ///
  /// In es, this message translates to:
  /// **'Permitir'**
  String get contactLiveVoiceAllow;

  /// No description provided for @contactLiveVoiceAsk.
  ///
  /// In es, this message translates to:
  /// **'Preguntar antes de reproducir'**
  String get contactLiveVoiceAsk;

  /// No description provided for @contactLiveVoiceBlock.
  ///
  /// In es, this message translates to:
  /// **'Bloquear voz'**
  String get contactLiveVoiceBlock;

  /// No description provided for @contactLockedScreen.
  ///
  /// In es, this message translates to:
  /// **'Con pantalla bloqueada'**
  String get contactLockedScreen;

  /// No description provided for @contactLockedScreenNotify.
  ///
  /// In es, this message translates to:
  /// **'Notificar sin reproducir'**
  String get contactLockedScreenNotify;

  /// No description provided for @contactLockedScreenSpeaker.
  ///
  /// In es, this message translates to:
  /// **'Reproducir por altavoz'**
  String get contactLockedScreenSpeaker;

  /// No description provided for @contactLockedScreenBlock.
  ///
  /// In es, this message translates to:
  /// **'No permitir'**
  String get contactLockedScreenBlock;

  /// No description provided for @contactPolicySaved.
  ///
  /// In es, this message translates to:
  /// **'Permisos guardados'**
  String get contactPolicySaved;

  /// No description provided for @contactPolicyFailed.
  ///
  /// In es, this message translates to:
  /// **'No se pudieron guardar los cambios. Inténtalo de nuevo.'**
  String get contactPolicyFailed;

  /// No description provided for @clientIsolationTitle.
  ///
  /// In es, this message translates to:
  /// **'Posible bloqueo en la red'**
  String get clientIsolationTitle;

  /// No description provided for @clientIsolationMessage.
  ///
  /// In es, this message translates to:
  /// **'Si hay otros teléfonos en esta red y no aparecen, puede que la red bloquee la comunicación entre dispositivos; prueba con una zona Wi-Fi portátil.'**
  String get clientIsolationMessage;

  /// No description provided for @contactOnline.
  ///
  /// In es, this message translates to:
  /// **'En red local'**
  String get contactOnline;

  /// No description provided for @contactOffline.
  ///
  /// In es, this message translates to:
  /// **'No disponible'**
  String get contactOffline;

  /// No description provided for @pttHoldToTalk.
  ///
  /// In es, this message translates to:
  /// **'Mantén pulsado para hablar'**
  String get pttHoldToTalk;

  /// No description provided for @pttTapToTalk.
  ///
  /// In es, this message translates to:
  /// **'Toca para hablar'**
  String get pttTapToTalk;

  /// No description provided for @pttReleaseToEnd.
  ///
  /// In es, this message translates to:
  /// **'Suelta para terminar'**
  String get pttReleaseToEnd;

  /// No description provided for @pttTapToEnd.
  ///
  /// In es, this message translates to:
  /// **'Toca para terminar'**
  String get pttTapToEnd;

  /// No description provided for @pttConnecting.
  ///
  /// In es, this message translates to:
  /// **'Conectando…'**
  String get pttConnecting;

  /// No description provided for @pttTalking.
  ///
  /// In es, this message translates to:
  /// **'Hablando'**
  String get pttTalking;

  /// No description provided for @pttUnavailable.
  ///
  /// In es, this message translates to:
  /// **'No disponible'**
  String get pttUnavailable;

  /// No description provided for @pttSemanticsIdle.
  ///
  /// In es, this message translates to:
  /// **'Hablar con {name}'**
  String pttSemanticsIdle(String name);

  /// No description provided for @pttSemanticsTalking.
  ///
  /// In es, this message translates to:
  /// **'Transmitiendo voz a {name}'**
  String pttSemanticsTalking(String name);

  /// No description provided for @pttRemainingTime.
  ///
  /// In es, this message translates to:
  /// **'Tiempo restante: {seconds} segundos'**
  String pttRemainingTime(int seconds);

  /// No description provided for @permissionMicrophoneRationaleTitle.
  ///
  /// In es, this message translates to:
  /// **'NearTalk necesita el micrófono'**
  String get permissionMicrophoneRationaleTitle;

  /// No description provided for @permissionMicrophoneRationaleMessage.
  ///
  /// In es, this message translates to:
  /// **'Para transmitir tu voz en vivo al mantener pulsado el botón de hablar. El audio nunca se guarda ni se graba.'**
  String get permissionMicrophoneRationaleMessage;

  /// No description provided for @permissionMicrophoneDenied.
  ///
  /// In es, this message translates to:
  /// **'Se necesita permiso de micrófono para transmitir voz.'**
  String get permissionMicrophoneDenied;

  /// No description provided for @pttReceiving.
  ///
  /// In es, this message translates to:
  /// **'{name} está hablando'**
  String pttReceiving(String name);

  /// No description provided for @permissionActionContinue.
  ///
  /// In es, this message translates to:
  /// **'Continuar'**
  String get permissionActionContinue;

  /// No description provided for @permissionActionNotNow.
  ///
  /// In es, this message translates to:
  /// **'Ahora no'**
  String get permissionActionNotNow;

  /// No description provided for @permissionNotificationRationaleTitle.
  ///
  /// In es, this message translates to:
  /// **'NearTalk necesita mostrar notificaciones'**
  String get permissionNotificationRationaleTitle;

  /// No description provided for @permissionNotificationRationaleMessage.
  ///
  /// In es, this message translates to:
  /// **'Para mantener el servicio de recepción activo en segundo plano y recibir voz con la pantalla bloqueada.'**
  String get permissionNotificationRationaleMessage;

  /// No description provided for @permissionNotificationDenied.
  ///
  /// In es, this message translates to:
  /// **'Sin notificación, el sistema detendrá la recepción al bloquear la pantalla.'**
  String get permissionNotificationDenied;

  /// No description provided for @safeDegradationTitle.
  ///
  /// In es, this message translates to:
  /// **'El sistema detuvo NearTalk en segundo plano'**
  String get safeDegradationTitle;

  /// No description provided for @safeDegradationMessage.
  ///
  /// In es, this message translates to:
  /// **'La recepción fue interrumpida por el ahorro de batería del fabricante ({time}). Para recibir con la pantalla bloqueada, desactiva las restricciones de batería.'**
  String safeDegradationMessage(String time);

  /// No description provided for @safeDegradationActionBattery.
  ///
  /// In es, this message translates to:
  /// **'Ajustes de batería'**
  String get safeDegradationActionBattery;

  /// No description provided for @safeDegradationActionDismiss.
  ///
  /// In es, this message translates to:
  /// **'Entendido'**
  String get safeDegradationActionDismiss;

  /// Rótulo sobre el selector de estado de recepción.
  ///
  /// In es, this message translates to:
  /// **'Recepción'**
  String get homeReceiveSection;

  /// No description provided for @homeContactsSection.
  ///
  /// In es, this message translates to:
  /// **'Contactos'**
  String get homeContactsSection;

  /// Rótulo sobre el contacto al que se transmite al pulsar el PTT.
  ///
  /// In es, this message translates to:
  /// **'Hablar con'**
  String get pttTargetSection;

  /// No description provided for @pttBlocked.
  ///
  /// In es, this message translates to:
  /// **'Bloqueado'**
  String get pttBlocked;

  /// PTT desactivado mientras se recibe o se responde a una solicitud.
  ///
  /// In es, this message translates to:
  /// **'Ocupado'**
  String get pttBusy;

  /// No description provided for @incomingRequestTitle.
  ///
  /// In es, this message translates to:
  /// **'{name} quiere hablarte'**
  String incomingRequestTitle(String name);

  /// No description provided for @incomingRequestHint.
  ///
  /// In es, this message translates to:
  /// **'Si no respondes, se rechaza en unos segundos.'**
  String get incomingRequestHint;

  /// No description provided for @incomingRequestAccept.
  ///
  /// In es, this message translates to:
  /// **'Escuchar'**
  String get incomingRequestAccept;

  /// No description provided for @incomingRequestReject.
  ///
  /// In es, this message translates to:
  /// **'Rechazar'**
  String get incomingRequestReject;

  /// Recepción en modo solo aviso (pantalla bloqueada, ADR-0014): el audio no se reproduce.
  ///
  /// In es, this message translates to:
  /// **'{name} está hablando · sin sonido'**
  String pttReceivingSilent(String name);

  /// No description provided for @contactFavoriteHint.
  ///
  /// In es, this message translates to:
  /// **'Puede sonar aunque elijas «Solo favoritos».'**
  String get contactFavoriteHint;

  /// No description provided for @contactBlockHint.
  ///
  /// In es, this message translates to:
  /// **'No podrá hablarte. No se le avisa.'**
  String get contactBlockHint;

  /// No description provided for @contactLiveVoiceAllowHint.
  ///
  /// In es, this message translates to:
  /// **'Su voz suena en cuanto habla.'**
  String get contactLiveVoiceAllowHint;

  /// No description provided for @contactLiveVoiceAskHint.
  ///
  /// In es, this message translates to:
  /// **'Te pregunta antes de que suene.'**
  String get contactLiveVoiceAskHint;

  /// No description provided for @contactLiveVoiceBlockHint.
  ///
  /// In es, this message translates to:
  /// **'Su voz nunca suena.'**
  String get contactLiveVoiceBlockHint;

  /// No description provided for @contactLockedScreenNotifyHint.
  ///
  /// In es, this message translates to:
  /// **'Ves que habla, sin sonido.'**
  String get contactLockedScreenNotifyHint;

  /// No description provided for @contactLockedScreenSpeakerHint.
  ///
  /// In es, this message translates to:
  /// **'Suena aunque el teléfono esté bloqueado.'**
  String get contactLockedScreenSpeakerHint;

  /// No description provided for @contactLockedScreenBlockHint.
  ///
  /// In es, this message translates to:
  /// **'Ni sonido ni aviso.'**
  String get contactLockedScreenBlockHint;

  /// Versión pública anónima cuando Android oculta contenido sensible (DP-019, ADR-0014).
  ///
  /// In es, this message translates to:
  /// **'Un contacto quiere hablar'**
  String get voiceNoticePublic;

  /// Versión pública de voz audible: indica recepción activa sin revelar identidad (DP-019).
  ///
  /// In es, this message translates to:
  /// **'Un contacto está hablando'**
  String get voiceNoticePlayingPublic;

  /// Transmisión en modo solo aviso de un contacto con voz en vivo permitida: lo dicho antes no se recupera (ADR-0014).
  ///
  /// In es, this message translates to:
  /// **'Pulsa Escuchar o desbloquea para oírlo en vivo, desde ahora.'**
  String get voiceNoticeLiveHint;

  /// Solo aviso de un contacto que pregunta antes de sonar: desbloquear no lo reproduce.
  ///
  /// In es, this message translates to:
  /// **'Pulsa Escuchar para oírlo en vivo, desde ahora.'**
  String get voiceNoticeAskHint;

  /// Voz sonando con la app en segundo plano (spec §5: bloquear desde la notificación).
  ///
  /// In es, this message translates to:
  /// **'Para cortarlo, pulsa No molestar o Bloquear.'**
  String get voiceNoticePlayingHint;

  /// No description provided for @listeningSettingsTitle.
  ///
  /// In es, this message translates to:
  /// **'Ajustes de voz'**
  String get listeningSettingsTitle;

  /// No description provided for @listeningAlways.
  ///
  /// In es, this message translates to:
  /// **'Escuchar siempre'**
  String get listeningAlways;

  /// No description provided for @listeningAsk.
  ///
  /// In es, this message translates to:
  /// **'Preguntar siempre'**
  String get listeningAsk;

  /// No description provided for @listeningOther.
  ///
  /// In es, this message translates to:
  /// **'Otros permisos'**
  String get listeningOther;

  /// No description provided for @listeningEmpty.
  ///
  /// In es, this message translates to:
  /// **'No hay contactos en esta lista'**
  String get listeningEmpty;

  /// No description provided for @listeningSettingsHint.
  ///
  /// In es, this message translates to:
  /// **'Decide quién puede sonar automáticamente. Estas listas son independientes de Favoritos; los bloqueos y No molestar siguen teniendo prioridad.'**
  String get listeningSettingsHint;

  /// No description provided for @listeningConsentTitle.
  ///
  /// In es, this message translates to:
  /// **'¿Escuchar siempre a {name}, también con la pantalla bloqueada?'**
  String listeningConsentTitle(String name);

  /// No description provided for @listeningConsentExplanation.
  ///
  /// In es, this message translates to:
  /// **'Si eliges Sí y guardas, este contacto podrá hacer sonar su voz automáticamente, también con la pantalla bloqueada. Con No tendrás que pulsar Escuchar. Puedes cambiarlo en Ajustes de voz o en los permisos del contacto. Esto no cambia Favoritos ni desbloquea contactos; No molestar sigue teniendo prioridad.'**
  String get listeningConsentExplanation;

  /// No description provided for @listeningYes.
  ///
  /// In es, this message translates to:
  /// **'Sí'**
  String get listeningYes;

  /// No description provided for @listeningNo.
  ///
  /// In es, this message translates to:
  /// **'No'**
  String get listeningNo;

  /// No description provided for @listeningSaving.
  ///
  /// In es, this message translates to:
  /// **'Guardando…'**
  String get listeningSaving;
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
