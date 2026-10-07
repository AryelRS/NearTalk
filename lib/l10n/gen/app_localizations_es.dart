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
  String get bootstrapMessage =>
      'Base técnica lista. Las funciones llegarán por fases.';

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
}
