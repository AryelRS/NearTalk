# Changelog

Todos los cambios relevantes de NearTalk se documentan aquí.

Formato basado en [Keep a Changelog 1.1.0](https://keepachangelog.com/es-ES/1.1.0/) y versionado
[SemVer 2.0.0](https://semver.org/lang/es/). Grupos adicionales: `Protocol` (wire format) y `Data` (esquema local).
Los cambios incompatibles llevan el prefijo **BREAKING:**. Proceso completo en `docs/release.md`.

## [Unreleased]

### Fixed

- DP-019: la notificación identifica al contacto y distingue la solicitud de la voz que ya suena. En pantalla bloqueada respeta el ajuste de contenido sensible de Android, con versión pública anónima.


### Added

- F2.1 / DP-018: consentimiento explícito de escucha al completar un emparejamiento y Ajustes de voz con
  «Escuchar siempre» y «Preguntar siempre», independientes de Favoritos. Las políticas individuales restantes
  se conservan en «Otros permisos». Cancelar o fallar al guardar no concede permisos de voz.

- Visualizador de voz PTT con barras laterales y halo circular suave (`VoiceHalo`) reactivo al RMS tanto en transmisión (captura de micrófono)
  como en recepción (reproducción entrante mediante `AudioService.playbackLevels`), limitado a 25 Hz, suavizado
  y con puerta de ruido; los aros exteriores (`SignalRings`) se mantienen estáticos preservando la función de temporizador (cuenta atrás de 60 s);
  sin animación decorativa en reposo ni simulación sintética sin audio. Recepción audible diferenciada con icono de altavoz y color índigo (`scheme.tertiary`).

- Núcleo criptográfico (`lib/core/crypto`, F1.2): libsodium 1.0.21 mediante `sodium` 4.0.4, `Noise_KK` y
  `Noise_IKpsk1`, claves por canal, contadores del emisor y ventana anti-replay de 128; reproduce los vectores
  oficiales de Noise y los de handshake, claves, SAS y tramas del protocolo v1 (en un dispositivo ARM, el vector de
  sesión y el SAS).
- Identidad local persistente (clave X25519 y `device_id`) en un almacén de documentos cifrados con el Android
  Keystore, con escritura atómica (ADR-0016). La UI empezará a usarla con el emparejamiento (F1.3).

- Emparejamiento QR mutuo (F1.3, FR-001): una persona muestra su código y la otra lo escanea con la cámara (sin
  Internet); las dos comparan los 15 dígitos del código de seguridad y confirman. Incluye el lector estricto del QR y
  de los mensajes del protocolo v1, el transporte TCP con tramas, la pantalla de emparejamiento, la lista de
  contactos, el alias local editable (OQ-010) y la pantalla de recuperación del almacén (empezar de cero solo si los
  datos no se pueden recuperar, con confirmación).
- Contactos y ajustes persistidos (`schemaVersion`); el onboarding se muestra una sola vez.
- Prueba automática entre dos teléfonos reales (`tool/two_device_pairing.sh`).
- Motor de política y gestión de recepción (F1.4, FR-004, FR-007):
  - Selector de estado de recepción (`ReceiveStateSelector`) con los 4 estados de la spec (`AVAILABLE`, `FAVORITES_ONLY`, `DO_NOT_DISTURB`, `OFFLINE`), persistido en ajustes y con degradación segura a `OFFLINE` si no hay red local para recibir.
  - Gestión y políticas por contacto en Home (`ContactTile`): soporte de favoritos, bloqueo inmediato con precedencia absoluta, configuración de permisos individuales (`live_voice`, `locked_screen_output`) en diálogo modal M3, y eliminación local simétrica (OQ-013) con confirmación destructiva.
  - Componente visual accesible `StatusChip` y selector responsivo con soporte para 200 % de escala de texto.
- Descubrimiento LAN y presencia privada (F1.5, FR-002, ADR-0007, OQ-004):
  - Anuncio y descubrimiento mDNS/DNS-SD nativo (`_neartalk._tcp`) mediante `NsdManager` en Android, con nombres de instancia efímeros `nt-<8hex>` generados aleatoriamente por arranque y sin registros TXT para preservar la privacidad de identidad.
  - Reconocimiento mutuo de presencia privada en LAN usando apretón de manos `Noise_KK` sobre TCP: los contactos emparejados intercambian su estado de disponibilidad sin exponer metadatos a terceros, y los extraños reciben un cierre silencioso retardado (250 ms ± 50 ms) para evitar enumeración.
  - Sondeo proactivo a pares descubiertos y a la última dirección IP conocida de cada contacto (`lastAddress`, `lastPort`), persistida en `ContactsRepository` (R-020).
  - Detección de aislamiento de cliente Wi-Fi tras 10 s sin pares descubiertos en red local (R-005, ADR-0007), mostrando un banner explicativo en la pantalla principal.
  - Indicador visual accesible de contacto en línea ("En red local") e icono diferenciado en `ContactTile`.
- Canal seguro y sesión PTT, plano de control (F1.6, FR-003 parcial):
  - Máquina de estados de sesión PTT (`SessionManager`, `SessionState`: `SessionIdle`, `SessionConnecting`, `SessionTalking`, `SessionReceiving`, `SessionAsking`, `SessionUnavailable`) con soporte para iniciador y receptor.
  - Implementación de `LanSessionManager` integrando canal seguro `Noise_KK` sobre TCP para intercambio de control (`TxRequest`, `TxAccept`, `TxReject`, `TxEnd`, `TxStop`, `RxReport`), timeouts estandarizados (12 s de espera de respuesta, 3 s de vivacidad, 10 s para decisiones de usuario `AskReceiver`, límite máximo de transmisión configurable a 60 s según ADR-0015).
  - Protección estricta de memoria efímera `EphemeralMemory` en RAM con poda por TTL (10 min) y capacidad FIFO (256 claves) para prevenir repetición de claves `e` (regla C2 de ADR-0006).
  - Cuotas de atención por identidad `IdentityQuotas` (10/min y 60/10 min según AS-020) para solicitudes `AskReceiver` y `NotifyOnly`.
  - Cierre silencioso ante versiones incompatibles de protocolo (`version != 1`) y rechazo estricto anti-replay.
  - Doble en memoria `MemorySessionManager` para pruebas de UI y testing hermético.
- Audio y PTT 1:1 de extremo a extremo (F1.7, FR-003, FR-005, ADR-0008, ADR-0015):
  - Motor de audio nativo en C (`ntaudio.c`) integrando AAudio (`VOICE_COMMUNICATION` para captura con AEC/NS y `USAGE_MEDIA` para reproducción en altavoz) y `libopus` 1.6.1 compilado vía CMake (CBR 24 kbps con padding RFC 6716 §3.2.5 a tamaño fijo $S=60$ bytes, FEC en banda, jitter buffer adaptativo de 40–120 ms, soft limiter y PLC).
  - Transporte seguro UDP de medios (`MediaSender` y `MediaReceiver` en `lib/core/transport/media_transport.dart`): cifrado AEAD ChaCha20-Poly1305 con AD de cabecera de 14 bytes y clave `mediaI2R` derivada del handshake KK, anti-replay estricto con ventana de 128 contadores, límites de tasa contra DoS (2000 dgram/s sin autenticar, 150 dgram/s autenticados) y corte por umbral de 50 violaciones en 5 s.
  - Servicio de audio en isolate secundario Dart (`PlatformAudioService`) y doble hermético en RAM (`MemoryAudioService`) garantizando la invariante de cero persistencia de audio en disco (INV-001, ADR-0005).
  - Componente de interfaz `PttButton` (≥ 120 dp, soporte para press-and-hold y alternativa accesible tap-to-talk OQ-008, cronómetro tabular de 60 s con corte automático DP-007 / ADR-0015 y feedback háptico inmediato).
  - Integración en `HomeScreen`: anclado ergonómico en zona del pulgar, selección visual de contacto (`selected`), diálogo explicativo de beneficio antes de solicitar permiso de micrófono `RECORD_AUDIO` (`PermissionRationaleDialog`, spec §12) e indicador visual de voz entrante con nombre de contacto.
  - Canal nativo de plataforma `DeviceChannel.kt` para comprobación y solicitud de permiso de micrófono sin dependencias pesadas de terceros.
- Servicio foreground y notificación persistente (F1.8, FR-006, FR-004, ADR-0002):
  - Servicio foreground nativo en Android (`ForegroundService`, `mediaPlayback`) con `NotificationChannel` de baja importancia (`IMPORTANCE_LOW`) para garantizar recepción y operación en segundo plano con pantalla apagada.
  - Notificación persistente con acciones directas para `No molestar` (`DND`) y `Desconectar`, despachadas mediante `NotificationActionReceiver` y `PendingIntent` inmutables.
  - Privacidad estricta en pantalla bloqueada (OQ-009, ADR-0014): `VISIBILITY_PRIVATE` con `setPublicVersion` genérica ("NearTalk activo") protegiendo la identidad de contactos y el contenido cuando el dispositivo está bloqueado.
  - Soporte de "No molestar" del sistema Android (OQ-011): lectura de `NotificationManager.currentInterruptionFilter` integrada reactivamente en `LanSessionManager.deviceConditionsProvider`.
  - Ciclo de vida robusto con `NearTalkApplication` y `FlutterEngineCache`: el motor Dart y los canales de plataforma se inicializan a nivel de aplicación, desacoplados del ciclo de vida de `MainActivity`.
  - Detección de paradas agresivas por el sistema / fabricantes (`ApplicationExitInfo`, API 30+; R-004, spec §12) con banner M3 de degradación segura y acceso directo a los ajustes de optimización de batería.
  - Diálogo de rationale antes de solicitar permiso de notificaciones `POST_NOTIFICATIONS` en Android 13+.
- Endurecimiento, verificación y demo P0 (F1.9, spec §17):
  - Suite de pruebas de invariantes P0 de la especificación:
    - Verificación automatizada de persistencia cero de audio (INV-001, ADR-0005) en memoria y disco (`test/core/storage/zero_audio_persistence_test.dart`).
    - Verificación física en hardware real (Redmi Note 9S y Honor ELN-W09) confirmando 0 archivos de audio en almacenamiento privado y 0 fugas en logs.
    - Verificación de ausencia total de controles de reproducción diferida o guardado de audio en interfaz (INV-002, `test/features/zero_audio_ui_test.dart`).
- Cierre del MVP 1:
  - Icono propio de la app: una radio de bolsillo que emite dos ondas, como icono adaptativo vectorial de Android
    con capa monocroma para los iconos temáticos de Android 13+, y splash con la marca en claro y oscuro. Sustituye
    al icono genérico de Flutter (TD-005). Maestros en `branding/` (SVG y PNG 1024 transparentes; PNG opacos de 512
    y 1024 para tienda e iOS), generados por `tool/brand/generate_brand_assets.dart` desde la misma geometría que
    la marca de la app.
  - Tarjeta de solicitud entrante «X quiere hablarte» con «Escuchar» y «Rechazar» para los contactos con la
    política por defecto «Preguntar antes de reproducir» (OQ-001).
  - El destinatario del PTT aparece siempre escrito («HABLAR CON · Ana») junto al botón.
- Notificaciones de voz entrante fuera de la app (TD-020, OQ-001, ADR-0014):
  - Con la app en segundo plano, «X quiere hablarte» llega como notificación con «Escuchar» y «Rechazar»; antes
    la solicitud solo se veía dentro de la app y se rechazaba sola.
  - Con la pantalla bloqueada, la transmisión en modo solo aviso se notifica en vivo («Un contacto quiere
    hablar») con «Escuchar», «No molestar» y «Bloquear contacto». «Escuchar», o desbloquear si el contacto tiene
    la voz permitida, la reproduce desde ese momento.
  - Mientras suena con la app en segundo plano queda un aviso para cortarla con «No molestar» o «Bloquear».
  - El aviso desaparece al terminar la transmisión y no deja rastro.
- La presencia («En red local») se consulta de verdad mientras la lista está en pantalla (TD-015, protocolo v1
  §10): cada contacto como mucho una vez cada 30 s, escalonada, nunca en segundo plano ni en «Desconectado». El
  canal de la consulta se reutiliza al pulsar para hablar, y un cambio de estado del otro (No molestar,
  bloqueo) llega al momento.
- Las notificaciones usan el icono de la marca en la barra de estado en lugar del de unos auriculares.

### Changed

- Pantalla principal refinada: superficies M3 neutras, teal, selección tonal de contactos, recepción 2×2
  adaptativa y PTT inferior de 120–124 dp; conserva gestos, TalkBack y solicitudes.
- Lenguaje visual «Señal» sobre Material 3 (`design.md` §2.1): paleta de marca teal-cian (variante `vibrant`),
  teal «al aire» mientras se transmite e índigo al recibir, anillos de señal en el PTT y en los estados vacíos y de resultado,
  rótulos de panel, avatares con inicial, avisos unificados y tipografía con más jerarquía, en claro y oscuro.
- Pantalla principal: tocar un contacto lo selecciona como destinatario (antes abría sus permisos); permisos,
  nombre, favorito, bloqueo y borrado están en su menú. El PTT queda abajo en vertical y al lado de la lista en
  horizontal o en pantallas anchas. Emparejar pasa a la barra superior (el botón flotante tapaba el PTT en 320 dp).
- El PTT responde al apoyar el dedo, sin retraso, y sigue transmitiendo aunque el pulgar se desplace; tras
  «No disponible» se puede volver a pulsar. Muestra «Bloqueado» u «Ocupado» cuando no se puede hablar.
- El diálogo de permisos de un contacto usa opciones con una línea que explica cada una.
- La recepción en modo solo aviso (pantalla bloqueada, ADR-0014) dice que la voz no suena en lugar de
  «Escuchando a…».
- El APK release de arm64 mide 22,3 MB, por encima del límite inicial de 20 MB (R-021).

### Fixed

- La presencia de un contacto ya no se marca «En red local» cuando es él quien sondea; ahora solo cuenta su `STATUS`
  (protocolo v1 §10). Con `STATUS_ACK`, cada sonda suya pisaba el «No disponible» de una voz bloqueada o de un
  bloqueo. Se vio en la prueba en dos teléfonos del 2026-10-19.
- TD-019 (PTT accesible, seguimiento): durante navegación accesible, el botón usa únicamente su acción semántica;
  un toque pendiente ya no puede repetir la activación al soltar. Dos regresiones comprueban que soltar no detiene
  lo recién iniciado ni reinicia lo recién detenido. El propietario confirma en HONOR con TalkBack activo que
  la voz continúa al soltar y puede detenerla con otra activación (2026-10-15).

- TD-019 (PTT): con TalkBack/navegación accesible se activa automáticamente «Toca para hablar / Toca para
  terminar», con acciones semánticas; corrige el gesto de mantener que falló en la prueba real. Sin lector
  de pantalla se conserva pulsar y soltar.

- TD-021: recibir `UNPAIR` conserva el contacto como desemparejado y mantiene su bloqueo incluso tras reiniciar;
  borra la última dirección, cierra sus canales y exige un nuevo emparejamiento mutuo para volver a hablar.
- TD-022: el modo solo aviso rechaza la transmisión cuando el permiso o el canal de notificaciones de voz
  están desactivados. La capacidad se consulta de nuevo en cada solicitud y falla cerrado ante errores.
- TD-023 (parcial): un contacto con emparejamiento pendiente no puede solicitar voz ni aprender presencia
  o dirección enviando mensajes no autorizados; el canal termina con `ERROR(unexpected_message)`.

- Tras un rechazo, un tiempo agotado o un contacto inalcanzable, la sesión se quedaba en «No disponible» para
  siempre: el PTT dejaba de funcionar y se rechazaban todas las llamadas entrantes hasta reiniciar la app.
- Al recibir `TX_STOP`, perder la vivacidad o cerrarse el canal, el micrófono seguía capturando hasta el límite
  de 60 s.
- El receptor no aplicaba su propio límite de 60 s (ADR-0015), no cortaba con 2 s sin media, se quedaba
  «Escuchando» si el emisor desaparecía sin `TX_END` y no cortaba la voz al pasar a No molestar, desconectarse o
  bloquear al emisor a mitad de una transmisión (INV-003).
- Cada transmisión sobre un canal reutilizado añadía un segundo lector del canal.
- Abrir la app antes de conectarse a una Wi-Fi la dejaba sin red hasta reiniciarla: ahora se revisa al volver a
  primer plano.
- El receptor guardaba como puerto del contacto el puerto efímero de origen de la conexión.
- Una captura detenida mientras arrancaba su isolate lo dejaba vivo, y una pulsación rápida posterior podía
  perder el suyo.
- Al pulsar y soltar el PTT mientras se comprobaba el permiso de micrófono (o tras concederlo en su diálogo), la
  transmisión empezaba sin nadie pulsando y el micrófono quedaba abierto hasta 60 s. Ahora, tras conceder el
  permiso, se vuelve a pulsar para hablar.
- Un PTT desmontado mientras se mantenía pulsado (al girar el teléfono) no cortaba la transmisión.
- En «Desconectado» la app seguía aceptando conexiones de sus contactos; ahora no escucha y cierra los canales
  abiertos (spec §4).
- Un contacto que no respondía tras el handshake dejaba el PTT en «Conectando» indefinidamente.
- Pulsar, soltar y volver a pulsar mientras se conectaba dejaba un canal abierto con sus claves.
- El mensaje 1 de una sesión: la memoria anti-repetición guardaba también los que no eran de ningún contacto, y la
  prueba de candidatos terminaba en el primero que coincidía (protocolo v1 §7.2).
- Dos revisiones de red simultáneas podían dejar parado el descubrimiento.
- El destinatario del PTT era una copia antigua del contacto: renombrarlo o bloquearlo no llegaba al botón.
- El diálogo previo al permiso de notificaciones mostraba un micrófono; a 200 % de texto «Desconectado» se partía
  a mitad de palabra.

### Security

- NearTalk ya no suena durante una llamada, telefónica o VoIP (TD-025, T-17):
  - Una llamada en curso rechaza la voz entrante y corta en un segundo la que ya sonaba.
  - Los contactos ven «No disponible» sin motivo y vuelven a ver la presencia al colgar.
  - No pide permisos nuevos.
- Las revocaciones ya no se deshacen (TD-026, T-38):
  - Cancelar un re-emparejamiento ya no restaura una versión anterior que deshacía un bloqueo, un borrado o un
    desemparejamiento recibido mientras tanto.
  - Un desemparejamiento que no se pudo guardar se vuelve a intentar solo.
- Endurecimiento de la sesión (TD-023, TD-024; 2026-10-19):
  - Un desemparejamiento recibido revoca al contacto y cierra todos sus canales aunque no se pueda guardar. Se
    guarda con la siguiente escritura que funcione (R-022, T-38).
  - El listener de sesión solo atiende orígenes de sus redes. Admite 2 conexiones a medio abrir por IP y 8 en total,
    y aplica presupuestos de mensajes 1 antes de cualquier DH: 30 cada 10 s por IP conocida; 5 por IP desconocida y
    100 entre todas (C2, T-19, T-23).
  - 3 canales confirmados por contacto cada 10 s y como mucho 32 canales entrantes (§7.2, §11).
  - El cierre sin respuesta se cuenta desde que llega la trama, así que su duración no revela cuántos contactos se
    probaron.
  - Solo un canal confirmado recibe los cambios de `STATUS` (T-41).
  - `STATUS` dice «No disponible» con el «No molestar» del sistema, en una llamada o con la voz bloqueada para ese
    contacto (regla 4 de §9.1).
  - La búsqueda de un contacto entre las instancias anunciadas prueba 4 a la vez y en orden aleatorio (T-30).
- Notificación de voz entrante (revisión de seguridad del 2026-10-15):
  - Sin nombre mientras la pantalla está bloqueada, aunque el sistema muestre todo el contenido. Se vuelve a
    ocultar al apagarse la pantalla y nunca llega a un reloj (OQ-009, T-18).
  - «Bloquear» exige desbloquear (T-42).
  - Los botones de un aviso sustituido dejan de funcionar en lugar de actuar sobre la transmisión nueva.
- Sesión (misma revisión):
  - Un canal entrante se cierra tras 40 s sin mensajes y a los 10 min (protocolo v1 §7.4). Así, un mensaje 1
    repetido no mantiene un canal que recibe los cambios de estado (T-41).
  - Nunca se llama a la última dirección de un contacto si no está en la red actual (T-29).
  - La búsqueda de un contacto prueba como mucho 16 direcciones y no empieza intentos nuevos pasados 3 s.
  - Borrar un contacto cierra sus canales, así que recibe silencio.
- Auditoría automatizada del `AndroidManifest.xml` (TD-013, T-09, T-35) en `test/android/manifest_audit_test.dart` garantizando que los servicios y receptores se mantengan no exportados (`exported="false"`), sin permisos abusivos y con protecciones de audio (`android:allowAudioPlaybackCapture="false"`) y backup (`android:allowBackup="false"`).
- Servicio foreground (F1.8): componente no exportado (`android:exported="false"`) y `PendingIntent` con `FLAG_IMMUTABLE` protegiendo contra secuestro de intents y ejecución remota indebida (OWASP MASVS).
- Sesión PTT (F1.6): rechazo inmediato y silencioso de mensajes 1 repetidos mediante memoria efímera en RAM de las últimas 256 claves `e` (10 min TTL); limitación de tasa por contacto para solicitudes que reclaman atención (AS-020).

- `tool/check.sh` verifica el SHA-256 del código fuente de libsodium que compila el paquete `sodium` (la firma
  minisign se comprobó al fijarlo).
- Las claves viven en memoria `sodium_malloc` y se borran al destruirse; el almacén local queda fuera de las copias
  de seguridad (`noBackupFilesDir`).
- Otras apps ya no pueden capturar el audio que reproduce NearTalk (`android:allowAudioPlaybackCapture="false"`).
- Emparejamiento: `FLAG_SECURE` en todo el flujo; el QR se cancela al ocultar la app; un solo QR activo y aviso si otro
  dispositivo lo usa; el anfitrión solo atiende orígenes de sus redes, con 2 conexiones a medio abrir por IP y 8 en
  total con expulsión; una cola de 8 tramas por conexión; un bloqueado no recibe nada.
- Los contactos y ajustes se muestran solo una vez guardados; el manifest solo declara `INTERNET` y `CAMERA`
  (`flutter_zxing` 3.1.0 fijado; guardrail para que solo dos widgets lo importen).

### Data

- `contacts.status` admite `unpaired`; se leen los documentos anteriores sin migración. Una versión anterior
  de la app no puede leer ese estado nuevo: no hacer downgrade tras recibir un desemparejamiento.

- Documento `identity` versionado: `schemaVersion` (1), clave privada y `device_id`, envuelto por el Keystore.
- Documentos `contacts` y `settings` versionados (`schemaVersion` 1): contactos por clave pública con estado de
  emparejamiento, `h`, marca `ack_h` y política; nombre propio y onboarding visto.

### Protocol

- Errata compatible v1 rev. 4, aprobada por el propietario el 2026-10-19: `STATUS_ACK` (`0x8A`, ignorable). El iniciador confirma el primer `STATUS` y el
  respondedor solo reenvía cambios de `STATUS` a canales confirmados (§7.3, T-41, AS-023). Un 0.0.2 lo ignora, y a un
  iniciador 0.0.2 le pueden llegar tarde los cambios de presencia.
- Aclaración del emparejamiento (`docs/protocol/v1.md` §4.5): un `ERROR` del par o un mensaje inesperado cuentan como
  aborto y borran el `pending`; sin cambio en el formato.

## [0.0.2] - 2026-10-09

Fase 0 cerrada: base, decisiones de producto, spikes y protocolo v1 aprobado. No distribuible.

### Added

- Base del repositorio (F0.0): análisis de la especificación y registros de supuestos, preguntas abiertas,
  decisiones pendientes y riesgos (`docs/requirements.md`).
- Arquitectura (`architecture.md`) y ADR-0001…0009.
- Diseño técnico y visual con Material 3 + Design System minimalista (`design.md`).
- Reglas del proyecto, seguridad, modelo de amenazas, estrategia de pruebas, presupuesto de rendimiento, versionado.
- Roadmap por fases y protocolo de continuidad entre sesiones (`ROADMAP.md`, `PROJECT_STATUS.md`, `AGENTS.md`).
- Agentes especializados y skill `handoff` para Claude Code (`.claude/`), incluido `commit-manager` para
  mantener un historial de commits pequeño, coherente y en Conventional Commits.
- Proyecto Flutter (Android) con tema M3 (`lib/app/theme/`), localización en español y pantalla inicial temporal.
- `tool/check.sh`: validación única con guardrails de efectos GPU, límites de módulos, persistencia de audio y secretos.
- CI, plantilla de PR y Dependabot preparados para cuando exista un remoto.

- `LICENSE` GPL-3.0-or-later, cabeceras SPDX verificadas por `tool/check.sh` y proceso de contribución con DCO.
- Decisiones de producto aprobadas (DP-001…DP-013) y ADR-0010…0015.
- `applicationId` centralizado con guardia que impide releases publicables mientras sea provisional; firma de release
  desde fuera del repositorio.
- Resultados de los spikes de Fase 0 (descubrimiento LAN y Noise sobre libsodium) en ADR-0006 y ADR-0007; el código
  de los spikes se eliminó al aceptar esos ADR y se recupera desde el historial de git.
- CI: compilación del APK debug y verificación DCO en pull requests.

- Pantalla de bienvenida que explica el modelo de privacidad y pantalla principal vacía (F1.1).
- Sistema de estados de UI (`UiState`, `StateView`) accesible y con movimiento reducido; registro sanitizado de errores.
- Motor de política del receptor para voz en vivo (`decideVoice`), con pruebas exhaustivas de bloqueo y No molestar.

### Protocol

- Especificación del protocolo v1 (`docs/protocol/v1.md`, revisión 3 tras la revisión de arquitectura y seguridad y su verificación):
  emparejamiento Noise IKpsk1 con SAS de 15 dígitos, canal de sesión Noise KK por TCP, voz Opus cifrada por UDP a
  tamaño constante, `notify_only`, ambos sentidos a la vez, bloqueo indistinguible de "no disponible", Zumbido,
  desemparejamiento, cuotas, límites, errores y versionado; vectores de prueba (incluidos handshakes de extremo a
  extremo verificados contra los vectores oficiales de Noise) en `test/fixtures/protocol/v1/`.

### Changed


- Versión mínima de Android: API 29 (Android 10).

### Security

- Releases publicables bloqueadas mientras el `applicationId` sea provisional (DP-002).

- Copias de seguridad y transferencia entre dispositivos desactivadas en Android (`allowBackup=false`,
  `data_extraction_rules.xml`).
