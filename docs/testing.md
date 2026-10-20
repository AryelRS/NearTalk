# Estrategia de pruebas y calidad

> Comando único: `tool/check.sh` (guardrails, formato, análisis estático, tests). Lo ejecutan personas, agentes y CI.

## 1. Principios

- La lógica del producto vive en el núcleo Dart puro para probarse rápido en host (ADR-0002).
- Cada invariante tiene al menos una prueba que falla si se rompe.
- Se prueba comportamiento, no implementación. Sin mocks de lo que es puro: se usa el objeto real.
- Dobles de prueba solo en fronteras de plataforma (`Transport`, `AudioService`, `Keystore`) y relojes inyectables.
- Un bug corregido deja una prueba de regresión.

## 2. Pirámide

| Nivel | Qué | Dónde | Cuándo corre |
|---|---|---|---|
| Unit | Política, cuotas, sesión, protocolo, validación, migraciones, ViewModels | `test/` | Cada cambio, CI |
| Widget | Pantallas y componentes, estados de UI, accesibilidad, layouts | `test/` | Cada cambio, CI |
| Golden | Componentes estáticos del Design System | `test/**/goldens/` | CI (Linux fijo) |
| Integración (1 dispositivo) | Arranque, permisos, servicio, navegación, rendimiento | `integration_test/` | Antes de cerrar fase y de release |
| Varios dispositivos | Descubrimiento, sesiones, audio, DND/bloqueo reales | Laboratorio y procedimiento §7 | Spikes, cierre de fase, release |

## 3. Pruebas obligatorias de invariantes (NFR-007)

| Invariante | Prueba mínima |
|---|---|
| DND sin bypass (spec §4) | Para cada tipo de evento y cada combinación de política de contacto, `decide` rechaza en `DO_NOT_DISTURB` (tabla exhaustiva) |
| Bloqueo con precedencia (spec §5) | `blocked: true` rechaza todo, sin importar estado ni favoritos |
| Cuotas de Zumbido (spec §8) | 3 en ráfaga aceptados, 4º descartado en ventana de 60 s; enfriamiento 45 s; ≤ 10 por 10 min; reloj falso |
| Anti-replay | Paquete repetido, fuera de ventana o con contador menor → descartado |
| Versión incompatible (NFR-006, AS-021) | Trama con versión desconocida → silencio a hora fija, sin respuesta sin autenticar; QR con `version` ≠ 1 → aviso de app incompatible (`docs/protocol/v1.md` §13, `qr.json`) |
| No persistencia (INV-001) | Guardrail estático + una transmisión completa (captura, AEAD, UDP, reproducción) bajo `IOOverrides` que falla ante cualquier archivo que no sea un documento del almacén (`test/core/storage/zero_audio_persistence_test.dart`) + inspección en dispositivo |
| Sin UI de reproducción (INV-002) | Widget test: ninguna pantalla contiene acciones/textos prohibidos |
| Límite de duración (AS-006, ADR-0015) | El receptor corta al superar su límite aunque el emisor siga enviando; el emisor corta en el suyo con `TX_END(limit)` (`session_test.dart`) |
| Receptor soberano en curso (INV-003) | Pasar a No molestar o Desconectado, bloquear o borrar al emisor a mitad de una transmisión la corta al instante y cierra el micrófono del emisor (`session_test.dart`) |
| Emergencia (INV-009) | Entrar a canal exige confirmación; banda visible; Zumbidos desactivados |

## 4. Unit tests

- Funciones puras con tablas de casos (`for` sobre registros) para política y cuotas.
- Tiempo controlado: reloj inyectado (`DateTime Function()`) o `fake_async` (ya es transitiva de `flutter_test`;
  declararla en `dev_dependencies` al usarla).
- Protocolo: ida y vuelta (serializar → parsear), vectores fijos y bytes aleatorios (con semilla fija) que nunca deben lanzar excepciones no controladas.
- Sesión: `LanSessionManager` reales hablando por loopback mediante `test/core/session/session_harness.dart`
  (`Peer` con su almacén, contactos, estado de recepción, condiciones del dispositivo y audio en memoria). Cada
  camino de cierre tiene su prueba: soltar, rechazo, tiempo agotado, inalcanzable, límite de cada extremo, 2 s sin
  media, canal caído sin `TX_END`, No molestar/bloqueo en curso. `Peer.rawChannelTo` abre un canal a mano para
  simular un emisor que falla o miente.
- Esperas: `eventually(condición)` en vez de `Future.delayed` fijos; un test con sockets reales no depende de que
  la máquina vaya rápida (un `delayed` fijo de 300 ms era la causa típica de intermitencias).
- Estado global (`Log.sink`, `Log.threshold`): cada test lo restaura en `tearDown`.

## 5. Widget tests

- Cada pantalla: todos los `UiState` (`design.md` §6) se renderizan sin excepción.
- Accesibilidad por pantalla: `androidTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`.
- Layouts: 320×640, 411×891, 891×411, 1280×800; texto al 100 % y 200 %. La matriz de `test/features/shell_test.dart`
  cubre la Home vacía **y con contactos** en cada estado de sesión (reposo, hablando, solicitud entrante, recepción
  silenciosa, con avisos) y el diálogo de permisos; ante un desborde, el fallo incluye el diagnóstico de Flutter.
- Interacción PTT: pulsar/mantener/soltar con `TestGesture`, incluido el pulgar que se desplaza y un segundo dedo.
- Permisos: `HomeScreen` recibe `RuntimePermissions` (funciones), así los flujos de rationale, concesión, rechazo y
  ajustes se prueban sin canal nativo.
- Revisión visual: los widget tests pintan con la fuente de prueba (cajas). Para revisar el aspecto real, un test
  temporal puede cargar Roboto y Material Icons del SDK (`bin/cache/artifacts/material_fonts`) con `FontLoader` y
  guardar capturas con `RenderRepaintBoundary.toImage`; no se versiona (no es un golden).

## 6. Golden tests

- Solo componentes estables y estáticos del Design System (chip de estado, banda de emergencia, `StateView`).
- No para pantallas completas ni contenido dinámico (cronómetros, listas, animaciones).
- Se generan y comparan en Linux/CI con fuente de prueba fija; actualizar goldens exige revisión visual en el PR.

### 6.1 Icono y recursos de marca

- Fuente única: `BrandMarkGeometry` (`design.md` §4.9). Tras cambiarla:
  `flutter test tool/brand/generate_brand_assets.dart` regenera el icono adaptativo, el splash y `branding/`.
- `test/android/launcher_icon_test.dart` falla si un archivo generado se aparta de la geometría, si vuelve un icono
  ráster de launcher o si los maestros pierden su tamaño o su regla de transparencia.
- `test/shared/widgets/brand_mark_test.dart` mantiene la marca dentro de la zona segura del icono adaptativo y sin
  trazos de menos de 1,5 px a 48 px.
- Comprobación de compilación: `flutter build apk --debug --target-platform android-arm64` y
  `aapt2 dump badging` deben mostrar `res/mipmap-anydpi-v26/ic_launcher.xml` como icono en todas las densidades.

## 7. Integración y pruebas con dispositivos reales

### 7.1 Laboratorio de dispositivos

El proyecto cuenta con **3 teléfonos Android y 1 tablet**, todos accesibles por **depuración inalámbrica** (R-016
mitigado). Las funciones que dependen de Android real (red, audio, servicio foreground, cámara) se validan en ellos.

| Rol | Modelo | Android (API) | RAM | Notas |
|---|---|---|---|---|
| Tablet · referencia provisional (menores prestaciones hasta ahora, AS-014) | HONOR ELN-W09 (Snapdragon 680, arm64, 1200×2000, sin SIM) | 13 (33) | 3,7 GB | MagicOS/Honor: `cmd wifi start-softap` bloqueado por el sistema |
| Teléfono 1 | Xiaomi Redmi Note 9S (Snapdragon 720G, arm64, 1080×2400, sin SIM) | 12 (31) | 5,4 GB | MIUI: prohíbe eventos de teclado inyectados; ahorro de batería agresivo (R-004) |
| Teléfono 2 | HUAWEI LMR-LX9 | 12 (31) | — | HarmonyOS/EMUI: pide confirmar en pantalla cada `adb install` (desactivar la verificación de instalaciones por USB) |
| Teléfono 3 | por registrar | | | Idealmente Android 16+ para probar R-017 |

Registrados el 2026-10-07 (conectados por USB). Ninguno tiene Android 16, así que el experimento de protección de
red local (R-017) espera a un dispositivo con esa versión.

Particularidades para pruebas desatendidas (F0.2):

- Con `adb shell dumpsys battery unplug` (simula batería sin desconectar `adb`), `svc power stayon` deja de aplicar y
  la pantalla se apaga. MIUI rechaza además `settings put system|global` e `input keyevent` desde el shell. Una app
  de prueba que deba seguir visible usa `setShowWhenLocked`, `setTurnScreenOn` y `FLAG_KEEP_SCREEN_ON` (así lo hacía
  el spike LAN).
- Ningún teléfono crea una zona Wi-Fi portátil por `adb` (MagicOS bloquea `cmd wifi start-softap`; MIUI no lo
  ofrece): se activa a mano.
- En el Redmi, `svc power stayon false` no restablece "Mantener pantalla activa": se desactiva en *Opciones de
  desarrollador*.
- Google Play Services mantiene un `MulticastLock` permanente en el Redmi (`dumpsys wifi`): las pruebas de multicast
  sin lock necesitan un dispositivo sin servicios de Google o comprobar antes quién lo mantiene.

Se registran al conectarlos por primera vez con:
`adb -s <serial> shell getprop ro.product.model` / `ro.build.version.release` / `ro.build.version.sdk`.

### 7.2 Conexión por depuración inalámbrica

Una vez por dispositivo **y por máquina de desarrollo**:

1. En el dispositivo: *Opciones de desarrollador → Depuración inalámbrica → Vincular dispositivo con código de
   vinculación*. Anota `IP:puerto` de vinculación y el código de 6 dígitos.
2. En la máquina: `adb pair <IP>:<puerto_vinculación> <código>`.

En cada sesión:

```bash
adb mdns services                      # dispositivos anunciados (_adb-tls-connect)
adb connect <IP>:<puerto>              # puerto de la pantalla principal de Depuración inalámbrica
adb devices -l && flutter devices      # confirmar
flutter run -d <id>                    # o: flutter install -d <id>
```

Si `adb connect` responde `failed to connect` aunque el dispositivo se anuncie por mDNS, falta el paso de
vinculación con esa máquina. Notas:

- Máquina y dispositivos deben estar en la misma red; esa red es también la LAN de prueba. Para pruebas "sin
  Internet", conectar todo a un router sin salida a Internet.
- La depuración inalámbrica mantiene la radio Wi-Fi activa y consume batería: en mediciones de batería, desconectar
  `adb` durante la medición y leer `dumpsys batterystats` al reconectar. Por USB, `dumpsys battery unplug` simula
  batería; los mAh de `batterystats` son entonces estimaciones del perfil de energía, no mediciones (ADR-0007).
- Android 16: probar la protección de red local con `adb shell am compat enable RESTRICT_LOCAL_NETWORK <paquete>` (R-017).

### 7.3 Procedimiento base con varios dispositivos

**Seguridad en pruebas de audio:** el altavoz del receptor no debe llegar al micrófono del emisor. Si llega, los dos
dispositivos forman un bucle de realimentación acústica que pita muy fuerte (R-019): ocurrió en F0.3. Dispositivos en
habitaciones distintas, o el receptor con auriculares a volumen bajo; volumen multimedia a la mitad como máximo; nunca
ganancia digital añadida; tonos de prueba a −30 dBFS o menos. Ante un pitido, parar enseguida (`am force-stop`).

1. Instalar build `profile` en todos; activar modo avión + Wi-Fi cuando la prueba sea "sin Internet".
2. Emparejar, descubrir, PTT en ambas direcciones, DND, bloqueo, Zumbidos (F2), canal público (F2).
3. Latencia: reproducir un clic junto al micrófono del emisor y grabar con un tercer dispositivo ambos sonidos;
   medir diferencia en un editor de audio. 20 repeticiones → p50/p95.
4. Inspección de persistencia: `adb shell run-as <package> find . -type f -newer <marca>` tras las sesiones;
   revisar `adb logcat` filtrado por el proceso.
5. Anotar dispositivos, versión de Android, red y resultados en `PROJECT_STATUS.md` (y en el ADR si fijan una decisión).

### 7.4 Pruebas de integración en un dispositivo

`integration_test/` usa el Keystore, libsodium y los canales reales. Con `TMPDIR="$HOME/.cache/neartalk-tmp"` (R-018)
y un solo dispositivo conectado:

```bash
flutter test integration_test/crypto_test.dart -d <serie>     # vector de sesión con libsodium en ARM
flutter test integration_test/identity_test.dart -d <serie>
# Reinicio real del proceso. `flutter test` desinstala la app al terminar (borra los datos y la clave del
# Keystore), así que estas fases usan `flutter run`, que reinstala conservando los datos; el resultado sale en
# `adb logcat -s flutter`.
flutter run --no-resident -t integration_test/identity_test.dart -d <serie> --dart-define=RESTART_PHASE=create
adb shell am force-stop <package>       # o reiniciar el teléfono
flutter run --no-resident -t integration_test/identity_test.dart -d <serie> --dart-define=RESTART_PHASE=verify
adb shell bmgr backupnow <package>      # con la app instalada: debe rechazarla (ADR-0016)
```

Para ejecutar cualquier suite sin perder la identidad ni los contactos reales, usar `flutter run -d <serie> -t
integration_test/<suite>.dart` en lugar de `flutter test`. El resultado (`All tests passed!`) sale en la consola de
`flutter run`, también en MagicOS. Esto deja instalado el binario de prueba y sobrescribe
`build/app/outputs/flutter-apk/app-debug.apk`, así que al terminar hay que recompilar la app
(`flutter build apk --debug --target-platform android-arm64`) y reinstalarla con `adb install -r`.

- `tool/two_device_pairing.sh <anfitrión> <invitado>` corre los escenarios de emparejamiento entre dos teléfonos
  reales (`integration_test/pairing_driver.dart`, instalado como la app; conserva los datos de la app real):
  feliz, «No coinciden», QR caducado, QR con otro secreto y QR cancelado por ocultar la app. Los dos teléfonos deben
  estar **desbloqueados con la pantalla encendida** (con la app en segundo plano el sistema corta su red y el par
  parece inalcanzable); el script lo exige antes de empezar. Los resultados salen de un archivo de registro de la app
  porque MagicOS no deja pasar al `logcat` los mensajes de Dart. Los otros escenarios de fallo (otro dispositivo usa
  el QR, contacto bloqueado, 8 `pending`, `device_id` repetido, abortos durante el guardado, límite por IP) se
  prueban en el equipo con sockets reales (`test/core/pairing/pairing_test.dart`; en CI fallan en vez de omitirse si el
  equipo no tiene una IPv4 privada). Excepción documentada: el conductor escribe el texto del QR, con la `psk` de un
  solo uso que caduca en segundos, en su registro de pruebas.
- `crypto_test.dart` reproduce en el dispositivo el handshake de sesión, las claves, la primera trama y el SAS de
  `handshake.json`, copiados en el test porque el dispositivo no lee los fixtures del host: si
  `tool/protocol_vectors.py` los regenera, hay que actualizarlos. También mide el coste de un handshake KK (línea
  `NTCRYPTO` del log; en profile, con `flutter run --profile --no-resident -t integration_test/crypto_test.dart`).
- `identity_test.dart` (F1.2) crea la identidad en un subdirectorio propio y la recarga con instancias nuevas.
  Comprueba que la clave privada no está en claro en el disco y que un documento manipulado o renombrado falla; al
  terminar borra su directorio.
- Con `RESTART_PHASE`, la fase `create` guarda la clave pública esperada y `verify` comprueba que la identidad
  sobrevive al reinicio. Entre las dos, `adb shell run-as <package> ls -la no_backup` debe mostrar archivos
  `-rw-------`, sin texto legible.

### 7.5 Regresiones de TD-021 / TD-022 y cierre visual TD-019

`integration_test/debt_regression_test.dart` usa su propio subdirectorio `no_backup/debt_regression`,
sin modificar los contactos reales. Ejecutar con `flutter run --no-resident` (no `flutter test`, que desinstala):

1. Con notificaciones permitidas: `flutter run --no-resident -d <serie> -t integration_test/debt_regression_test.dart --dart-define=DEBT_PHASE=create --dart-define=EXPECT_NOTIFICATIONS=true`.
2. Leer `adb -s <serie> shell run-as org.neartalk.neartalk cat no_backup/debt_regression_result.txt`: debe decir `PASS create canNotifyVoice=true`.
3. Detener el proceso y desactivar las notificaciones de NearTalk desde ajustes del sistema (en API 33+ también
   puede usarse `adb shell pm revoke org.neartalk.neartalk android.permission.POST_NOTIFICATIONS`).
4. Repetir con `DEBT_PHASE=verify` y `EXPECT_NOTIFICATIONS=false`: debe decir `PASS verify canNotifyVoice=false`.
   Comprueba el bloqueo persistido tras reinicio y que solo aviso se rechaza con la capacidad nativa real.
5. Restaurar el permiso/ajuste previo e instalar de nuevo el APK de producción debug. `verify` elimina únicamente
   el subdirectorio de prueba; el archivo de resultado puede retirarse tras recoger la evidencia.

TD-019 requiere una persona: TalkBack debe enfocar el PTT y anunciar «Toca para hablar»; doble toque inicia
voz y otro doble toque la detiene (alternativa automática de OQ-008); explorar la pantalla no transmite.
Sin TalkBack se conserva mantener y soltar. Registrar dispositivo/Android y resultado.
Resultado registrado el 2026-10-15: el propietario confirma en HONOR ELN-W09 (Android 13), con TalkBack activo
y la corrección `f5fb754`, que la transmisión continúa al soltar y puede detenerla con otra activación. Queda
validada esa interacción; esto no cierra las comprobaciones de iconos y splash de TD-019.
La regresión en `ptt_button_test.dart` combina puntero abajo → acción semántica → cambio de estado → puntero
arriba: soltar no debe repetir ni el inicio ni la parada. Esto prueba el manejo de eventos de Flutter; no acredita
que TalkBack nativo produzca esa combinación. Si el fallo persiste, recoger los mensajes estáticos de `ptt`
con `flutter attach` (`hold_start`, `hold_release_stop`, `toggle_start`, `toggle_stop`), sin datos de contacto ni audio.
Durante esta prueba no usar `uiautomator dump`: su `UiAutomation` suspende por defecto otros servicios de
accesibilidad y cambia el estado que se intenta observar. Usar `dumpsys accessibility` y capturas de pantalla;
una instrumentación propia tendría que pedir `FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES`
([Android](https://developer.android.com/reference/android/app/UiAutomation#FLAG_DONT_SUPPRESS_ACCESSIBILITY_SERVICES)).
Ver también icono en MIUI/MagicOS (sin recortes, claro/oscuro), iconos temáticos donde se admitan, y arranque
en frío (sin marca Flutter ni destellos) en API 29–30 y 31+. Una suite verde no sustituye estas pruebas.

Cómo hacerlo, aprendido el 2026-10-20:
- El splash se captura en frío con `adb shell am start -n org.neartalk.neartalk/.MainActivity` y varios
  `adb exec-out screencap` seguidos; en debug dura varios segundos.
- MIUI sustituye la ventana de arranque cuando la app se abre por `adb`: allí hay que abrirla tocando el icono.
- Los iconos temáticos y la API 29–30 necesitan un emulador, porque ningún teléfono del laboratorio los ofrece:
  - imágenes `google_apis` x86_64 (se instalan con `sdkmanager` y caben unos 8 GB por AVD);
  - en el launcher de Pixel se activan con
    `adb shell content update --uri content://com.google.android.apps.nexuslauncher.grid_control/icon_themed --bind boolean_value:b:true`;
  - en el dock, el anillo de «app sugerida» es del launcher, no del icono.
- El APK arm64 no arranca en esas imágenes x86_64: en API 30 se cierra al cargar `libflutter.so` y en API 33 no
  traduce ARM. El splash del sistema sí se ve, porque aparece antes de cargar la app. Un APK `android-x64` no
  compila sin `make` (R-018).
- Al terminar, borrar el AVD, la imagen y el paquete del emulador.

Resultado del 2026-10-20 (TD-019 cerrada):
- Icono correcto en MagicOS 7.1 (HONOR), en MIUI (Redmi, claro y oscuro) y como icono temático en Android 13.
- Splash en API 31+ correcto en claro y en oscuro.
- Splash en API 30 correcto en claro. En oscuro solo se vio la variante nocturna de la marca: tras varios cierres de
  la app, Android 11 dejó de mostrar la ventana de arranque y no se pudo medir el fondo.

### 7.6 Protocolo v1 rev. 4 y endurecimiento de la sesión (TD-023, TD-024)

Valida en dos teléfonos lo que los tests del equipo no cubren: `STATUS_ACK` entre dos apps reales, el `STATUS`
que cambia sobre un canal abierto y el listener endurecido con NSD y Wi-Fi reales. Requisitos: los dos teléfonos
con el APK de `e1b1b9b` o posterior (`flutter build apk --debug --target-platform android-arm64` e
`adb -s <serie> install -r build/app/outputs/flutter-apk/app-debug.apk`, que conserva identidad y contactos), ya
emparejados, en la misma Wi-Fi, desbloqueados y con la app abierta. Seguir la seguridad de audio de §7.3.

| # | En A | En B | Esperado en A |
|---|---|---|---|
| 1 | Abrir la lista de contactos | Disponible | B aparece «En red local» en pocos segundos (sonda §10) |
| 2 | Mantener la lista abierta | Pasar a «No molestar» | Desaparece «En red local» sin cerrar la lista (≤ 2 s): el canal de la sonda está confirmado (§7.3) |
| 3 | Igual | Volver a «Disponible» | B vuelve a «En red local» |
| 4 | Igual | Permisos de A → Voz en vivo → «Bloquear voz» | Desaparece «En red local», sin decir por qué (regla 4 de §9.1) |
| 5 | Igual | Restaurar la política y bloquear a A | Desaparece «En red local» (DP-015); desbloquear lo restaura |
| 6 | PTT hacia B | Disponible, voz permitida | La voz se oye; repetir de B a A |
| 7 | Pulsar PTT 4 veces seguidas, rápido | Disponible | Ninguna queda en «Conectando»; reutilizan el canal (no topan con los 3 canales cada 10 s) |
| 8 | Cerrar y abrir la app de A | — | A vuelve a ver a B «En red local»: la sonda nueva funciona con el canal anterior cerrado |
| 9 | — | `adb shell run-as org.neartalk.neartalk find . -type f -newer <marca>` en ambos | Ningún archivo de audio (INV-001) |

Registrar en `PROJECT_STATUS.md` los dispositivos, la versión de Android, la red y el resultado de cada paso. Las
llamadas (regla 4) no se prueban hasta TD-025. Un teléfono con 0.0.2 frente a uno nuevo no es necesario (AS-023).

Resultado del 2026-10-19, Redmi Note 9S (Android 12) como B y HONOR ELN-W09 (Android 13) como A, por USB y en la
misma Wi-Fi: pasos 1–9 superados. El paso 4 falló con el primer APK porque la sonda de B hacia A pisaba su propio
`STATUS` en A; se corrigió y se repitió con éxito.

**Llamadas (TD-025).** Sin SIM, la llamada se hace con una app VoIP en el receptor B. Pasos:
- Mientras A transmite, iniciar la llamada en B.
- Vigilar `adb -s <B> shell dumpsys audio | grep "Actual mode"`, que debe pasar a `MODE_IN_COMMUNICATION`. Si el
  modo no cambia, la llamada no ocurrió y la prueba no vale.

Esperado:
- La voz se corta en ≤ 1 s.
- A deja de ver «En red local» durante la llamada.
- A lo recupera a los pocos segundos de colgar, con la pantalla de A encendida para que haya sondas.
- Sin llamada, una recepción de 6–8 s debe seguir en `MODE_NORMAL` sin cortes.

Resultado del 2026-10-19 en el Redmi: superado, con la llamada de 23:48:18 a 23:48:35. La primera versión no
recuperaba la presencia al colgar; se corrigió releyendo el dispositivo cada 5 s.

## 8. Pruebas de rendimiento

Solo donde hay riesgo real: arranque, PTT, lista de contactos, cambio de estado, recepción en segundo plano.
`integration_test` en modo profile con `traceAction`, comparando con `docs/performance-budget.md`.

## 9. Cobertura

| Ámbito | Objetivo de líneas |
|---|---|
| `lib/core/policy`, `lib/core/session`, `lib/core/protocol` | ≥ 90 % |
| Resto de `lib/core` | ≥ 80 % |
| ViewModels | ≥ 80 % |
| Global | ≥ 70 % (informativo; no se escriben tests vacíos para subir el número) |

`flutter test --coverage` genera `coverage/lcov.info` (ignorado por git).

## 10. Linting y análisis estático

- `flutter analyze` con `analysis_options.yaml` (modo estricto de tipos, lints adicionales): 0 issues.
- `dart format` obligatorio.
- Guardrails propios en `tool/check.sh`: efectos GPU, fronteras de módulos, almacenamiento en módulos efímeros, secretos.

## 11. CI

`.github/workflows/ci.yml` (activo cuando exista remoto en GitHub): `flutter pub get` + `tool/check.sh` en
Ubuntu con Flutter fijado, más un job `android` con `flutter build apk --debug` (Gradle, manifest y código nativo).
En PR verifica además la firma DCO de cada commit.

## 12. Regresión y validación previa a release

F2.1 / DP-018: pruebas en `test/features/pairing/pairing_view_model_test.dart`,
`test/features/settings/listening_settings_screen_test.dart`, `test/shared/widgets/listening_preference_dialog_test.dart`,
`test/app/listening_settings_route_test.dart` y `test/core/contacts/contacts_test.dart` cubren consentimiento,
cancelación, reintento, cambios concurrentes de bloqueo/favoritos, revocación, listas y navegación.
Capturas opcionales de los tests del diálogo/Ajustes con `--dart-define=CAPTURE_UI=true` y
`--dart-define=FLUTTER_FONT_DIR=<SDK Flutter>/bin/cache/artifacts/material_fonts` en `build/f21-review/`.

Validación física F2.1 pendiente: emparejar dos dispositivos y comprobar que antes de confirmar no suena voz
automáticamente; Sí permite sonido en vivo con pantalla bloqueada; No exige «Escuchar», también tras desbloquear.
Cambiar de lista y reiniciar para comprobar persistencia; Favoritos, bloqueo, No molestar y llamada mantienen
prioridad. Terminar la transmisión debe retirar la notificación, sin audio guardado ni reproducción diferida.

El refinamiento PTT tiene regresiones en `test/features/home/voice_feedback_test.dart`: separación de rebuilds,
cancelación del medidor, TX→RX sin amplitud heredada, recepción silenciosa, movimiento reducido y los cuatro
estados a 320×640, claro/oscuro y texto 100/200 %. El medidor se prueba en `test/core/audio/audio_service_test.dart`.
Capturas de revisión opcionales (no versionadas): ejecutar ese test con `--dart-define=CAPTURE_UI=true` y
`--dart-define=FLUTTER_FONT_DIR=<SDK Flutter>/bin/cache/artifacts/material_fonts`; escribe `build/ui-review/`.
Sin estas opciones los tests no dependen de fuentes ni rutas externas.

Pendiente en Android (TD-028): hablar bajo/normal y guardar silencio, soltar/cancelar y volver a transmitir;
verificar barras y aro sin latidos falsos, modo TalkBack y recepción silenciosa. En profile, comprobar que solo
se repinta el área PTT, ausencia de actividad visual en reposo y presupuestos de `docs/performance-budget.md`.

Checklist en `docs/release.md` §4. Incluye: `tool/check.sh` verde, integración en dispositivo, procedimiento de
dos dispositivos completo, criterios de spec §17 aplicables a la fase, revisión de seguridad y rendimiento.
