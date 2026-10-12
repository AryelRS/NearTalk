// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'NearTalk';

  @override
  String get stateLoading => 'Cargando';

  @override
  String get stateEmptyTitle => 'Nada por aquí todavía';

  @override
  String get stateEmptyMessage =>
      'Cuando haya algo que mostrar, aparecerá aquí.';

  @override
  String get stateErrorTitle => 'Algo salió mal';

  @override
  String get stateErrorMessage =>
      'No se pudo completar la acción. Inténtalo de nuevo.';

  @override
  String get stateOfflineTitle => 'Sin red local';

  @override
  String get stateOfflineMessage =>
      'Conéctate a una Wi-Fi o a un hotspot para hablar con tus contactos.';

  @override
  String get statePartial => 'Parte de la información no está disponible.';

  @override
  String get retry => 'Reintentar';

  @override
  String permissionTitle(String permission) {
    return 'Falta el permiso de $permission';
  }

  @override
  String get permissionMessageAsk =>
      'NearTalk solo lo usa para esta función. Puedes concederlo ahora.';

  @override
  String get permissionMessageSettings =>
      'Lo denegaste antes. Puedes activarlo en los ajustes del sistema.';

  @override
  String get permissionActionAllow => 'Permitir';

  @override
  String get permissionActionSettings => 'Abrir ajustes';

  @override
  String get permissionMicrophone => 'micrófono';

  @override
  String get permissionCamera => 'cámara';

  @override
  String get permissionNotifications => 'notificaciones';

  @override
  String get permissionNearbyDevices => 'dispositivos cercanos';

  @override
  String get onboardingTitle => 'Bienvenido a NearTalk';

  @override
  String get onboardingLiveTitle => 'Voz en vivo, sin grabaciones';

  @override
  String get onboardingLiveBody =>
      'Mantén pulsado para hablar. Si nadie escucha en ese momento, el audio se pierde: no hay notas de voz ni historial.';

  @override
  String get onboardingControlTitle => 'Tú decides quién suena';

  @override
  String get onboardingControlBody =>
      'Autorizas a cada contacto y puedes activar No molestar o desconectarte con un toque. Nadie puede saltarse tu elección.';

  @override
  String get onboardingLocalTitle => 'Sin servidores ni cuentas';

  @override
  String get onboardingLocalBody =>
      'Funciona en tu red local, incluso sin Internet. La voz viaja cifrada de extremo a extremo.';

  @override
  String get onboardingContinue => 'Continuar';

  @override
  String get homeNoContactsTitle => 'Aún no tienes contactos';

  @override
  String get homeNoContactsMessage =>
      'Para hablar con alguien, emparejen sus teléfonos en persona escaneando un código QR.';

  @override
  String get cancel => 'Cancelar';

  @override
  String get close => 'Cerrar';

  @override
  String get recoveryTitle => 'No se pudieron leer tus datos';

  @override
  String get recoveryTransientMessage =>
      'El almacén seguro del teléfono no respondió. Inténtalo de nuevo en un momento.';

  @override
  String get recoveryPermanentMessage =>
      'La clave que protege tus datos ya no está disponible, por ejemplo tras cambiar el bloqueo de pantalla. Tu identidad y tus contactos no se pueden recuperar.';

  @override
  String get recoveryStartOver => 'Empezar de cero';

  @override
  String get recoveryStartOverTitle => '¿Empezar de cero?';

  @override
  String get recoveryStartOverMessage =>
      'Se borrarán tu identidad y tus contactos de este teléfono. Tendrás que volver a emparejarte con cada persona.';

  @override
  String get recoveryStartOverConfirm => 'Borrar y empezar';

  @override
  String get homePair => 'Emparejar contacto';

  @override
  String get contactUnnamed => 'Contacto sin nombre';

  @override
  String get contactPending => 'Emparejamiento sin completar';

  @override
  String get pairingTitle => 'Emparejar';

  @override
  String get pairingIntro =>
      'Los dos teléfonos deben estar en la misma Wi-Fi o hotspot. Uno muestra su código y el otro lo escanea.';

  @override
  String get pairingNameLabel => 'Tu nombre (opcional)';

  @override
  String get pairingNameHelper =>
      'La otra persona lo verá como sugerencia de nombre.';

  @override
  String get pairingShowCode => 'Mostrar mi código';

  @override
  String get pairingScanCode => 'Escanear un código';

  @override
  String get pairingQrLabel => 'Código QR de emparejamiento';

  @override
  String get pairingInviteHint =>
      'Pide a la otra persona que lo escanee con NearTalk. Caduca en 2 minutos.';

  @override
  String get pairingOtherDevice =>
      'Otro dispositivo intentó usar este código. Si no fue la persona que tienes delante, cancela.';

  @override
  String get pairingScanHint =>
      'Apunta al código que muestra el otro teléfono.';

  @override
  String get pairingCameraErrorTitle => 'No se pudo abrir la cámara';

  @override
  String get pairingCameraErrorMessage =>
      'Permite el uso de la cámara para escanear el código. Solo se usa en esta pantalla.';

  @override
  String get pairingInvalidTitle => 'Este código no es de NearTalk';

  @override
  String get pairingInvalidMessage =>
      'Escanea el código que muestra NearTalk en el otro teléfono.';

  @override
  String get pairingIncompatibleTitle => 'Versión incompatible';

  @override
  String get pairingIncompatibleMessage =>
      'Este código es de una versión de NearTalk incompatible: actualiza la app en ambos teléfonos.';

  @override
  String get pairingBlockedTitle => 'Contacto bloqueado';

  @override
  String get pairingBlockedInviterMessage =>
      'Este código es de un contacto que bloqueaste. Mientras siga bloqueado, no se puede volver a emparejar.';

  @override
  String get pairingPeerBlockedMessage =>
      'Este teléfono es de un contacto que bloqueaste. No verá nada y el emparejamiento no se completará.';

  @override
  String get pairingConnecting => 'Conectando…';

  @override
  String get pairingVerifyTitle => 'Comprueben el código de seguridad';

  @override
  String get pairingVerifyMessage =>
      'Comparen los 15 dígitos con la otra pantalla. Si alguno es distinto, pulsa «No coinciden».';

  @override
  String pairingVerifyPeer(String name) {
    return 'Con $name';
  }

  @override
  String get pairingRepairing =>
      'Ya es tu contacto: confirmar actualiza su nombre y conserva tus permisos.';

  @override
  String get pairingMatch => 'Coinciden';

  @override
  String get pairingMismatch => 'No coinciden';

  @override
  String get pairingWaiting => 'Esperando a que la otra persona confirme…';

  @override
  String get pairingDoneTitle => 'Emparejados';

  @override
  String pairingDoneMessage(String name) {
    return '$name ya está en tus contactos, con permisos prudentes que podrás cambiar.';
  }

  @override
  String get pairingDone => 'Listo';

  @override
  String get pairingFailedTitle => 'No se completó el emparejamiento';

  @override
  String get pairingFailedExpired => 'El código caducó. Genera uno nuevo.';

  @override
  String get pairingFailedCancelled => 'Cancelaste el emparejamiento.';

  @override
  String get pairingFailedPeerCancelled =>
      'La otra persona canceló o los códigos no coincidían.';

  @override
  String get pairingFailedTimeout => 'Se agotó el tiempo de espera.';

  @override
  String get pairingFailedNoNetwork =>
      'Conéctate a una Wi-Fi o activa el hotspot para mostrar tu código.';

  @override
  String get pairingFailedUnreachable =>
      'No se pudo conectar con el otro teléfono. Comprueben que están en la misma red y que el código sigue en pantalla.';

  @override
  String get pairingFailedOtherDevice =>
      'Otro dispositivo usó este código y se canceló por seguridad. Genera uno nuevo.';

  @override
  String get pairingFailedCollision =>
      'Este teléfono se presenta como otro de tus contactos. Por seguridad no se emparejó.';

  @override
  String get pairingFailedTooManyPending =>
      'Tienes demasiados emparejamientos sin completar. Complétalos o elimínalos antes de añadir otro.';

  @override
  String get pairingFailedStorage =>
      'No se pudo guardar el contacto. Inténtalo de nuevo.';

  @override
  String get pairingFailedProtocol =>
      'La conexión con el otro teléfono falló. Inténtalo de nuevo.';

  @override
  String get pairingFailedIncomplete =>
      'Se perdió la conexión al final. El emparejamiento se completará la próxima vez que coincidan en la misma red.';

  @override
  String get pairingRetry => 'Volver a intentar';

  @override
  String get contactRenameTitle => 'Nombre del contacto';

  @override
  String get contactRenameLabel => 'Nombre local';

  @override
  String get contactRenameSave => 'Guardar';

  @override
  String get contactRenameFailed =>
      'No se pudo guardar el nombre. Inténtalo de nuevo.';
}
