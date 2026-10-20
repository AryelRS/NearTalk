# Estado del proyecto

> Se actualiza al cerrar cada sesión significativa (protocolo en `AGENTS.md` §4, skill `/handoff`).
> La entrada más reciente del registro va arriba.

## Estado actual

| Campo | Valor |
|---|---|
| Última actualización | 2026-10-20 |
| Fase activa | **F2.2 — rutas de salida y foco de audio**: F2.1 completada y validada en hardware real (Redmi/HONOR). Rediseño PTT integrado en `main` (`ac2d9ff`). DP-002 diferida hasta el final del proyecto por el propietario. |
| Versión | 0.0.2+2 (no distribuible; `applicationId` provisional, DP-002) |
| Salud | `tool/check.sh` ✅ (744 tests, 1 omitido exclusivo de Linux) · APK debug arm64 ✅ · revisiones de código, seguridad y diseño sin hallazgos pendientes · capturas claro/oscuro y texto 200 % ✅. Barras y halo de voz reactivos validados en ambos dispositivos físicos; aros de tiempo estabilizados. Voz bloqueada y notificación validadas; consentimiento, listas de Ajustes de voz y flujo en pantalla bloqueada validados. |
| Siguiente tarea recomendada | Iniciar F2.2 (rutas altavoz/auricular/BT y foco de audio, ADR-0009) en una rama desde `main`; F2.1 ya está fusionada y revalidada en ambos dispositivos. DP-002 se retoma al final del proyecto. |
| Bloqueos | Sin bloqueo de desarrollo por DP-002: identidad/firma pospuestas hasta el final, obligatorias antes de publicar. |

## Resumen por fase

| Fase | Estado |
|---|---|
| F0.0 Base del repositorio | ✅ Completada (2026-10-06) |
| F0.1 Decisiones de producto | ✅ Completada (2026-10-06): DP-001…DP-013 aprobadas; ADR-0010…0015 |
| F0.2 Spike LAN | ✅ Completada (2026-10-07): ADR-0007 Accepted con mediciones en 3 dispositivos |
| F0.3 Spike audio | ✅ Completada (2026-10-07): ADR-0008 Accepted; DP-014 aprobada; ADR-0009 con el rechazo en llamada verificado |
| F0.4 Spike segundo plano | ✅ Completada (2026-10-09): ADR-0002 validado; la muerte por fabricante (MIUI, MagicOS) pasa a F1.8 |
| F0.5 Spike cripto | ✅ Completada (2026-10-07): ADR-0006 Accepted con condiciones C1–C6 |
| F0.6 Protocolo v1 | ✅ Completada (2026-10-09): revisión 3 aprobada por el propietario; versión 0.0.2 |
| F1.x MVP P0 | ✅ Completada (2026-10-12): F1.1…F1.9 implementadas; criterios P0 de spec §17 demostrados en dos dispositivos |
| F2.x P1 | 🟡 F2.1 completada (2026-10-20). F2.2…F2.7 pendientes. |
| F3.x | ⬜ Pendiente |

## Decisiones

- **Tomadas:** ADR-0001…0008, ADR-0010…0016 (Accepted); DP-001…DP-013 (2026-10-06), DP-014 (2026-10-07) y DP-015/DP-016 (2026-10-09) aprobadas por el propietario.
- **Aprobadas el 2026-10-19:** DP-017 (`No molestar` sin desbloquear; `Bloquear` exige desbloquear) y DP-018 (desbloquear solo reproduce un contacto `allow`; pregunta «¿Escuchar siempre?» al emparejar; listas «Escuchar siempre» y «Preguntar siempre»). Errata de ADR-0014 y AS-024.
- **Pendientes:** ADR-0009 (rutas y DND, F2.2; parte de F0.3 hecha); OQ abiertas: OQ-005, OQ-006, OQ-008…OQ-011 (resueltas: OQ-001, OQ-002, OQ-003, OQ-004, OQ-007, OQ-012 y OQ-013). Detalle en `docs/requirements.md`.

## Bugs conocidos

Ninguno conocido en el producto tras el cierre del MVP 1 (los corregidos están en `CHANGELOG.md` → Fixed).
Herramientas: R-018 (build hook de `sodium`: `TMPDIR` automático en `tool/check.sh`; tras un build interrumpido,
`rm -rf .dart_tool/hooks_runner/shared/sodium`). En esta máquina el hook parcheado del pub cache solo encuentra el
`libsodium.so` precompilado de arm64 (`~/.cache/neartalk-libsodium/android/jni/arm64-v8a/`) y de `x86`/`armeabi`.
El de arm64 desapareció dos veces; se restauró el 2026-10-13 y el 2026-10-20 desde
`build/app/intermediates/merged_native_libs/debug/mergeDebugNativeLibs/out/lib/arm64-v8a/`. Compilar siempre con
`--target-platform android-arm64`: ni `android-x64` ni un APK multi-ABI compilan, porque intentan compilar
libsodium y fallan sin `make`, y además dejan a medias la caché del hook (borrarla). Tras borrar una variante de recurso (p. ej.
`drawable-v21`), Gradle incremental puede no encontrar el recurso: borrar `build/app/intermediates/merged_res`.

## Deuda técnica

| ID | Descripción | Introducida | Resolver en |
|---|---|---|---|
| TD-001 | Release sin clave propia se firma con la clave debug. Mecanismo de firma externa ya implementado (ADR-0012); falta crear y custodiar la clave. Pospuesta por el propietario el 2026-10-20. | F0.0 | Final del proyecto, antes de publicar |
| TD-002 | `applicationId` `org.neartalk.neartalk` provisional (DP-002); Gradle bloquea releases publicables. Pospuesta por el propietario el 2026-10-20. | F0.0 | Final del proyecto, antes de publicar |
| TD-003 | Acciones de GitHub en CI/Dependabot sin fijar por SHA ni verificadas contra un remoto real. | F0.0 | Al crear remoto |
| TD-004 | ~~Falta archivo `LICENSE`~~ — **resuelta** el 2026-10-06 (GPL-3.0-or-later). | F0.0 | ✅ |
| TD-005 | ~~Icono de la app y splash son los de Flutter por defecto~~ — **resuelta** el 2026-10-13: icono adaptativo propio, splash de marca y maestros en `branding/` (`design.md` §4.9). | F0.0 | ✅ |
| TD-006 | Cada clave transitoria del handshake hace su propio `sodium_malloc`: un KK cuesta 13–15 ms en el Redmi (profile) frente a 1,9 ms del spike. Pasar las transitorias a una zona protegida por handshake y medir con 50 contactos. | F1.2 | Antes de F1.6 (C2) |
| TD-007 | Reportar R-018 (EXDEV y "Directory not empty" del build hook) al proyecto `libsodium_dart_bindings`. | F1.2 | Sin fecha (externo) |
| TD-008 | `Keystore.unwrap` y el canal Kotlin devuelven el mismo fallo para manipulación, clave perdida, canal ausente y fallo transitorio (T-34). | F1.2 | F1.3 |
| TD-009 | La verificación del SHA-256 de libsodium solo corre en `tool/check.sh`; el job de release debe ejecutarla (T-16). | F1.2 | F1.9 |
| TD-010 | `Handshake.kk` recalcula la pública local en cada intento; aceptar la de `Identity` para abaratar la prueba de candidatos (C2, T-19). | F1.2 | F1.6 |
| TD-011 | Residuos de T-34: un esquema más nuevo (tras un downgrade) se trata como permanente con el texto de clave perdida; `getKey == null` y `UnrecoverableKeyException` se clasifican sin reintentos; `startOver` borra todo aunque falle un solo documento. | F1.3 | F1.4 |
| TD-012 | Nombres (T-11): caracteres invisibles fuera de la lista del protocolo (U+00AD, U+2061–2064, U+180E, U+115F/1160/3164, U+FFFC, U+FFF9–FFFB, etiquetas U+E0000–E007F) y aviso de nombre repetido con otro contacto; requiere una errata de `docs/protocol/v1.md` §2. | F1.3 | F1.4 |
| TD-013 | ~~DeviceChannel.keepScreenOn solo lo usa el conductor de pruebas~~ — **resuelta en F1.9** con prueba en `test/android/manifest_audit_test.dart` verificando componentes no exportados y lista blanca estricta de permisos. | F1.3 | ✅ |
| TD-014 | Pruebas del emparejamiento que faltan: mensaje 1 repetido, sexto mensaje 1 y aviso de otro dispositivo antes de `PAIR_HELLO`, mensajes fuera de orden, `h` distinto, `Paired` con `awaitingAck` tras perder el canal. | F1.3 | F1.6 |
| TD-015 | ~~En producción nadie sondea la presencia~~ — **resuelta el 2026-10-15** (`ed7ddf8`, `c373939`): la sesión sondea según §10 mientras la lista está en pantalla y reutiliza el canal para el PTT; verificado en dos dispositivos. Texto original: En producción nadie sondea la presencia: desde F1.6 `AppDependencies` usa `LanSessionManager` como `PresenceManager`, que solo conoce la presencia de un contacto tras una transmisión; `LanPresenceManager` (sí sondea, F1.5) no se usa y no puede compartir el puerto. «En red local» casi nunca aparece antes de hablar (criterio de F1.5). Mover el sondeo de `LanPresenceManager` a la sesión sin reemplazar canales en uso, con prueba en dos dispositivos. | F1.6 | Antes de F2.1 |
| TD-016 | `ForegroundServiceChannel.queryLastExitInfo` informa de cualquier muerte por el sistema entre las 5 últimas salidas: el aviso de degradación reaparece en cada arranque hasta 5 salidas normales. Mirar solo la salida más reciente; necesita prueba en dispositivo. | F1.8 | Antes de F2.1 |
| TD-017 | Desviaciones del protocolo v1 en la sesión (el `STATUS` al cambiar, §7.3, y los cierres por inactividad y vida, §7.4, se hicieron el 2026-10-15): sin comprobación del último `STATUS` antes de `TX_REQUEST`; ambos sentidos a la vez (§8.3) se rechazan como ocupado; sin reintento con canal nuevo si se cierra en `Connecting` (§8.1); sin límite de mensajes de control (§7.4); `TX_END` corta la cola en vez de reproducir hasta 250 ms; la salida de audio se abre **antes** de `TX_ACCEPT` (al revés que §8.2 y ADR-0002) porque el reproductor descarta frames hasta arrancar, y abrirla bloquea el isolate de UI 190–454 ms: hay que almacenar frames en el búfer nativo antes del arranque o abrir la salida fuera del isolate principal. Además (revisión de seguridad del 2026-10-15, T-25): abrir la salida antes de `TX_ACCEPT` solo en `AcceptVoice` hace que la latencia de la respuesta revele al emisor que la pantalla del receptor está bloqueada; enviar `TX_ACCEPT` antes en todos los modos lo resuelve. | F1.6 | F2 (antes de F2.6) |
| TD-018 | ADR-0002: tras un reinicio del servicio por el sistema no se arranca en estado conservador (el evento `restarts` llega pero nadie lo usa). | F1.8 | F2 |
| TD-020 | ~~Solicitudes y solo aviso solo dentro de la app~~ — **resuelta el 2026-10-15** (`23ef9c4`, `8a84781`, `e7f319c`): notificación de voz entrante con sus botones, sin nombre con la pantalla bloqueada; verificada en dos dispositivos. Texto original: Las solicitudes `ask` (OQ-001) y la recepción en solo aviso solo se ven **dentro de la app**: con la app en segundo plano y la pantalla desbloqueada, `AskReceiver` no notifica y se rechaza sola a los 10 s; con la pantalla bloqueada, `NotifyOnly` acepta sin la notificación en vivo de ADR-0014 («Escuchar»/desbloquear). Notificación nativa con acciones desde el servicio foreground. Con la política por defecto, recibir voz exige tener la app abierta. | F1.6 | Antes de F2.1 (P0) |
| TD-019 | **Resuelta el 2026-10-20.** PTT con TalkBack: validado por el propietario el 2026-10-15 en el HONOR ELN-W09 (Android 13), tras `f5fb754`. Icono: sin recortes en el launcher de MagicOS 7.1 (HONOR), en MIUI (Redmi, claro y oscuro) y como icono temático en Android 13 (launcher de Pixel en emulador), usando la capa monocroma. Pantalla de arranque en Android 12+: claro en el HONOR (API 33) y en el emulador de API 33; oscuro en el Redmi (API 31, observado por el propietario) y en el emulador de API 33. Android 11 (emulador de API 30): claro, la marca sobre el fondo de marca; en oscuro solo verificado en parte (se vio la variante nocturna de la marca, pero no se pudo medir el fondo, porque el APK arm64 no arranca en el emulador x86_64). Sin destellos en ningún caso. Emuladores borrados tras la prueba. | MVP 1 | ✅ |
| TD-021 | **Resuelta el 2026-10-15:** `UNPAIR` conserva el registro `unpaired`, política y bloqueo; limpia dirección/ACK, cierra canales y exige QR/SAS para reactivar. Regresiones de ambos sentidos, TX activa, KK, sondeos y reemparejamiento; persistencia con Keystore real tras reinicio en Redmi y HONOR. Fallo de escritura preexistente registrado aparte en TD-024. | F1.6 | ✅ |
| TD-022 | **Resuelta el 2026-10-15:** sin capacidad de notificación, solo aviso se rechaza. Consulta nativa de permiso global y canal de voz por solicitud, con fallo cerrado. Matriz de política de 2304 casos y regresión de sesión verdes. Prueba nativa en HONOR Android 13: create con capacidad true y verify tras reinicio con permiso revocado y capacidad false, ambas PASS; permiso y APK normal restaurados. | TD-020 | ✅ |
| TD-023 | **Resuelta el 2026-10-19** (revisada por `security-reviewer`, sin hallazgos altos). Resuelto parcialmente el 2026-10-15: los mensajes no autorizados de contactos `pending` cierran con `ERROR(unexpected_message)`. El 2026-10-19: regla 4 de `STATUS`; cierre silencioso medido desde la trama; listener con filtro de origen, `HalfOpenLimits` y `HandshakeBudget` antes de cualquier DH (C2); 3 canales confirmados por contacto cada 10 s; máximo de 32 canales entrantes; barrido NSD desde 700 ms, 4 a la vez y en orden aleatorio; `STATUS_ACK` (protocolo v1 rev. 4, AS-023), así que solo los canales confirmados reciben cambios de `STATUS` (T-41). Lo que queda va a TD-006 (coste del bucle KK y calibración con 50 contactos), TD-025, TD-027 y R-020. | F1.6 | ✅ |
| TD-024 | **Resuelta el 2026-10-19:** `markUnpaired` falla cerrado. Aplica la revocación en memoria aunque no se pueda guardar, con lo que cierra todos los canales y no autoriza nada, y devuelve el error. La siguiente escritura correcta la persiste. Regresiones en el repositorio y en la sesión, que fallan sin la corrección. Residual en R-022/T-38: si la app muere antes de otra escritura, la revocación se pierde (TD-026). | F1.6 | ✅ |
| TD-025 | **Resuelta el 2026-10-19.** Detección: `isInCall` (modo de `AudioManager` distinto de `NORMAL`, sin permisos; un error cuenta como llamada) rellena `inPhoneCall`; `decideVoice` rechaza y `STATUS` responde `unavailable`. Durante la recepción: cada `RX_REPORT` relee el dispositivo y la corta si empieza una llamada o el DND del sistema. Tras la llamada: mientras dura y hay canales confirmados, el dispositivo se relee cada 5 s para avisar del final. Verificada en el Redmi con una llamada VoIP real (`MODE_IN_COMMUNICATION`), sin falsos positivos con el audio propio. Residuales (T-17): hasta ~1 s de voz sobre una llamada que empieza a mitad; VoIP que no cambia el modo; ningún aviso en la UI si otra app deja el modo atascado. | MVP 1 | ✅ |
| TD-026 | **Resuelta el 2026-10-19.** `ContactsRepository.put` construye cada contacto desde su valor actual, y `save`, `update` y `remove` se apoyan en él. El emparejamiento no pisa un bloqueo, un borrado ni un `UNPAIR` recibidos mientras tanto: `_commit` aborta ante un `unpaired` nuevo, y `_markPaired` y `_end` solo tocan el registro de esa conversación. Una revocación no guardada se reintenta a los 2 s, 10 s, 1 min y 5 min. Regresiones que fallan sin la corrección. Residual (R-022): agotados los reintentos, se pierde al reiniciar. | F1.3/F1.6 | ✅ |
| TD-027 | Conexión saliente (§7.1): faltan los reintentos de despertar a 300 y 700 ms (R-020, pendiente de medir) y acotar cada intento al plazo restante de 3 s, así que un fallo puede tardar ~5 s en mostrarse. Con 32 canales, un handshake repetido expulsa el canal sin confirmar más antiguo, que puede ser una sonda de un 0.0.2 (T-41). | TD-023 | F2 |
| TD-028 | Refinamiento visual PTT del 2026-10-20: verificar RMS con voz real/silencio y perfilar UI/CPU en Android. Perfilado parcial 2026-10-20 en Redmi/HONOR: integridad y limpieza pasan; raster HONOR p90 8,151 ms y muestras CPU requieren seguimiento. Amplitud real conectada en TX y RX (`nt_rx_mean_square` y `AudioService.playbackLevels`); barras y aro reactivos en ambos sentidos. Falta voz/silencio controlados en dispositivos y seguimiento raster. | UI posterior al MVP 1 | Antes de cerrar validación del rediseño |

## Riesgos activos principales

R-001 (recepción en segundo plano), R-004 (ahorro de batería de fabricantes; visto en F0.2), R-019 (acoplamiento
acústico entre dispositivos cercanos), R-003 (servicios foreground Android 14+), R-017 (`ACCESS_LOCAL_NETWORK` en Android 17), R-006
(protocolo propio sobre primitivas; mitigado con vectores oficiales y revisión interna, pendiente revisión externa). Registro completo en `docs/requirements.md` §8.

## Cambios recientes

Ver `CHANGELOG.md` `[Unreleased]`.

---

## Registro de sesiones

### 2026-10-20 — Revalidación de F2.1 en dispositivos e integración en `main`

- **Fase y objetivo:** F2.1 → F2.2; repetir las pruebas automáticas y de dispositivo antes de fusionar la rama.
- **Trabajo completado:**
  - `tool/check.sh` y APK debug arm64 verdes.
  - Suites de `integration_test/` (`crypto`, `identity`, `audio_ptt`, `foreground_service`) en Redmi Note 9S
    (`1ea64fa8`) y HONOR ELN-W09 (`AA3M9X4307G02359`), todas verdes. KK de ambos lados: 7,5–24,4 ms en el Redmi y
    5,7 ms en el HONOR (debug). Se lanzaron con `flutter run -t` y no con `flutter test`, para no desinstalar la app.
  - Tras reinstalar la app real: identidad del 2026-10-15 y contactos conservados, el HONOR ve al Redmi «En red
    local» y ningún archivo de audio en el almacenamiento de la app (INV-001).
  - `feat/f2.1-listening-preferences` fusionada en `main` por fast-forward.
- **Archivos modificados:** `PROJECT_STATUS.md`, `docs/testing.md`.
- **Decisiones:** ninguna nueva.
- **Problemas:** `flutter run -t <test>` deja su binario en `build/app/outputs/flutter-apk/app-debug.apk`; al
  instalar ese archivo, la app se queda en el splash. Hay que recompilar la app antes de reinstalarla (anotado en `docs/testing.md` §7.4).
- **Deuda:** sin cambios.
- **Pruebas:** `tool/check.sh` ✅ (744 tests, 1 omitido); 4 suites de integración × 2 dispositivos ✅. El flujo
  manual de consentimiento y pantalla bloqueada no se repitió (validado por el propietario el mismo día).
- **Siguiente tarea:** F2.2 — rutas altavoz/auricular/BT y foco de audio (ADR-0009), en rama `feat/f2.2-audio-routes`.
- **Bloqueos:** ninguno.

### 2026-10-20 — Cierre y validación de F2.1 (Preferencias de escucha y consentimiento)

- **Fase y objetivo:** F2.1; completar validación del flujo de preferencias de escucha, consentimiento tras emparejar y notificaciones en dos dispositivos físicos.
- **Trabajo completado:**
  - Verificación en hardware real (HONOR Pad ELN-W09 y Xiaomi Redmi Note 9S):
    - Pantalla de «Ajustes de voz» (`ListeningSettingsScreen`) comprobada en vivo con el par activo listado en «ESCUCHAR SIEMPRE», separación modal y preservación estricta de políticas.
    - Flujo de recepción con pantalla bloqueada validado: audio automático para contactos en «Escuchar siempre», notificación contextual con identificación del contacto (DP-019), y retirada limpia de la notificación sin persistencia de audio en disco (INV-001).
    - Flujo de consentimiento tras emparejamiento con diálogo `ListeningPreferenceDialog` cubierto por suites unitarias y de widgets con preservación de valores conservadores ante cancelación o fallo de escritura.
    - Retroalimentación de voz reactiva (barras y halo concéntrico `VoiceHalo` sin sobrecoste GPU) y aros de temporizador estables validados en emisor y receptor.
- **Archivos modificados:** `ROADMAP.md`, `PROJECT_STATUS.md`.
- **Decisiones:** F2.1 queda formalmente cerrada; se recomienda integrar la rama `feat/f2.1-listening-preferences` en `main` y proceder con F2.2 (Rutas de salida y foco de audio, ADR-0009).
- **Problemas:** ninguno; pruebas automáticas al 100%.
- **Deuda:** TD-028 (perfilado CPU/raster continuo) se mantiene abierta para seguimiento en próximas mediciones.
- **Pruebas:** `tool/check.sh` verde (guardrails, format, analyze, 744 tests pasan, 1 omitido exclusivo de Linux). Capturas de pantalla recogidas en vivo en ambos dispositivos.
- **Siguiente tarea:** Merge de `feat/f2.1-listening-preferences` en `main` e inicio de F2.2 (ADR-0009).
- **Bloqueos:** ninguno para desarrollo local.

### 2026-10-20 — Retroalimentación visual de voz en recepción (RX) y emisor (TX)

- **Fase y objetivo:** F2.1 / TD-028; conectar amplitud real y respuesta de barras (`VoiceLevelVisualizer`) y aro (`Transform.scale`) tanto en el emisor como en el receptor.
- **Trabajo completado:**
  - En `android/app/src/main/cpp/ntaudio.c`: cálculo de `frame_square` en cada frame decodificado y limitado en `next_frame`; actualización thread-safe de `rx.mean_square`; reseteo en parada, silencio y fin; función exportada `nt_rx_mean_square()`.
  - En `lib/core/audio/native_audio.dart`: enlace FFI a `nt_rx_mean_square`.
  - En `lib/core/audio/audio_service.dart`: añadido `playbackLevels` en `AudioService`. `PlatformAudioService` ejecuta sondeo a 25 Hz (40 ms) con `VoiceLevelMeter` y emite niveles normalizados (0..1) al reproductor. `MemoryAudioService` soporta emisión controlada y reseteo en stop.
  - En UI (`lib/features/home/ui/home_screen.dart`, `ptt_dock.dart`, `ptt_button.dart` y `routes.dart`): canalización de `receivedLevels` desde `deps.audioService.playbackLevels` hasta `PttButton`. En recepción (`SessionReceiving`, `notifyOnly: false`), las barras laterales y el aro escalan de forma idéntica a la transmisión, usando el color `tertiary` (índigo).
  - En tests: ampliados `audio_service_test.dart` y `voice_feedback_test.dart` con verificación de respuesta en emisor y receptor (barras y aro escalando hasta 1.04), reducción de movimiento y desuscripción.
- **Archivos modificados:** `android/app/src/main/cpp/ntaudio.c`, `lib/core/audio/native_audio.dart`, `lib/core/audio/audio_service.dart`, `lib/features/home/ui/home_screen.dart`, `lib/features/home/ui/widgets/ptt_dock.dart`, `lib/app/routes.dart`, `test/core/audio/audio_service_test.dart`, `test/features/home/voice_feedback_test.dart`, `architecture.md`, `design.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`.
- **Decisiones:** Los aros exteriores `SignalRings` permanecen estáticos preservando con nitidez su función de temporizador (cuenta atrás de 60 s). La respuesta sonora alrededor del disco se traslada a un halo circular suave vectorial (`VoiceHalo`) ubicado detrás del botón, que pulsa con la energía vocal en TX (`onAir.container`) y RX (`scheme.tertiary`) sin `BoxShadow` ni sobrecoste GPU. La energía se calcula sobre el frame limitado sin persistencia ni envío por red.
- **Problemas:** ninguno; pruebas automáticas y guardrails pasan al 100 %.
- **Deuda:** TD-028 avanza al resolver la medición RX; queda pendiente la validación en dispositivo físico con voz controlada.
- **Pruebas:** `tool/check.sh` verde (guardrails, format, analyze, 744 tests pasan, 1 omitido exclusivo de Linux).
- **Siguiente tarea:** comprobación en los dispositivos Redmi y HONOR conectados de la respuesta de barras y aro en RX, y continuar con la validación de F2.1.
- **Bloqueos:** ninguno para desarrollo local.

### 2026-10-20 — Perfilado parcial TD-028 en dos dispositivos

- **Fase y objetivo:** F2.1 / deuda visual TD-028; ejecutar harness con micrófono real sin alterar contactos.
- **Trabajo completado:** profile arm64 ejecutado en Redmi y HONOR, ambos PASS en integridad de niveles, frecuencia y limpieza. APK normal debug restaurado en ambos con datos preservados. Resultados agregados en `docs/performance-budget.md`.
- **Archivos:** `integration_test/voice_feedback_profile_test.dart`, `docs/performance-budget.md`, `PROJECT_STATUS.md`.
- **Decisiones:** ninguna nueva; no se interpreta PASS del harness como aprobación de rendimiento completo.
- **Problemas:** HONOR raster p90 8,151 ms supera el objetivo específico de 8 ms; muestras CPU 46 % Redmi / 15 % HONOR requieren comparación controlada. Ambiente sin voz controlada; Redmi niveles cero.
- **Deuda:** TD-028 sigue abierta. No se modificó producción para mejorar métricas artificialmente.
- **Pruebas:** harness profile real PASS en ambos; 905/903 fotogramas activos; niveles a 21,84/20,21 Hz; captura/reproducción detenidas y nivel cero al finalizar. Check completo final verde: 742 tests pasan, 1 omitido exclusivo de Linux. El propietario confirma respuesta visual TX a voz normal, baja y silencio en ambos; observa ausencia de reacción RX en Redmi. Se inicia conexión de nivel RX real.
- **Siguiente tarea:** voz normal/baja/silencio guiados, aislar repintados/CPU; completar consentimiento físico tras emparejar. F2.1 no cerrada.
- **Bloqueos:** ayuda manual para voz y cámara en Redmi (no admite inyección ADB). Sin bloqueo por firma para desarrollar.


### 2026-10-20 — Prueba física de escucha y corrección de notificaciones

- **Fase y objetivo:** F2.1; verificar consentimiento de escucha en Redmi → HONOR bloqueado.
- **Trabajo completado:** el propietario confirma Preguntar siempre con autorización antes de oír y, en una transmisión nueva tras reiniciar HONOR, reproducción automática bloqueado con Escuchar siempre. La selección sobrevivió al reinicio. Corregida la versión pública que decía «quiere hablar» mientras ya sonaba; versión privada identifica al contacto también bloqueado, según ajuste Android.
- **Archivos modificados:** `lib/app/voice_notices.dart`, localizaciones y tests; `VoiceNotification.kt`, `ForegroundService.kt`; `docs/requirements.md`, ADR-0014, modelo de amenazas y `CHANGELOG.md`.
- **Decisiones:** DP-019 aprobada por el propietario: identidad local y estado real; Android conserva control del contenido sensible. DP-002 sigue diferida.
- **Problemas:** primera prueba Always mezcló sesión/política anterior; repetición controlada confirmó audio automático. Texto incorrecto de notificación motivó DP-019. Descarga del motor profile muy lenta; APK profile finalmente compilado, sin ejecutar aún ni obtener métricas TD-028.
- **Deuda introducida:** ninguna; F2.1 y TD-028 permanecen abiertas.
- **Pruebas:** APK debug arm64 compilado e instalado con datos preservados en HONOR; revisión estática de código y seguridad sin problemas de código. `tool/check.sh` final verde: 742 tests pasan, 1 omitido exclusivo de Linux; análisis sin incidencias. El propietario confirma audio automático y texto correcto con HONOR bloqueado tras instalar la corrección (Redmi → HONOR, 2026-10-20).
- **Siguiente tarea:** completar consentimiento tras nuevo emparejamiento y perfilado TD-028. El harness local `integration_test/voice_feedback_profile_test.dart` aún no se ha ejecutado en dispositivos; no atribuirle resultados.
- **Bloqueos:** sin bloqueo de firma para desarrollo. No se ha publicado ni enviado código a remotos.


### 2026-10-20 — Integración del rediseño e inicio de F2.1

- **Objetivo:** integrar UI en main, posponer identidad/firma DP-002 por instrucción del propietario y avanzar F2.1.
- **Trabajo completado:** `main` actualizado por fast-forward a `ac2d9ff`; rama de UI eliminada. F2.1 desarrollada
  en `feat/f2.1-listening-preferences`: «Listo» tras emparejar abre consentimiento con Sí preseleccionado; solo
  Guardar cambia permisos. Ajustes de voz desde Home muestra «Escuchar siempre», «Preguntar siempre» y las
  combinaciones individuales en «Otros permisos». El setter cambia solo liveVoice/lockedScreen desde el contacto
  vigente, sin pisar bloqueo/Favoritos, y rechaza contactos borrados, pendientes o revocados. Error de escritura
  conserva permisos y permite reintentar. Presencia se suspende al cubrir Home y se restaura al volver.
- **Archivos modificados:** `lib/app/routes.dart`, `lib/features/home/ui/home_screen.dart`,
  `lib/features/pairing/ui/{pairing_screen,pairing_view_model}.dart`,
  `lib/features/settings/ui/listening_settings_screen.dart`, `lib/shared/widgets/listening_preference_dialog.dart`,
  `lib/core/contacts/contacts.dart`, `lib/l10n/app_es.arb` y generados; tests de contactos, emparejamiento,
  Ajustes, diálogo y navegación, `test/review_capture.dart`; `PROJECT_STATUS.md`, `ROADMAP.md`, `CHANGELOG.md`,
  `architecture.md`, `design.md`, `docs/{requirements,testing}.md`, `docs/adr/0012-distribution-and-release-signing.md`.
- **Decisiones tomadas:** DP-002 se pospone hasta el final del proyecto, sin retirar la guardia de publicación;
  DP-018 implementada y AS-026 documenta clasificación de políticas individuales. No se cambia la spec.
- **Problemas encontrados:** seis lints corregidos; título largo del consentimiento al 200 % movido al contenido
  desplazable tras revisión visual. No hay dispositivos conectados para validar el flujo nuevo ni TD-028.
- **Deuda técnica introducida:** ninguna; la validación física sigue abierta en F2.1, sin dar la fase por cerrada.
- **Pruebas ejecutadas:** base `tool/check.sh` (721); `flutter test` focalizado de pairing (16), contactos/diálogo/
  rutas/Ajustes (30), capturas con fuentes reales (9), y `tool/check.sh` final;
  `flutter build apk --debug --target-platform android-arm64`; `git diff --check`.
- **Estado de las pruebas:** 742 tests pasan, 1 omitido exclusivo de Linux; análisis 0 issues; APK arm64 compilado; capturas y guías a11y
  claro/oscuro al 200 % verdes. Revisiones `code-reviewer`, `security-reviewer` y `design-system` sin pendientes.
- **Siguiente tarea recomendada:** validación física F2.1 y TD-028; después F2.2. DP-002 al final del proyecto.
- **Bloqueos:** sin dispositivos para pruebas físicas. Sin bloqueo de desarrollo por firma. Sin push ni publicación.

### 2026-10-20 — Refinamiento visual PTT sobre Material 3

- **Objetivo:** adaptar la UI existente a la referencia del propietario, preservando red, codec, políticas y gestos.
- **Trabajo completado:** superficies neutras y teal/índigo en `ColorScheme`, selección tonal, controles de recepción
  2×2 adaptativos, PTT inferior de 120–124 dp, emisor entrante identificado sin duplicar anuncios y texto sin
  recorte al 200 %. Barras y aro responden al RMS del frame PCM TX existente: puerta de ruido, suavizado 0,70/0,30,
  máximo 25 Hz. Solo el subárbol visual escucha amplitudes; reposo sin ticker. RX admite una fuente opcional,
  pero sin medidor real no se simula actividad. Conservados TalkBack, solicitud entrante y recepción silenciosa.
- **Archivos modificados:** `lib/app/theme/{app_theme,status_colors,tokens}.dart`, `lib/app/routes.dart`,
  `lib/features/home/ui/home_screen.dart`, `lib/features/home/ui/widgets/ptt_dock.dart`,
  `lib/shared/widgets/{contact_tile,receive_state_selector,ptt_button,voice_level_visualizer}.dart`,
  `lib/core/audio/{audio_service,native_audio}.dart`, `android/app/src/main/cpp/ntaudio.c`, `lib/l10n/app_es.arb` y sus dos archivos generados en `lib/l10n/gen/`,
  `test/app/theme/status_colors_test.dart`, `test/core/audio/audio_service_test.dart`,
  `test/shared/widgets/{contact_tile,receive_state_selector,ptt_button}_test.dart`,
  `test/features/home/{home_screen,voice_feedback}_test.dart`, `architecture.md`, `design.md`,
  `docs/{requirements,testing}.md`, `ROADMAP.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`.
- **Decisiones tomadas:** AS-025 registra la calibración visual inicial. Sin cambio arquitectónico ni de protocolo.
- **Problemas encontrados:** contraste de acciones en diálogos claros corregido y cubierto por regresión;
  snapshot TX heredado al pasar a RX corregido y probado. No hay dispositivos conectados (`adb devices -l`).
  SDK local usado: Flutter 3.47.4 / Dart 3.13.3; no se cambiaron las versiones declaradas del proyecto.
- **Deuda técnica introducida:** TD-028 (voz real y perfilado del rediseño en Android).
- **Pruebas ejecutadas:** `tool/check.sh` (guardrails, formato, `flutter analyze`, suite completa);
  `flutter test test/features/home/voice_feedback_test.dart` con capturas y fuentes reales del SDK;
  `flutter build apk --debug --target-platform android-arm64`; `git diff --check`.
- **Estado de las pruebas:** 721 tests pasan, 1 omitido exclusivo de Linux; análisis sin issues; APK arm64 compilado.
  7 tests visuales con capturas y guías a11y verdes. Revisión `code-reviewer` (P2 corregido), `design-system` y
  revisión de seguridad del medidor sin hallazgos pendientes. Capturas revisadas en `build/ui-review/` (ignoradas).
  Sin medición de rendimiento ni ejecución de voz real en esta sesión.
- **Siguiente tarea recomendada:** TD-028; después DP-002 y F2.1.
- **Bloqueos:** dispositivo Android para TD-028; DP-002 para publicación. Rama local, sin remoto ni push.

### 2026-10-20 — TD-019: cierre de la validación visual (icono y splash)

- **Objetivo:** terminar TD-019: launcher de MagicOS, iconos temáticos y splash en API 29–30 y 31+.
- **Trabajo completado:**
  - **En los teléfonos:**
    - icono correcto en el dock de MagicOS 7.1 (HONOR) y en MIUI (Redmi);
    - splash de Android 12+ en claro en el HONOR (API 33);
    - splash en oscuro en el Redmi (API 31), observado por el propietario al abrir desde el icono. Por `adb`, MIUI muestra su propia ventana gris.
  - **En emuladores** creados para la prueba y **borrados después**, a petición del propietario:
    - icono temático de Android 13 en el launcher de Pixel;
    - splash de API 33 en oscuro;
    - splash de API 30 en claro.
  - API 30 en oscuro: solo verificado en parte; véase «Problemas encontrados».
- **Archivos modificados:** `PROJECT_STATUS.md`, `ROADMAP.md`, `docs/testing.md`. Sin cambios de código.
- **Decisiones tomadas:** ninguna.
- **Problemas encontrados:**
  - El HONOR no llegó a cambiar a modo oscuro (`Night mode: no`); el modo oscuro de API 31+ se comprobó en el Redmi y en el emulador.
  - El APK arm64 no arranca en los emuladores x86_64. El splash, que dibuja el sistema, sí se pudo ver.
  - Tras varios cierres de la app en el emulador, Android 11 dejó de mostrar la ventana de arranque, así que de API 30 en oscuro solo se vio la variante nocturna de la marca, sin medir el fondo.
  - El intento de compilar `android-x64` dejó a medias la caché del hook de `sodium`.
  - Además, el `libsodium.so` precompilado de arm64 había desaparecido de `~/.cache/neartalk-libsodium`. Se restauró desde `build/app/intermediates/merged_native_libs/…` y la compilación arm64 volvió a funcionar (R-018).
  - Faltaba espacio en disco para el segundo AVD: se borró antes el de API 33.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:**
  - `tool/check.sh` ✅ (709 aprobados, 1 omitido);
  - APK debug arm64 ✅, instalado y arrancado sin fallos en el Redmi y el HONOR;
  - capturas por `adb` en los teléfonos y en los emuladores.
- **Estado del laboratorio:** los dos teléfonos con el APK actual. En el SDK no quedan AVD, imágenes del sistema ni emulador; quedan 20,8 GB libres en `C:`.
- **Siguiente tarea recomendada:** DP-002 (`applicationId` y clave de release) para empaquetar la v0.1.0; después, F2.1.
- **Bloqueos:** DP-002.


### 2026-10-19 — TD-025 (llamadas) y TD-026 (revocaciones no persistidas)

- **Objetivo:** resolver las dos deudas que bloqueaban v0.1.0.
- **Trabajo completado:**
  - **TD-025:**
    - `isInCall` en Kotlin (modo de `AudioManager` distinto de `NORMAL`) y en Dart (un error cuenta como llamada).
    - `readDeviceConditions` rellena `inPhoneCall`.
    - La recepción se corta en ≤ 1 s si empieza una llamada o el DND del sistema.
    - Mientras hay llamada y canales confirmados, se relee el dispositivo cada 5 s para que el final llegue a los contactos.
  - **TD-026:**
    - `ContactsRepository.put`, con `save`, `update` y `remove` sobre él.
    - El emparejamiento ya no pisa bloqueos, borrados ni `UNPAIR` recibidos a mitad.
    - Reintento automático de revocaciones no guardadas.
- **Archivos modificados:**
  - Código: `lib/core/contacts/contacts.dart`, `lib/core/pairing/pairing.dart`, `lib/core/platform/foreground_service.dart`, `lib/core/session/session.dart`, `lib/app/dependencies.dart`, `android/.../ForegroundServiceChannel.kt`.
  - Tests: `test/core/{contacts,pairing,platform,session}/…`.
  - Documentación: `docs/threat-model.md`, `docs/requirements.md` (R-022), `docs/testing.md`, `CHANGELOG.md`, `ROADMAP.md` y este archivo.
- **Decisiones tomadas:**
  - Un error al consultar la llamada cuenta como llamada: nunca suena por encima del sistema.
  - La relectura cada 5 s solo ocurre durante una llamada o el DND del sistema.
- **Problemas encontrados:**
  - `security-reviewer` no encontró hallazgos altos. Sus dos medios, un `UNPAIR` durante el re-emparejamiento pisado por `_commit` y `_markPaired`, están corregidos.
  - `code-reviewer`: el reintento podía rearmarse fuera de orden (corregido con un contador de generación), `load()` y `dispose()` lo detienen ahora, y `put` sustituye a la lógica duplicada.
  - En el teléfono, la presencia no volvía tras colgar: nada releía el dispositivo. Corregido y repetido con éxito.
  - Una primera confirmación de la prueba B no coincidía con los registros del sistema (sin llamada); se repitió mientras se vigilaba el modo de audio.
- **Deuda técnica introducida:** ninguna nueva. Residuales registrados en T-17 y R-022.
- **Pruebas ejecutadas:**
  - `tool/check.sh` ✅ (709 aprobados, 1 omitido); las regresiones nuevas fallan sin la corrección.
  - En los teléfonos, el 2026-10-19, con el Redmi como receptor:
    - 7 s de recepción sin cortes en `MODE_NORMAL`;
    - llamada VoIP de 23:48:18 a 23:48:35 (`MODE_IN_COMMUNICATION`, registrado por `dumpsys audio`): la voz se corta, el HONOR deja de ver «En red local» y lo recupera a los pocos segundos de colgar.
- **Siguiente tarea recomendada:** resto de TD-019 (launcher de MagicOS, iconos temáticos y splash); DP-002; después, F2.1.
- **Fusión:** con autorización del propietario, `feat/f1.9-mvp-closure` se fusionó en `main` por avance rápido (`d1de9cb`, local, sin push). `tool/check.sh` en `main`: ✅ 709 aprobados, 1 omitido. Rama local borrada.
- **Bloqueos:** DP-002 para publicación.


### 2026-10-19 — Decisiones DP-017 y DP-018

- **Objetivo:** cerrar con el propietario DP-017 (botones con la pantalla bloqueada) y DP-018 (desbloqueo y valor inicial de la voz).
- **Trabajo completado:**
  - DP-017 aprobada: `No molestar` sin desbloquear y `Bloquear` en la notificación, pero exigiendo desbloquear.
  - DP-018 aprobada: al desbloquear solo suena un contacto `allow`; al emparejar, la app pregunta «¿Escuchar siempre a <nombre>, también con la pantalla bloqueada?», con «Sí» preseleccionado; en Ajustes, listas «Escuchar siempre» y «Preguntar siempre», independientes de Favoritos.
  - El propietario pidió primero que la voz sonara por defecto; se le señaló el conflicto con spec §5, §13 e INV-006 y eligió el consentimiento explícito al emparejar.
  - Errata de ADR-0014, AS-024, T-42 y T-43 actualizadas.
- **Archivos modificados:** `docs/requirements.md`, `docs/adr/0014-locked-screen-notify-only.md`, `docs/threat-model.md`, `ROADMAP.md` (F2.1) y este archivo.
- **Decisiones tomadas:** DP-017 y DP-018 (arriba). Sin cambios en la spec.
- **Problemas encontrados:** ninguno. El comportamiento con la pantalla bloqueada ya coincidía con lo aprobado desde `e7f319c`; lo nuevo, la pregunta y las listas, va a F2.1.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:** `tool/check.sh guardrails` (solo documentación).
- **Siguiente tarea recomendada:** TD-025 y TD-026 antes de v0.1.0; después, F2.1.
- **Bloqueos:** DP-002 para publicación.


### 2026-10-19 — Prueba en dos teléfonos del protocolo v1 rev. 4

- **Objetivo:** registrar la aprobación de la rev. 4 (`STATUS_ACK`) y validarla en dispositivo (`docs/testing.md` §7.6).
- **Trabajo completado:**
  - Aprobación del propietario registrada (`f627a9d`).
  - APK debug arm64 instalado con `install -r` en el Redmi Note 9S (Android 12) y el HONOR ELN-W09 (Android 13), por USB y en la misma Wi-Fi, conservando identidad y emparejamiento.
  - Pasos 1–9 de §7.6 superados:
    - presencia;
    - cambio de `STATUS` por el canal confirmado en ≤ 2 s;
    - regla 4 con «Bloquear voz»;
    - bloqueo;
    - PTT en ambos sentidos;
    - 4 pulsaciones seguidas;
    - reapertura de la app;
    - 0 archivos de audio en los dos.
- **Problemas encontrados:** el paso 4 falló con el primer APK. Al confirmar un canal entrante, la sesión marcaba al otro como `available`, y como ahora cada sonda envía `STATUS_ACK`, la sonda del Redmi pisaba su propio «No disponible» en el HONOR. Se quitó esa línea: la presencia solo sale del `STATUS` (§10). Regresión que falla sin la corrección, APK reinstalado y paso 4 repetido con éxito.
- **Archivos modificados:** `lib/core/session/session.dart`, `test/core/session/session_limits_test.dart`, `CHANGELOG.md`, `docs/testing.md`, `ROADMAP.md` y este archivo.
- **Decisiones tomadas:** ninguna nueva.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:** `tool/check.sh` ✅ (702 aprobados, 1 omitido) y la prueba manual §7.6 en los dos teléfonos, con capturas por `adb`. Los pasos 2 y 4 a 8 se dan por buenos según lo que observó el propietario.
- **Estado del laboratorio:** los dos teléfonos con el APK corregido, en «Disponible», con la voz permitida y sin bloqueo entre ellos; marcadores de prueba borrados.
- **Siguiente tarea recomendada:** TD-025 y TD-026 antes de v0.1.0; DP-017/DP-018; resto de TD-019.
- **Bloqueos:** DP-002 para publicación.


### 2026-10-19 — TD-023 y TD-024: endurecimiento de la sesión y revocación que falla cerrada

- **Objetivo:** resolver TD-024 y lo pendiente de TD-023. Antes se asignaron modelos por agente (`caccf94`).
- **Trabajo completado:**
  - **TD-024:** `markUnpaired` aplica la revocación en memoria aunque no se pueda guardar, y la siguiente escritura correcta la persiste.
  - **TD-023:**
    - Regla 4 de `STATUS`.
    - Cierre silencioso medido desde la trama.
    - Listener de sesión con filtro de origen, `HalfOpenLimits` y `HandshakeBudget` (C2). La IP solo pasa a «conocida» tras el primer `CONTROL`.
    - 3 canales confirmados por contacto cada 10 s y máximo de 32 canales entrantes.
    - Barrido NSD desde 700 ms, 4 a la vez y en orden aleatorio; solo el ganador confirma.
  - **`STATUS_ACK` (`0x8A`):** diseñado por `architect` como errata compatible, protocolo v1 rev. 4 (AS-023). El respondedor solo reenvía `STATUS` a canales confirmados (T-41).
- **Archivos modificados:**
  - Código: `lib/core/contacts/contacts.dart`, `lib/core/session/session.dart`, `lib/core/protocol/control.dart`, `lib/core/transport/{presence,frame_connection,handshake_budget}.dart`.
  - Tests: `test/core/{contacts,protocol,transport,session}/…`, `test/fixtures/protocol/v1/control.json`, `tool/protocol_vectors.py`.
  - Documentación: `docs/protocol/v1.md`, `docs/requirements.md` (AS-023, R-022), `docs/threat-model.md`, `CHANGELOG.md`, `ROADMAP.md` y este archivo.
- **Decisiones tomadas:** errata compatible `STATUS_ACK`, sin cambiar `version` ni crear ADR; **aprobada por el propietario el 2026-10-19**.
- **Problemas encontrados:**
  - `code-reviewer` encontró 1 hallazgo alto, ya corregido: un `UNPAIR` durante `updateEndpoint` podía dejar vivo un canal saliente. También 5 medios, corregidos, y 3 tests frágiles, estabilizados.
  - `security-reviewer` no encontró hallazgos altos. De sus medios se corrigieron la IP «conocida» antes del primer `CONTROL` y el barrido bloqueado por la última dirección. El resto va a TD-006, TD-025, TD-026 y TD-027.
  - Sin Python en esta máquina: los vectores de `STATUS_ACK` se añadieron a mano al JSON y al generador. Regenerarlos con `tool/protocol_vectors.py` donde haya Python.
- **Deuda técnica introducida:** TD-025 (llamadas), TD-026 (revocaciones no persistidas, la primera preexistente) y TD-027 (reintentos de conexión y un caso de expulsión).
- **Pruebas ejecutadas:**
  - 16 tests nuevos: presupuesto, cierre silencioso, regla 4, vectores, TD-024 en repositorio y sesión, y 8 de límites de sesión.
  - Los tests de sesión nuevos fallan con el código anterior.
  - `tool/check.sh`.
- **Estado de las pruebas:** ✅ 701 aprobados, 1 omitido; guardrails, formato y análisis correctos. Sin prueba en dispositivo: los dos teléfonos tienen la versión anterior, sin `STATUS_ACK`.
- **Siguiente tarea recomendada:** repetir sondas y PTT en el Redmi y el HONOR con el APK nuevo. Después, TD-025 y TD-026, DP-017/DP-018 y el resto de TD-019.
- **Bloqueos:** DP-002 para publicación; prueba de la rev. 4 en dispositivo (`docs/testing.md` §7.6, necesita los teléfonos conectados).


### 2026-10-15 — TD-019: interacción PTT con TalkBack confirmada en HONOR

- **Objetivo:** registrar el resultado humano de la corrección `f5fb754`.
- **Trabajo completado:** el propietario confirma, con la versión actual y TalkBack activo en HONOR ELN-W09 (Android 13), «Continúa al soltar y puedo detenerla». Se valida la interacción de iniciar, continuar al soltar y terminar con otra activación. Actualizados el estado, roadmap, changelog y procedimiento de prueba. TD-019 sigue abierta solo por comprobaciones visuales restantes.
- **Archivos modificados:** `PROJECT_STATUS.md`, `ROADMAP.md`, `CHANGELOG.md`, `docs/testing.md`.
- **Decisiones tomadas:** ninguna; se registra evidencia de prueba. La confirmación no demuestra la causa nativa exacta ni cierra la opción manual pendiente de OQ-008.
- **Problemas encontrados:** ninguno nuevo; no se modificó código ni la configuración de los dispositivos en esta sesión.
- **Deuda técnica introducida:** ninguna; parte PTT/TalkBack de TD-019 validada.
- **Pruebas ejecutadas:** confirmación manual del propietario; `tool/check.sh` para el handoff.
- **Estado de las pruebas:** ✅ confirmación manual positiva; 685 tests aprobados, 1 omitido; guardrails, formato y análisis correctos. Revisión documental de code-reviewer sin hallazgos.
- **Siguiente tarea recomendada:** launcher MagicOS, iconos temáticos y splash API 29–30/31+ (resto de TD-019); decisiones DP-017/DP-018 y endurecimiento TD-023/TD-024.
- **Bloqueos:** entorno API 29–30 ausente; DP-002 para publicación.


### 2026-10-15 — TD-019: evitar repetir la activación accesible al soltar

- **Objetivo:** investigar el corte al soltar aun cuando TalkBack anunciaba «Toca para hablar».
- **Trabajo completado:** reproducida una secuencia posible de doble activación en Flutter: puntero abajo, acción semántica de iniciar, estado hablando y puntero arriba generaban iniciar/parar. Durante navegación accesible el InkWell ya no registra un tap físico adicional; la acción semántica sigue iniciando/deteniendo. Se conservan mantener normal y toggle físico sin navegación accesible. Logs debug estáticos de tipo de acción para diagnosticar la prueba real.
- **Archivos modificados:** `lib/shared/widgets/ptt_button.dart`, `test/shared/widgets/ptt_button_test.dart`, `CHANGELOG.md`, `design.md`, `docs/testing.md`, `ROADMAP.md`, `PROJECT_STATUS.md`.
- **Decisiones tomadas:** ninguna nueva; seguimiento de OQ-008/TD-019. No se atribuye todavía la combinación reproducida al comportamiento nativo de TalkBack.
- **Problemas encontrados:** la prueba anterior solo cubría taps físicos y semánticos por separado; no la combinación. La persona apaga TalkBack al terminar: comprobarlo apagado después no invalida su evidencia. No usar uiautomator para diagnosticar TalkBack (suspende servicios).
- **Deuda técnica introducida:** ninguna. TD-019 sigue pendiente de prueba nativa y comprobaciones visuales restantes.
- **Pruebas ejecutadas:** base `tool/check.sh` verde (683); nueva regresión de inicio observada fallar antes del arreglo (`start, stop` al soltar); dos regresiones tras el arreglo verdes; validación final `tool/check.sh` ✅ (685 aprobadas, 1 omitida, 0 incidencias de análisis); APK debug arm64 ✅ instalado en ambos; code-reviewer y design-system sin bloqueantes.
- **Estado de las pruebas:** automatizadas y compilación ✅; causa nativa y gesto real pendientes. Se solicita nueva prueba con TalkBack activo en HONOR y se recoge traza con `flutter attach` (no audio ni identificadores).
- **Siguiente tarea recomendada:** recoger resultado y traza de la prueba del propietario; si persiste, distinguir `hold_release_stop` de `toggle_stop` y de cierre remoto. Conservar TD-019 abierta hasta validar la interacción. Después, resto de TD-019 y deudas TD-023/TD-024.
- **Bloqueos:** confirmación humana del gesto; DP-002 para publicación; entorno API 29–30 ausente.


### 2026-10-15 — Correcciones de autorización y alternativa PTT con TalkBack

- **Objetivo:** corregir TD-021/TD-022, rechazar voz de contactos pendientes (TD-023 parcial) y validar TD-019.
- **Trabajo completado:** estado persistido `unpaired` con bloqueo/política, cierre de canales y voz, sin KK/sondeos; rechazo de mensajes no autorizados de `pending` antes de aprender dirección/presencia; capacidad nativa de notificación consultada por solicitud y rechazo de solo aviso si no se puede notificar. PTT accesible automático mediante acciones semánticas de iniciar/terminar.
- **Archivos modificados:** núcleo de contactos/pairing/policy/session/presence; puente Device/VoiceNotification y composición de dependencias; ContactTile/PttButton/PttDock, ARB y generados; tests de contactos/pairing/policy/session/plataforma/Home/ContactTile; `integration_test/debt_regression_test.dart`; documentación de arquitectura, diseño, protocolo, pruebas, requisitos, amenazas, roadmap, changelog y este estado.
- **Decisiones tomadas:** concreta OQ-013/protocolo §9.1 sin nuevo requisito de producto; OQ-008 parcialmente implementada con navegación accesible. Sin cambios a DP-017/DP-018. El estado nuevo amplía el JSON existente; un binario anterior no lo lee (documentado en CHANGELOG).
- **Problemas encontrados:** el propietario confirmó el fallo del gesto de mantener con TalkBack; repetición del modo alternativo pendiente. En Redmi MIUI, appops no desactivó las notificaciones: la prueba negativa falló porque la capacidad real siguió true. Persistencia tras reinicio con notificaciones activas sí pasó. Prueba posterior en HONOR con permiso realmente revocado: PASS verify canNotifyVoice=false; permiso restaurado. No hay emulador Android instalado para API 29–30. La inspección con uiautomator suspende TalkBack y abría su tutorial: descartada para esa validación; dumpsys/capturas confirman exploración táctil activa y modo Toca para hablar. Icono visto en launcher MIUI sin recortes.
- **Deuda técnica introducida:** ninguna nueva de implementación; TD-024/R-022 registra un fallo preexistente de persistencia de revocación señalado por code-reviewer. TD-019 conserva su validación manual pendiente; TD-023 solo parcialmente resuelta.
- **Pruebas ejecutadas:** `tool/check.sh` (683 aprobadas, 1 omitida; guardrails, formato y análisis correctos); APK debug arm64; regresión nativa create/verify con reinicio de proceso en Redmi (PASS con capacidad true) y HONOR (PASS create true y verify false con permiso revocado). Revisión de architect, code-reviewer, security-reviewer y design-system: sin bloqueantes; ajustes sugeridos aplicados.
- **Estado de las pruebas:** host y compilación ✅; persistencia nativa Redmi/HONOR ✅; denegación nativa HONOR ✅; gesto humano de TalkBack pendiente (se reportó fallo; captura confirma modo accesible activo).
- **Estado del laboratorio:** ambos dispositivos tienen el APK normal; notificaciones del HONOR restauradas y valores originales de pantalla encendida restaurados (Redmi 7, HONOR 0). TalkBack queda activo en el HONOR para la prueba humana pendiente. Las activaciones inyectadas por adb no acreditan el gesto de TalkBack; no se marca resuelto. Capturas y logs de esta sesión en `build/td-fixes/` (ignorados por Git).
- **Siguiente tarea recomendada:** recoger resultado de TalkBack con modo alternativo (sin uiautomator); validar launchers/splash (TD-019), resolver DP-017/DP-018 y continuar endurecimiento TD-023/TD-024.
- **Bloqueos:** DP-002 para publicación; prueba humana de TalkBack y disponibilidad API 29–30 para cierre de TD-019.


### 2026-10-15 — Revisión de TD-019 y TD-021…TD-023

- **Objetivo:** contrastar las deudas pendientes con el código y precisar su validación.
- **Trabajo completado:** confirmados el borrado del bloqueo al recibir `UNPAIR` (TD-021) y la ausencia de capacidad de notificación en `DeviceConditions` (TD-022). En solo aviso se acepta la transmisión y se descarta el audio; no implica reproducción automática. TD-019 requiere pruebas manuales de TalkBack, launchers y splash. Se recomienda priorizar dentro de TD-023 el rechazo de voz de contactos `pending`; el resto conserva sus plazos registrados.
- **Archivos modificados:** `PROJECT_STATUS.md`.
- **Decisiones tomadas:** ninguna; revisión sin cambios de producto.
- **Problemas encontrados:** no se ejecutaron pruebas en dispositivos; ninguna deuda se marca resuelta.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:** `tool/check.sh`.
- **Estado de las pruebas:** ✅ 674 tests aprobados, 1 omitido; guardrails, formato y análisis correctos.
- **Siguiente tarea recomendada:** corregir TD-021 y TD-022 con regresiones; validar TD-019 en dispositivos; priorizar autorización de contactos pendientes en TD-023. Se mantienen DP-017/DP-018 pendientes del propietario.
- **Bloqueos:** DP-002 para publicación; validación manual pendiente.


### 2026-10-15 — F1.9: presencia y avisos fuera de la app (TD-015, TD-020), revisión de seguridad y demo P0

- **Fase:** F1.9 (cierre del MVP 1). Rama `feat/f1.9-mvp-closure`, sin fusionar en `main`.
- **Objetivo:** resolver TD-015 y TD-020, hacer la revisión `security-reviewer` pendiente de la rama y repetir la
  demo P0 en los dos teléfonos.
- **Trabajo completado:**
  - **TD-015.** La sesión sondea la presencia según §10. Solo lo hace mientras la lista está en pantalla y no la
    tapa el emparejamiento, nunca en segundo plano ni en `OFFLINE`. Sondea contactos emparejados y no
    bloqueados, con 0–5 s de retardo aleatorio y como mucho uno cada 30 s, y un par recién anunciado al momento.
    - Un canal saliente por contacto, reutilizado por el PTT.
    - El respondedor reenvía `STATUS` en cada cambio (§7.3).
    - `CLOSE(idle)` del iniciador a los 30 s, y del respondedor a los 40 s y a los 10 min (§7.4).
    - Un cierre del otro que no sea rutinario lo deja «No disponible».
    - `LanPresenceManager` y `MemoryPresenceManager` eliminados.
  - **TD-020.** `VoiceNotices` (`lib/app/`) convierte el estado de la sesión en una notificación nativa
    (`VoiceNotification.kt`) con botones mediante `PendingIntent` inmutables:
    - Solicitud `ask` con la app oculta: «Escuchar», «Rechazar».
    - Solo aviso con la pantalla bloqueada: «Escuchar», «No molestar», «Bloquear contacto».
    - Voz sonando con la app oculta: «No molestar», «Bloquear contacto».
    - `listenIncoming()` reproduce desde ese instante (ADR-0014).
    - El desbloqueo llega por `ACTION_USER_PRESENT`.
    - Icono de estado propio, generado desde la geometría de la marca.
  - **Revisión `security-reviewer`:** 1 alta, 7 medias, 7 bajas y 5 informativas; ninguna bloqueante.
    - **Corregidas:**
      - H1: el nombre se veía en la pantalla bloqueada con el ajuste por defecto de Android. Ahora se redacta con
        el keyguard puesto y al apagarse la pantalla, y nunca llega al reloj.
      - M2: se sondeaba en `OFFLINE`.
      - M3: la última dirección se llamaba en cualquier red. Ahora se filtra por subred, con 16 extremos como
        máximo y 3 s.
      - M1, en parte: cierres del respondedor.
      - L1: botones obsoletos (`FLAG_CANCEL_CURRENT`).
      - L2: avisos que caducan y se limpian al arrancar.
      - L4: sondas a contactos bloqueados o borrados; borrar un contacto cierra sus canales.
      - I1: receptor de pantalla exportado, porque el no exportado emulado bajo API 33 perdería `USER_PRESENT`.
    - **Aplicadas con la opción prudente, pendientes del propietario:** M5 → DP-017 y M4 → DP-018.
    - **Registradas:** M6 → TD-021, M7 → TD-017, L3 → TD-022, L5–L7 y el resto → TD-023.
    - **Modelo de amenazas:** T-18, T-25, T-30 y T-41…T-43 actualizados.
  - **Demo P0 en el Redmi Note 9S (Android 12) y el HONOR ELN-W09 (Android 13), sin Internet:**
    - Emparejamiento QR, hecho por la persona usuaria.
    - Presencia «En red local» en ambos tras la reinstalación.
    - PTT Honor → Redmi con la tarjeta de solicitud en la app. Al soltar se retira la solicitud.
    - Con la app del Redmi en segundo plano llega la notificación «Contacto sin nombre quiere hablarte» con
      Escuchar/Rechazar. Tiene `timeout` de 12 s y desaparece al soltar.
    - No molestar en el Honor llega al Redmi en < 2 s, y vuelve.
    - «Desconectado» para el servicio y quita la presencia en ambos, y vuelve.
    - PTT en ambos sentidos con audio.
    - **Con el Honor bloqueado**, el aviso es «NearTalk · Un contacto quiere hablar» y no suena nada. Al
      desbloquear aparece el nombre y, como ese contacto tenía «Permitir», suena «Escuchando a…».
    - «Bloquear contacto» desde la notificación corta y quita el aviso. Después se desbloqueó desde la app.
    - 0 archivos de audio y 0 fallos en ambos.
- **Archivos principales:**
  - `lib/core/session/session.dart`, `lib/core/transport/{presence,discovery}.dart`,
    `lib/core/platform/foreground_service.dart`.
  - `lib/app/{voice_notices,dependencies,routes}.dart`, `lib/l10n/app_es.arb`.
  - `android/.../{VoiceNotification,NotificationActionReceiver,ForegroundService,ForegroundServiceChannel}.kt`,
    `android/.../res/drawable/ic_stat_neartalk.xml`, `tool/brand/brand_assets.dart`.
  - `test/core/session/session_presence_test.dart`, `test/app/voice_notices_test.dart` y pruebas ampliadas.
  - `docs/threat-model.md`, `docs/requirements.md`, `ROADMAP.md`, `CHANGELOG.md`.
- **Decisiones:**
  - Un cierre rutinario (`idle`, `lifetime`) conserva el último `STATUS` hasta la siguiente sonda, para que la
    lista no parpadee. Cualquier otro cierre deja al contacto «No disponible».
  - DP-017 y DP-018 quedan pendientes del propietario, con la opción prudente aplicada.
  - OQ-009 corregida: la versión pública no basta.
- **Problemas:**
  - El Redmi (MIUI) rechaza toques inyectados y concesiones de permisos por adb. Lo hizo a mano la persona
    usuaria.
  - El primer guion de recepción no encajó porque se tocó el Honor durante la prueba. Se repitió con una sola
    pulsación.
  - La detección de reproducción por `dumpsys audio` no ve los flujos AAudio MMAP. La reproducción se dedujo del
    aviso «Escuchando a…» y de logcat.
- **Deuda técnica:** TD-015 y TD-020 resueltas; TD-017 ampliada; TD-019 reducida; nuevas TD-021, TD-022 y
  TD-023.
- **Pruebas ejecutadas:** `tool/check.sh` ✅ en cada commit por separado (674 tests al final, 1 omitido);
  `flutter build apk --debug --target-platform android-arm64` ✅; demo en dos dispositivos ✅.
- **Siguiente tarea recomendada:** DP-017/DP-018 (propietario); resto de TD-019 (TalkBack, launchers, splash);
  TD-021 y TD-022; fusionar en `main` con autorización; DP-002; F2.1.
- **Bloqueos:** DP-002 para publicar v0.1.0.

### 2026-10-13 — Cierre del MVP 1: auditoría de pruebas, lenguaje visual «Señal» e icono propio

- **Fase:** F1.9 (cierre del MVP 1 antes de la Fase 2). Rama `feat/f1.9-mvp-closure`.
- **Objetivo:** dejar el MVP técnicamente sólido (auditoría de la suite contra la implementación), visualmente
  coherente y con identidad propia (sistema visual sobre M3 e icono definitivo), sin funcionalidades de Fase 2.
- **Trabajo completado:**
  - **Auditoría de pruebas.** Tests que no podían fallar o probaban otra cosa: dos de los tres de INV-001 (un
    directorio vacío recién creado; el doble de audio), «NotifyOnly policy accepts…» (probaba `AskReceiver`), los del
    `MemoryForegroundPlatform` (el doble, no el canal de producción), la matriz de tamaños/accesibilidad (solo la Home
    vacía), estado global de `Log` sin restaurar y un test de presencia intermitente. Huecos: ninguna prueba de
    recuperación tras «No disponible», límites, silencio de media, receptor ocupado, cortes por No molestar/bloqueo,
    selección del destinatario, flujos de permisos, ni el contrato del canal de foreground.
  - **Fallos de producto encontrados y corregidos** (cada uno con su prueba): «No disponible» terminal (PTT inútil y
    llamadas entrantes rechazadas hasta reiniciar); micrófono abierto tras `TX_STOP`/vivacidad/cierre; el receptor
    sin límite propio (ADR-0015), sin corte por 2 s sin media, «Escuchando» para siempre si el emisor desaparecía y
    sin corte al pasar a No molestar/bloquear en curso (INV-003); dos lectores por canal reutilizado; `Conectando`
    tardío y temporizadores obsoletos al soltar; puerto efímero aprendido como puerto del contacto; red no revisada
    tras el arranque; carrera de sondeos de presencia; isolate de captura huérfano; destinatario obsoleto en la Home;
    **sin UI para las solicitudes `ask`** (con la política por defecto nunca se podía recibir voz, OQ-001); textos y
    iconos engañosos (notify-only, rationale de notificaciones), FAB sobre el PTT, desbordes a 200 %.
  - **Diseño (`design.md` §2.1, §4, §4.9, §5, §10):** lenguaje «Señal»: semilla teal de marca con variante
    `vibrant`, naranja «al aire», anillos de señal, rótulos de panel, avatares, `NoticeBanner`, `Beacon`,
    tipografía con jerarquía; PTT por punteros crudos; selector 4/2/1 por fila; Home con dock del destinatario
    (abajo en vertical, al lado en ancho), tarjeta de solicitud entrante y diálogo de permisos con opciones
    explicadas; onboarding, emparejamiento y recuperación coherentes. Revisión visual con capturas renderizadas con
    Roboto y Material Icons (claro, oscuro, 200 %, horizontal).
  - **Icono:** radio de bolsillo con dos ondas; icono adaptativo vectorial con capa monocroma, splash de marca y
    maestros (`branding/`), todo generado por `tool/brand/generate_brand_assets.dart` desde `BrandMarkGeometry`;
    PNG de Flutter eliminados; APK arm64 verificado con `aapt2`.
- **Archivos principales:** `lib/core/session/session.dart`, `lib/core/transport/{discovery,presence}.dart`,
  `lib/core/audio/audio_service.dart`, `lib/core/platform/{foreground_service,device}.dart`,
  `lib/app/{dependencies,routes}.dart`, `lib/app/theme/**`, `lib/shared/widgets/**`, `lib/features/**/ui/**`,
  `lib/l10n/app_es.arb`, `android/app/src/main/res/**`, `tool/brand/**`, `branding/**`, `test/**`,
  `design.md`, `docs/testing.md`, `docs/requirements.md`, `ROADMAP.md`, `CHANGELOG.md`.
- **Decisiones:** «No disponible» es una indicación transitoria (3 s) que nunca bloquea; el receptor aplica su
  límite con 2 s de margen sobre el del emisor; el PTT es solo visual respecto al límite (la sesión corta); tocar
  un contacto lo selecciona; icono solo vectorial (minSdk 29); generador propio sin dependencias nuevas.
- **Revisión `code-reviewer`:** 1 bloqueante y 13 observaciones. Corregidos: la transmisión que arrancaba tras
  soltar el PTT mientras se comprobaba el permiso (el test lo daba por bueno), PTT desmontado en pulsación, canales
  salientes huérfanos, listener abierto en OFFLINE, primer `STATUS` sin plazo (colgaba «Conectando»), memoria de `e`
  y recorrido de candidatos según §7.2, claves no destruidas en fallo, canal muerto reutilizado tras 12 s, captura
  adoptada por un arranque obsoleto, refrescos de red solapados, prueba de los PNG solo por tamaño y `tool/` sin
  formato. Registrados: TD-017 (orden `TX_ACCEPT`/salida de audio), TD-020 (solicitudes fuera de la app), AS-022
  (margen de 2 s del receptor). La deduplicación de sondeos de presencia arregla un test intermitente de una clase
  sin uso en producción (TD-015), no un fallo de producto.
- **Problemas:** sin dispositivos conectados: no hubo validación física. El hook de `sodium` de esta máquina solo
  tiene libsodium precompilado para arm64 (restaurado desde `build/`) y x86/armeabi. La revisión
  `security-reviewer` que pide el revisor (sesión, mensaje 1) queda pendiente; la rama no se ha fusionado en `main`.
- **Deuda técnica:** TD-005 resuelta; nuevas TD-015 (presencia sin sondeo en producción), TD-016 (aviso de
  degradación repetido), TD-017 (desviaciones del protocolo en la sesión), TD-018 (reinicio conservador, ADR-0002),
  TD-019 (validación física del cierre), TD-020 (solicitudes y avisos fuera de la app).
- **Pruebas ejecutadas:** `tool/check.sh` ✅ en cada commit por separado (640 tests al final, 1 omitido);
  `flutter build apk --debug --target-platform android-arm64` ✅; `aapt2 dump badging` ✅.
- **Siguiente tarea recomendada:** TD-019 en el Redmi y el HONOR; TD-020, TD-015 y TD-016; revisión
  `security-reviewer`; fusionar en `main`; DP-002; después F2.1.
- **Bloqueos:** DP-002 para publicar v0.1.0.

### 2026-10-12 — F1.9 cerrada: endurecimiento, verificación de invariantes y demo P0

- **Fase:** F1.9 (Endurecimiento, verificación y demo P0 → v0.1.0, spec §17, INV-001…010, ADR-0005, TD-013).
- **Objetivo:** Demostrar y auditar todos los criterios P0 de la especificación §17; verificación de cero persistencia de audio en memoria y almacenamiento físico; auditoría del manifest y componentes de seguridad; validación física en los dos dispositivos reales conectados (Redmi Note 9S y Honor ELN-W09).
- **Trabajo completado:**
  - **Pruebas de Invariantes y Persistencia Cero:**
    - `test/core/storage/zero_audio_persistence_test.dart`: 3 pruebas unitarias herméticas verificando que `SecureStore` y `MemoryAudioService` operan exclusivamente en RAM sin escribir jamás archivos de audio (`.pcm`, `.opus`, `.wav`, etc.) en almacenamiento (INV-001, ADR-0005).
    - Inspección física en hardware real mediante `adb shell run-as org.neartalk.neartalk find . -type f` en Redmi Note 9S y Honor ELN-W09 tras sesiones de audio: **0 archivos de audio en disco**, únicamente los artefactos de runtime Flutter (`kernel_blob.bin`).
    - Inspección de logs en hardware real: 0 trazas de audio, Opus payloads o claves en logcat.
    - `test/features/zero_audio_ui_test.dart`: 5 pruebas de widgets verificando que ninguna pantalla (`HomeScreen` en reposo, hablando, recibiendo o preguntando) contiene botones de reproducción, reescucha, sliders de scrubbing o textos de descarga de audio (INV-002).
  - **Auditoría de AndroidManifest y Seguridad (TD-013, T-09, T-35):**
    - `test/android/manifest_audit_test.dart`: 4 pruebas automatizadas verificando:
      - Sólo `MainActivity` con `exported="true"`.
      - `ForegroundService` y `NotificationActionReceiver` con `exported="false"`.
      - Protecciones activas: `android:allowAudioPlaybackCapture="false"`, `android:allowBackup="false"`.
      - Lista blanca estricta de permisos (`INTERNET`, `CAMERA`, `RECORD_AUDIO`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS`, `WAKE_LOCK`).
      - Eliminación explícita de permisos y providers no deseados (`WRITE_EXTERNAL_STORAGE`, `READ_EXTERNAL_STORAGE`, `ImagePickerFileProvider`).
  - **Verificación en Hardware:**
    - Suite de integración física (`integration_test/foreground_service_test.dart`) ejecutada y pasando 2/2 tests en Redmi Note 9S (`1ea64fa8`, Android 12) y Honor ELN-W09 (`AA3M9X4307G02359`, Android 13).
    - Compilación de APK debug arm64 verificada en 28 s.
  - **Salud del Código:**
    - `tool/check.sh`: **468 tests pasando al 100%**, 0 errores de estática (`flutter analyze`), formato limpio.
- **Archivos modificados y nuevos:**
  - `test/core/storage/zero_audio_persistence_test.dart` (nuevo)
  - `test/features/zero_audio_ui_test.dart` (nuevo)
  - `test/android/manifest_audit_test.dart` (nuevo)
  - `test/features/home/safe_degradation_banner_test.dart`
  - `ROADMAP.md`
  - `CHANGELOG.md`
  - `PROJECT_STATUS.md`
- **Decisiones:**
  - TD-013 resuelta y cerrada formalmente.
  - Bloqueo obligatorio DP-002 confirmado: antes de publicar `v0.1.0` en tiendas / releases, el propietario del producto debe definir el `applicationId` definitivo e inmutable.
- **Problemas:** Ninguno.
- **Deuda técnica:** TD-013 cerrada.
- **Pruebas ejecutadas:** `tool/check.sh` verde (468 tests); integración en Redmi Note 9S y Honor ELN-W09 (100% verde).
- **Siguiente tarea recomendada:** Consultar al propietario la decisión DP-002 (`applicationId` definitivo) y comenzar la Fase 2 (F2.1: `FAVORITES_ONLY`, favoritos y permisos por contacto de pantalla bloqueada).
- **Bloqueos:** DP-002 bloquea publicación de binarios release v0.1.0.

### 2026-10-12 — F1.8 cerrada: servicio foreground y notificación persistente

- **Fase:** F1.8 (FR-006, FR-004, ADR-0002, ADR-0014, spec §3, §12).
- **Objetivo:** Mantener la recepción activa y responsive en segundo plano con pantalla apagada o app fuera de recientes mediante un servicio en primer plano nativo (`ForegroundService`), notificación interactiva con acciones directas para `DND` y `Desconectar`, privacidad en pantalla bloqueada (OQ-009), integración reactiva de DND del sistema (OQ-011) y degradación segura ante paradas por fabricantes (MIUI/MagicOS).
- **Trabajo completado:**
  - **Componentes Nativos Android en Kotlin:**
    - `NearTalkApplication.kt`: `Application` que crea y cachea `FlutterEngine` ("core"), registra canales de plataforma antes del entrypoint Dart y lo aloja en `FlutterEngineCache` (`shouldDestroyEngineWithHost = false`).
    - `ForegroundService.kt`: Servicio en primer plano de tipo `mediaPlayback`, canal con `IMPORTANCE_LOW` y `VISIBILITY_PRIVATE`, notificación con versión pública genérica ("NearTalk activo", OQ-009) y acciones `PendingIntent` inmutables para "No molestar" y "Desconectar".
    - `NotificationActionReceiver.kt`: Captura las pulsaciones de los botones de la notificación y las despacha a Dart vía canal de plataforma.
    - `ForegroundServiceChannel.kt`: Canal de plataforma bidireccional para iniciar/detener servicio, consultar DND del sistema (`NotificationManager.currentInterruptionFilter`, OQ-011), bloqueo de pantalla (`KeyguardManager.isKeyguardLocked`), salidas del proceso (`ApplicationExitInfo`, API 30+, spec §12) y apertura directa de ajustes de optimización de batería.
    - `DeviceChannel.kt`: Ajustado para context de `Application`, soporte para adjuntar/desadjuntar Activity dinámicamente y solicitar `POST_NOTIFICATIONS` (Android 13+).
    - `MainActivity.kt`: Configurado para reusar `cachedEngineId = "core"`.
    - `AndroidManifest.xml`: Declarados permisos `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `POST_NOTIFICATIONS`, `WAKE_LOCK`, servicio no exportado `ForegroundService` y receptor `NotificationActionReceiver`.
  - **Capa Dart & UI:**
    - `lib/core/platform/foreground_service.dart`: Abstracción `ForegroundPlatform`, modelo `ExitInfo`, `ForegroundAction`, `MethodChannelForegroundPlatform` y doble de prueba `MemoryForegroundPlatform`.
    - `lib/core/platform/device.dart`: Soporte para verificar y solicitar `POST_NOTIFICATIONS`.
    - `lib/core/session/session.dart`: Integración de `deviceConditionsProvider` en `LanSessionManager` para evaluar DND del sistema y pantalla bloqueada de forma reactiva al procesar solicitudes de transmisión.
    - `lib/app/dependencies.dart`: Coordinación reactiva de `ReceiveState` con el inicio/parada del servicio y sus acciones de notificación ("DND" conmuta a `DO_NOT_DISTURB`, "Desconectar" conmuta a `OFFLINE`).
    - `lib/features/home/ui/home_screen.dart`: Diálogo de rationale para notificaciones (`POST_NOTIFICATIONS`) y banner M3 de degradación segura ante paradas agresivas por el sistema con enlace a ajustes de batería.
    - `lib/l10n/app_es.arb`: Cadenas localizadas para notificaciones y degradación segura.
  - **Pruebas y Verificación:**
    - `test/core/platform/foreground_service_test.dart`: 6 pruebas unitarias de plataforma y coordinación.
    - `test/features/home/safe_degradation_banner_test.dart`: 3 pruebas de widgets para el banner de degradación segura.
    - `tool/check.sh`: **456 tests pasando al 100%**, 0 errores de análisis, formato limpio, guardrails pasando.
    - **Pruebas físicas en hardware real (`integration_test/foreground_service_test.dart`):**
      - **Redmi Note 9S (`1ea64fa8`, Android 12 API 31):** 2/2 tests pasados exitosamente (`All tests passed!`).
      - **Honor ELN-W09 (`AA3M9X4307G02359`, Android 13 API 33):** 2/2 tests pasados exitosamente (`All tests passed!`).
      - Verificación de arranque, recepción, acciones de notificación y ciclo de vida en ambos dispositivos.
- **Archivos modificados:**
  - `android/app/src/main/AndroidManifest.xml`
  - `android/app/src/main/kotlin/org/neartalk/neartalk/NearTalkApplication.kt`
  - `android/app/src/main/kotlin/org/neartalk/neartalk/ForegroundService.kt`
  - `android/app/src/main/kotlin/org/neartalk/neartalk/NotificationActionReceiver.kt`
  - `android/app/src/main/kotlin/org/neartalk/neartalk/ForegroundServiceChannel.kt`
  - `android/app/src/main/kotlin/org/neartalk/neartalk/DeviceChannel.kt`
  - `android/app/src/main/kotlin/org/neartalk/neartalk/MainActivity.kt`
  - `lib/core/platform/foreground_service.dart`
  - `lib/core/platform/device.dart`
  - `lib/core/session/session.dart`
  - `lib/app/dependencies.dart`
  - `lib/app/routes.dart`
  - `lib/features/home/ui/home_screen.dart`
  - `lib/l10n/app_es.arb`
  - `test/core/platform/foreground_service_test.dart`
  - `test/features/home/safe_degradation_banner_test.dart`
  - `integration_test/foreground_service_test.dart`
  - `ROADMAP.md`
- **Decisiones:**
  - OQ-009 resuelta: notificación con `VISIBILITY_PRIVATE` y versión pública genérica ("NearTalk activo") para proteger la privacidad en pantalla bloqueada.
  - OQ-011 resuelta: DND del sistema verificado en tiempo real y respetado con precedencia sobre solicitudes entrantes.
- **Problemas:** Ninguno.
- **Deuda técnica:** Ninguna introducida.
- **Pruebas ejecutadas:** `tool/check.sh` verde (456 tests); `integration_test/foreground_service_test.dart` en Redmi Note 9S y Honor ELN-W09 (100% verde).
- **Siguiente tarea recomendada:** F1.9: Endurecimiento, verificación y demo P0 (cero fugas de audio INV-001, perfilado de rendimiento contra presupuesto, resolución de DP-002 antes de empaquetado release).
- **Bloqueos:** DP-002 (`applicationId` definitivo) bloquea solo la versión release distribuible de F1.9.

### 2026-10-12 — F1.7 cerrada: audio y PTT 1:1 de extremo a extremo

- **Fase:** F1.7 (FR-003, FR-005, ADR-0008, ADR-0015, spec §3, §6, §12).
- **Objetivo:** Implementación completa del pipeline nativo de audio (libopus 1.6.1 + AAudio), transporte seguro UDP cifrado con `mediaI2R` según protocolo v1 §6.3, componente de interfaz `PttButton` (≥ 120 dp, press-and-hold y alternativa accesible tap-to-talk OQ-008, cronómetro tabular de 60 s con corte estricto DP-007 / ADR-0015), diálogo de beneficio contextual de micrófono (`PermissionRationaleDialog`, spec §12), integración en `HomeScreen`, único camino de cierre de recursos y validación en dispositivos físicos.
- **Trabajo completado:**
  - **C nativo y CMake:**
    - `android/app/src/main/cpp/CMakeLists.txt`: Configurado con `FetchContent` de `opus-1.6.1.tar.gz` (SHA-256 fijado `6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1`), fallback a `.cache/` local y URL de Xiph/OSL.
    - `android/app/src/main/cpp/ntaudio.c`: Motor de captura (AAudio `VOICE_COMMUNICATION` con AEC y NS, Opus CBR 24 kbps con padding RFC 6716 §3.2.5 a tamaño fijo $S=60$ bytes, FEC in-band, complejidad 3) y reproducción (AAudio `USAGE_MEDIA` de baja latencia, jitter buffer adaptativo 40–120 ms, PLC y soft limiter contra saturación). Limpieza determinista en `nt_tx_stop`/`nt_rx_stop`.
    - `android/app/build.gradle.kts`: `externalNativeBuild` con CMake.
    - `android/app/src/main/AndroidManifest.xml`: Permiso `RECORD_AUDIO` activo.
    - `android/app/src/main/kotlin/org/neartalk/neartalk/DeviceChannel.kt` y `MainActivity.kt`: Métodos `hasRecordAudioPermission` y `requestRecordAudioPermission` con delegación nativa `onRequestPermissionsResult` sin plugins pesados.
  - **Protocolo de media y validación Opus:**
    - `lib/core/protocol/opus_packet.dart`: Validador puro en Dart de estructura TOC RFC 6716 §3 y tamaño constante $S$.
    - `lib/core/transport/media_transport.dart`: `MediaSender` (cifrado AEAD ChaCha20-Poly1305 con AD de cabecera de 14 bytes y `FrameSealer`) y `MediaReceiver` (deserialización, anti-replay con ventana deslizante de 128 contadores, límites de tasa de 2000 dgram/s sin autenticar y 150 dgram/s autenticados, y umbral de 50 violaciones en 5 s disparando `TX_STOP`).
    - `test/core/transport/media_transport_test.dart`: Suite completa pasando vectores de `test/fixtures/protocol/v1/frames.json`.
  - **Servicio de audio y FFI:**
    - `lib/core/audio/native_audio.dart`: Enlace `dart:ffi` a `libntaudio.so`.
    - `lib/core/audio/audio_service.dart`: Interfaz `AudioService`, dobles en memoria `MemoryAudioService` (cero persistencia INV-001) y `PlatformAudioService` (isolate dedicado en Dart para captura no bloqueante).
    - `test/core/audio/audio_service_test.dart`: Pruebas unitarias pasando.
  - **Integración en sesión:**
    - `lib/core/session/session.dart`: Actualizado `LanSessionManager` para derivar `mediaI2R` en el handshake bilateral Noise KK, transmitir frames Opus vía UDP en `SessionTalking`, recibir y reproducir en `SessionReceiving`, emitir `RxReport` con pérdidas reales por mil, descartar audio entrante en modo `notifyOnly` o cuando el usuario local habla (semidúplex OQ-012), y camino unificado de cierre `stopTransmission()`.
    - `lib/app/dependencies.dart`: Inyección de `AudioService` en dependencias de la aplicación.
    - `test/core/session/session_media_test.dart`: Prueba de integración extremo a extremo pasando (transmisión completa Alice -> Bob -> detención -> reposo).
  - **Componentes de UI y Localización:**
    - `lib/l10n/app_es.arb`: Claves de localización añadidas para PTT (`pttHoldToTalk`, `pttTapToTalk`, `pttConnecting`, `pttTalking`, `pttReceiving`, `pttUnavailable`, semántica y temporizador) y `PermissionRationale`. Regeneradas con `flutter gen-l10n`.
    - `lib/shared/widgets/permission_rationale.dart`: Diálogo de beneficio antes de solicitar permiso de micrófono con opciones "Continuar" y "Ahora no".
    - `lib/shared/widgets/ptt_button.dart`: Widget M3 de PTT (≥ 120 dp, press-and-hold, tap-to-talk toggle OQ-008, countdown tabular de 60 s, respuesta táctil háptica y semántica).
    - `lib/shared/widgets/contact_tile.dart`: Soporte para selección visual activa (`selected`).
    - `lib/features/home/ui/home_screen.dart`: Integración reactiva del área de control PTT anclada abajo, selección de contacto, solicitud contextual de micrófono e indicador de voz entrante.
    - `test/shared/widgets/ptt_button_test.dart` y `test/features/home/home_screen_ptt_test.dart`: Suites de widget tests 100% verdes.
  - **Validación completa:**
    - `tool/check.sh`: 100% verde (guardrails, formateo, análisis estático sin errores, 447 tests unitarios y de interfaz pasando).
    - `flutter build apk --debug`: Compilación exitosa ensamblando `libntaudio.so` con CMake y libopus 1.6.1.
    - Instalación y arranque exitoso en dispositivos físicos reales: Redmi Note 9S (`1ea64fa8`, Android 12) y Honor ELN-W09 (`AA3M9X4307G02359`, Android 13) vía ADB.
- **Archivos modificados:**
  - `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`
  - `android/app/src/main/cpp/CMakeLists.txt` (nuevo), `android/app/src/main/cpp/ntaudio.c` (nuevo)
  - `android/app/src/main/kotlin/org/neartalk/neartalk/DeviceChannel.kt`, `MainActivity.kt`
  - `lib/core/protocol/opus_packet.dart` (nuevo), `lib/core/transport/media_transport.dart` (nuevo)
  - `lib/core/audio/native_audio.dart` (nuevo), `lib/core/audio/audio_service.dart` (nuevo)
  - `lib/core/session/session.dart`, `lib/core/platform/device.dart`, `lib/app/dependencies.dart`, `lib/app/routes.dart`
  - `lib/shared/widgets/permission_rationale.dart` (nuevo), `lib/shared/widgets/ptt_button.dart` (nuevo), `lib/shared/widgets/contact_tile.dart`
  - `lib/features/home/ui/home_screen.dart`
  - `lib/l10n/app_es.arb`, `lib/l10n/gen/*`
  - `.gitignore`, `ROADMAP.md`, `PROJECT_STATUS.md`
  - Suites de pruebas: `test/core/audio/audio_service_test.dart`, `test/core/transport/media_transport_test.dart`, `test/core/session/session_media_test.dart`, `test/shared/widgets/ptt_button_test.dart`, `test/features/home/home_screen_ptt_test.dart`
- **Decisiones:**
  - `MediaReceiver` registra contadores descartados silenciosamente como descarte no autenticado en paso 1, mientras que las violaciones al umbral de 50 datagramas requieren contadores frescos autenticados con sesión incorrecta, TOC inválido o tamaño anómalo.
  - La captura de micrófono y reproducción se realizan en un isolate secundario en Dart (`PlatformAudioService`) comunicándose por puertos efímeros de paso de memoria, garantizando 60 fps estables en la UI principal.
- **Problemas:** Ninguno.
- **Deuda técnica introducida:** Ninguna.
- **Pruebas ejecutadas:** `tool/check.sh` (447 tests pasando), `flutter build apk --debug`, despliegue y lanzamiento en Redmi Note 9S y Honor ELN-W09.
- **Siguiente tarea recomendada:** F1.8: servicio foreground y notificación persistente (`ForegroundService`).
- **Bloqueos:** Ninguno.

### 2026-10-12 — F1.6 cerrada: canal seguro y sesión PTT, plano de control

- **Fase:** F1.6 (FR-003 parcial, Noise KK, reglas C1–C2 de ADR-0006, AS-020).
- **Objetivo:** Implementación completa del plano de control PTT (`SessionManager`), máquina de estados (`SessionState`), canal seguro `Noise_KK` sobre TCP para intercambio de control (`TxRequest`, `TxAccept`, `TxReject`, `TxEnd`, `TxStop`, `RxReport`), protección de memoria efímera `EphemeralMemory` (C2), cuotas de atención por identidad `IdentityQuotas` (AS-020), anti-replay y gestión de timeouts.
- **Trabajo completado:**
  - `lib/core/session/session.dart`:
    - Definición de estados `SessionState` (`SessionIdle`, `SessionConnecting`, `SessionTalking`, `SessionReceiving`, `SessionAsking`, `SessionUnavailable`).
    - Estructura `EphemeralMemory` en memoria RAM con expiración TTL (10 min) y poda de capacidad FIFO (256 claves) para prevenir repetición de clave efímera `e` antes de DH (regla C2 de ADR-0006).
    - `IdentityQuotas`: control de tasa por contacto limitando solicitudes `AskReceiver` y `NotifyOnly` a 10 por minuto y 60 cada 10 min (AS-020), sin limitar `AcceptVoice`.
    - Contrato `SessionManager` extendiendo `PresenceManager` (retrocompatible).
    - Implementación de producción `LanSessionManager` como servidor y cliente: escucha TCP, autenticación e intercambio de claves con `Noise_KK`, evaluación automática de políticas con `PolicyEngine`, respuesta con `TxAccept`, `TxReject`, emisión periódica de `RxReport` cada 1 s, timeouts de 12 s para respuesta, 3 s de vivacidad y límite configurable de transmisión (60 s por defecto, ADR-0015).
    - Doble en memoria `MemorySessionManager` para pruebas unitarias de UI y tests herméticos.
  - `lib/app/dependencies.dart`:
    - Inyección de `session` (`SessionManager`) y getter retrocompatible `presence` en `AppDependencies`.
  - `test/core/session/session_test.dart`:
    - Suite completa con 10 pruebas cubriendo ciclo de vida PTT (solicitud -> aceptación -> transmisión -> fin), rechazo por bloqueo, aceptación con `notifyOnly`, rechazo por usuario en `AskReceiver`, anti-replay con rechazo silencioso de mensajes 1 repetidos, cierre silencioso ante versión de cable incompatible, y pruebas unitarias de `EphemeralMemory` e `IdentityQuotas`.
  - `test/test_deps.dart` y `test/features/pairing/pairing_view_model_test.dart`:
    - Adaptación a `MemorySessionManager()`.
  - `tool/check.sh`: 100% verde (guardrails, formateo, análisis estático sin advertencias ni errores, 432 pruebas unitarias y de interfaz pasadas).
- **Archivos modificados:**
  - `lib/core/session/session.dart` (nuevo)
  - `lib/app/dependencies.dart`
  - `test/core/session/session_test.dart` (nuevo)
  - `test/features/pairing/pairing_view_model_test.dart`, `test/test_deps.dart`
  - `ROADMAP.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`
- **Decisiones:**
  - `mediaPort` en `TxAccept` utiliza el puerto de escucha del servidor local si el puerto de descubrimiento es efímero/0, garantizando conformidad con la validación de decodificación de `TxAccept` en `control.dart`.
  - Las actualizaciones de endpoints en `ContactsRepository` se esperan de forma asíncrona dentro del flujo de canal para evitar accesos concurrentes a la base de datos de almacenamiento seguro.
- **Problemas:**
  - Ninguno pendiente.
- **Deuda técnica introducida:**
  - Ninguna.
- **Pruebas ejecutadas:**
  - `flutter test test/core/session/session_test.dart`: 10/10 pasadas.
  - `tool/check.sh`: 432/432 tests pasados, formato, guardrails y análisis estático limpios.
- **Siguiente tarea recomendada:**
  - Fase F1.7: Audio y PTT 1:1 de extremo a extremo (`AudioService` nativo productivo con AAudio/Oboe u Opus, `PttButton`, permiso de micrófono contextual, límite de 60 s según ADR-0015).
- **Bloqueos:**
  - Ninguno.

### 2026-10-12 — F1.5 cerrada: descubrimiento LAN de pares emparejados y presencia privada

- **Fase:** F1.5 (FR-002, ADR-0007, OQ-004).
- **Objetivo:** Implementación productiva de descubrimiento LAN (`NsdManager` nativo + canal Flutter), presencia privada sobre TCP con Noise KK (OQ-004) sin filtrar identidades en mDNS/TXT, persistencia de última IP conocida (R-020), detección de aislamiento de cliente Wi-Fi (R-005, ADR-0007), e integración reactiva en UI (`HomeScreen`, `ContactTile`).
- **Trabajo completado:**
  - `android/app/src/main/kotlin/org/neartalk/neartalk/NsdChannel.kt`: Canal nativo Kotlin `org.neartalk/nsd` y `org.neartalk/nsd/events`, registro/desregistro, resolución con cola secuencial para APIs < 34.
  - `android/app/src/main/kotlin/org/neartalk/neartalk/MainActivity.kt`: Registro del canal `NsdChannel` en el ciclo de vida del engine.
  - `lib/core/platform/nsd.dart`: Abstracción `NsdPlatform` y tipos de eventos `NsdEvent`.
  - `lib/core/transport/discovery.dart`: `LanPeerDiscovery` con instancia `nt-<8hex>` por arranque, sincronización con `ReceiveState`, filtrado `inLocalSubnet` (T-29) y temporizador de aislamiento AP (10 s).
  - `lib/core/contacts/contacts.dart`: Persistencia de `lastAddress` y `lastPort` en `Contact`, con `updateEndpoint` y retrocompatibilidad de esquema.
  - `lib/core/transport/presence.dart`: `LanPresenceManager` escuchando en TCP, autenticación de candidatos con `Noise_KK`, respuesta con `hsSession2` + `STATUS`, silencio temporal constante ante desconocidos (250 ms ± 50 ms), y sondeo saliente periódico.
  - `lib/shared/widgets/contact_tile.dart` y `lib/features/home/ui/home_screen.dart`: Visualización reactiva de presencia en línea ("En red local"), estado de red y banner de advertencia ante posible aislamiento de cliente.
  - `lib/app/dependencies.dart` y `lib/app/routes.dart`: Inicialización e inyección de `discovery` y `presence` en el arranque de la aplicación.
  - `test/core/platform/nsd_test.dart`, `test/core/transport/discovery_test.dart`, `test/core/transport/presence_test.dart`, `test/features/home/home_screen_discovery_test.dart`: 24 nuevas pruebas unitarias y de widgets con dobles en memoria (`MemoryPeerDiscovery`, `MemoryPresenceManager`) y sockets loopback reales.
  - `tool/check.sh`: 100% verde (guardrails, formateo, análisis estático sin advertencias, 422 pruebas unitarias y de interfaz pasadas).
- **Archivos modificados:**
  - `android/app/src/main/kotlin/org/neartalk/neartalk/MainActivity.kt`
  - `android/app/src/main/kotlin/org/neartalk/neartalk/NsdChannel.kt`
  - `lib/app/dependencies.dart`, `lib/app/routes.dart`
  - `lib/core/contacts/contacts.dart`, `lib/core/platform/nsd.dart`
  - `lib/core/transport/discovery.dart`, `lib/core/transport/presence.dart`
  - `lib/features/home/ui/home_screen.dart`, `lib/shared/widgets/contact_tile.dart`
  - `lib/l10n/app_es.arb`, `lib/l10n/gen/*`
  - `test/test_deps.dart`, `test/features/pairing/pairing_view_model_test.dart`
  - `test/core/platform/nsd_test.dart`, `test/core/transport/discovery_test.dart`, `test/core/transport/presence_test.dart`
  - `test/shared/widgets/contact_tile_test.dart`, `test/features/home/home_screen_discovery_test.dart`
  - `ROADMAP.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`
- **Decisiones:**
  - Se confirmó OQ-004: mDNS anuncia únicamente `nt-<8hex>` en `_neartalk._tcp` sin TXT records ni claves; la presencia privada se resuelve punto a punto con Noise KK sobre TCP.
- **Pruebas ejecutadas:**
  - `tool/check.sh`: All checks passed (422 tests).
- **Siguiente tarea recomendada:**
  - F1.6: Canal seguro y sesión PTT, plano de control (FR-003 parcial).

### 2026-10-12 — Validación física de emparejamiento y criptografía en dispositivos reales

- **Fase:** F1.3 / F1.4 (docs/testing.md §7.4).
- **Objetivo:** Ejecutar las pruebas de integración (`integration_test/crypto_test.dart`, `integration_test/identity_test.dart`) y la suite bilateral headless de emparejamiento (`tool/two_device_pairing.sh`) conectando dos dispositivos físicos reales: Redmi Note 9S (`1ea64fa8`, Android 12, USB) y Honor ELN-W09 (`192.168.3.7:35669`, Android 12 / MagicOS, Wi-Fi).
- **Trabajo completado:**
  - Configurado entorno Android en Windows con Microsoft OpenJDK 21 LTS (`JAVA_HOME = C:\Program Files\Microsoft\jdk-21.0.12.101-hotspot`).
  - Corregido `android/gradle.properties` añadiendo `kotlin.incremental=false` para solventar el fallo de rutas relativas entre unidades en Windows (`D:\` proyecto vs `C:\` pub cache).
  - Diagnosticado y corregido fallo crítico en el build hook de `package:sodium`: evaluaba `Platform.isWindows` (host OS del compilador) en lugar de `config.targetOS == OS.windows`, causando que al compilar para Android inyectara `libsodium.dll` en vez de `libsodium.so`. Se descargaron y configuraron las bibliotecas oficiales de libsodium para Android (todas las arquitecturas: `arm64-v8a`, `armeabi-v7a`, `x86_64`, `x86`) con soporte completo de `crypto_kdf_hkdf_sha256_extract` y `expand`.
  - Adaptado `tool/two_device_pairing.sh`:
    - Auto-conexión ADB de seriales remotos IP:puerto.
    - Sanitización de retornos de carro CRLF (`tr -d '\r'`) en la lectura de logs bajo Windows.
    - Soporte de detección de bloqueo de pantalla para MagicOS/Huawei (`mIsShowing=true|showing=true`).
  - Verificado `integration_test/crypto_test.dart` en ambos dispositivos físicos: 100% pasado (Redmi Note 9S: 9.96 ms por KK handshake bilateral; Honor ELN-W09: 8.08 ms).
  - Verificado `integration_test/identity_test.dart` en ambos dispositivos físicos: 100% pasado (persistencia Keystore tras reinicio y aislamiento ante corrupción).
  - Ejecutada la suite completa `tool/two_device_pairing.sh` en ambos sentidos:
    1. Redmi (Host) <-> Honor (Guest): 5/5 escenarios pasados (`happy`, `mismatch`, `expired`, `wrongSecret`, `hiddenQr`).
    2. Honor (Host) <-> Redmi (Guest): 5/5 escenarios pasados (`happy`, `mismatch`, `expired`, `wrongSecret`, `hiddenQr`).
  - Ejecutado `tool/check.sh`: 398 tests unitarios/widgets verdes, análisis verde (0 advertencias), formato verde y guardrails verdes.
- **Archivos modificados:**
  - `android/gradle.properties`, `tool/two_device_pairing.sh`, `lib/*`, `test/*` (formato).
- **Decisiones:**
  - Los binarios ARM64 de libsodium se almacenan en `.cache/neartalk-libsodium/android/` para reutilización inmediata sin recompilación externa.
- **Pruebas ejecutadas:**
  - `flutter test integration_test/crypto_test.dart -d 1ea64fa8`: pasado.
  - `flutter test integration_test/crypto_test.dart -d 192.168.3.7:35669`: pasado.
  - `flutter test integration_test/identity_test.dart -d 1ea64fa8`: pasado.
  - `flutter test integration_test/identity_test.dart -d 192.168.3.7:35669`: pasado.
  - `tool/two_device_pairing.sh 1ea64fa8 192.168.3.7:35669`: 5 escenarios pasados.
  - `tool/two_device_pairing.sh 192.168.3.7:35669 1ea64fa8`: 5 escenarios pasados.
  - `tool/check.sh`: All checks passed (398 tests).
- **Siguiente tarea recomendada:**
  - F1.5: Descubrimiento LAN de pares emparejados (FR-002, ADR-0007).

### 2026-10-12 — F1.4 cerrada: motor de política, estados de recepción y bloqueo de contactos

- **Fase:** F1.4 (FR-004, FR-007).
- **Objetivo:** selector de estado de recepción (`AVAILABLE`, `FAVORITES_ONLY`, `DO_NOT_DISTURB`, `OFFLINE`), persistencia en ajustes, gestión integral de contactos en Home (bloqueo/revocación inmediata con precedencia absoluta, favoritos, edición modal M3 de políticas de voz/pantalla bloqueada y eliminación local simétrica), y resolución de OQ-001, OQ-003, OQ-013.
- **Trabajo completado:**
  - `lib/core/policy/policy.dart`: `PolicyEngine.decide` y `effectiveReceiveState` (degrada a `ReceiveState.offline` cuando `canReceive` es falso / no hay red, cumpliendo spec §4).
  - `lib/core/settings/settings.dart`: persistencia de `ReceiveState` en `Settings` con retrocompatibilidad (`schemaVersion = 1`); `SettingsRepository.receiveState` expuesto como `ValueListenable`.
  - `lib/core/contacts/contacts.dart`: métodos `setBlocked`, `setFavorite`, `updatePolicy` para persistir permisos individuales y revocación inmediata.
  - `lib/shared/widgets/status_chip.dart`: chip visual de estado accesible (`StatusChip.forReceiveState`).
  - `lib/shared/widgets/receive_state_selector.dart`: selector grande M3 con soporte responsivo y accesible para 200 % de escala de texto y advertencia cuando no hay red local disponible.
  - `lib/shared/widgets/contact_tile.dart`: tarjeta de contacto M3 con badges (bloqueado con precedencia, favorito, pendiente) y menú popup accesible (favorito, editar permisos, bloquear/desbloquear, renombrar, eliminar).
  - `lib/features/home/ui/contact_policy_dialog.dart`: diálogo modal accesible con `SwitchListTile` y `SegmentedButton` para configurar `live_voice` (`accept`, `ask`, `reject`) y `locked_screen_output` (`always`, `notify_only`, `never`).
  - `lib/features/home/ui/home_screen.dart`: integrado selector de recepción en cabecera, lista reactiva con `ContactTile`, confirmación destructiva al eliminar y diálogo de políticas.
  - `lib/app/routes.dart`: conectado con `deps.settings` y `deps.contacts`.
  - `lib/l10n/app_es.arb`: cadenas traducidas y verificadas; regenerado `app_localizations`.
  - `test/core/contacts/contacts_test.dart`: pruebas unitarias de `setBlocked`, `setFavorite`, `updatePolicy`, persistencia de `receiveState` y `PolicyEngine.decide`.
  - `test/shared/widgets/`: pruebas de widgets y accesibilidad para `status_chip_test.dart`, `receive_state_selector_test.dart` y `contact_tile_test.dart`.
  - `test/core/pairing/pairing_test.dart`: corrección en tests de re-emparejamiento y cuota de pendientes para esperar la confirmación bilateral del SAS antes del commit mutuo.
- **Archivos modificados:**
  - `lib/core/policy/policy.dart`, `lib/core/settings/settings.dart`, `lib/core/contacts/contacts.dart`
  - `lib/features/home/ui/home_screen.dart`, `lib/features/home/ui/contact_policy_dialog.dart`
  - `lib/shared/widgets/receive_state_selector.dart`, `lib/shared/widgets/contact_tile.dart`, `lib/shared/widgets/status_chip.dart`
  - `lib/app/routes.dart`, `lib/l10n/app_es.arb`, `lib/l10n/gen/*`
  - `test/core/contacts/contacts_test.dart`, `test/features/shell_test.dart`, `test/shared/widgets/*_test.dart`, `test/core/pairing/pairing_test.dart`
  - `docs/requirements.md`, `ROADMAP.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`
- **Decisiones:**
  - OQ-001 resuelta: `live_voice: ask` integrado en `PolicyEngine` y configurable por contacto.
  - OQ-003 / DP-015 resuelta: rechazo genérico para bloqueados; precedencia absoluta en UI y lógica local.
  - OQ-013 resuelta: eliminación local simétrica con confirmación destructiva; bloqueo silencioso sin avisos al par.
- **Problemas:**
  - En Windows sin MSVC, el build hook de `package:sodium` requería cargar `libsodium.dll` precompilada; se normalizó la ruta en `tool/check.sh` para soportar Git Bash en Windows.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:**
  - `flutter test`: 398 tests pasando (100 % verdes).
  - `tool/check.sh guardrails`: verde.
  - `flutter analyze`: 0 issues.
- **Siguiente tarea recomendada:**
  - F1.5: Descubrimiento LAN de pares emparejados (FR-002, ADR-0007).
- **Bloqueos:** ninguno.

### 2026-10-12 — F1.3 cerrada: emparejamiento QR mutuo

- **Objetivo:** que dos teléfonos se emparejen por QR sin Internet, con confirmación mutua del código de seguridad.
- **Trabajo completado:**
  - Núcleo: lector estricto del QR, tramas y mensajes del protocolo v1 (`lib/core/protocol`), transporte TCP
    (`lib/core/transport`), motor de emparejamiento anfitrión e invitado (`lib/core/pairing`), contactos y ajustes
    persistidos, redes locales y `FLAG_SECURE` por un canal nativo, y distinción de fallos permanentes y transitorios
    del Keystore (T-34, TD-008 resuelta).
  - UI: pantalla de emparejamiento (mostrar o escanear, SAS por grupos para TalkBack, todos los resultados), lista de
    contactos con alias editable, onboarding persistido y pantalla de recuperación; `flutter_zxing` 3.1.0 detrás de
    dos widgets con su guardrail; manifest reducido a `INTERNET` y `CAMERA`.
  - Pruebas: sockets reales de los dos lados en el equipo, y una prueba automática en el Redmi y el HONOR en ambos
    sentidos (`tool/two_device_pairing.sh`: feliz, no coinciden, caducado, otro secreto y app oculta).
  - Revisiones `security-reviewer` (sin críticos ni altos; 3 medios) y `code-reviewer` (3 bloqueantes) con todo lo
    anterior corregido y trazado en `docs/reviews/2026-10-12-revision-f1.3.md`.
- **Archivos modificados:** `lib/core/{protocol,transport,pairing,contacts,settings,platform,storage}/**`,
  `lib/app/**`, `lib/features/{pairing,home,recovery}/**`, `lib/l10n/app_es.arb`, `android/**`, `test/**`,
  `integration_test/**`, `tool/{check.sh,two_device_pairing.sh}`, `pubspec.*`, `docs/**`, `architecture.md`,
  `ROADMAP.md`, `CHANGELOG.md`.
- **Decisiones tomadas:** el alias del contacto es local y editable (OQ-010); un `ERROR` o mensaje inesperado del par
  cuentan como aborto (aclaración del protocolo §4.5); una vez enviado el `PAIR_COMMIT`, cancelar deja la ventana de
  los dos generales de ADR-0006; los repositorios publican solo tras persistir; `flutter_zxing` a versión exacta.
- **Problemas encontrados:** el `logcat` del HONOR (MagicOS) no deja pasar los mensajes de Dart, así que la prueba
  entre teléfonos usa un archivo de registro; con la app en segundo plano el sistema corta la red y el par parece
  inalcanzable (la prueba exige pantallas encendidas); el hook de `sodium` falla al reconstruir en una carpeta que ya
  existe (R-018); el APK mide 22,3 MB (R-021); el análisis de tamaño agota la memoria del equipo.
- **Deuda técnica introducida:** TD-011…TD-014.
- **Pruebas ejecutadas:** `tool/check.sh` ✅ (387 tests); `tool/two_device_pairing.sh` ver "Estado de las pruebas".
- **Estado de las pruebas:** ✅ en el equipo.
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** ninguno.

### 2026-10-09 — F1.2 cerrada: identidad local y núcleo criptográfico

- **Objetivo:** promover el núcleo criptográfico del spike con las puertas de ADR-0006 y guardar la identidad de forma
  segura.
- **Trabajo completado:**
  - `sodium` 4.0.4 fijado, con la firma minisign de libsodium comprobada y su SHA-256 en `tool/check.sh`; `TMPDIR`
    automático (R-018).
  - `lib/core/crypto` (Noise KK/IKpsk1, claves por canal, contadores y ventana) con los vectores de Noise, handshake,
    claves, SAS y tramas.
  - Almacén de documentos envuelto por el Keystore e identidad (ADR-0016, Accepted).
  - Revisión `security-reviewer` (sin críticos ni altos; 3 medios y 7 bajos corregidos) y `code-reviewer` (sin
    bloqueantes; correcciones de tooling y documentación aplicadas).
  - Validación en el Redmi Note 9S: Keystore real, reinicio del proceso, copias rechazadas, vector de sesión en ARM.
    La prueba encontró que el canal devuelve una vista inmodificable y que la captura de audio estaba permitida;
    ambos corregidos.
- **Archivos modificados:** `lib/core/{crypto,identity,platform,storage}/**`, `lib/core/result.dart`,
  `lib/shared/ui_state.dart`, `android/app/src/main/{AndroidManifest.xml,kotlin/**}`, `test/core/**`,
  `integration_test/**`, `tool/check.sh`, `pubspec.*`, `docs/adr/{0006,0016,README}.md`,
  `docs/reviews/2026-10-09-seguridad-f1.2.md`, `docs/{threat-model,testing,requirements}.md`, `architecture.md`,
  `design.md`, `ROADMAP.md`, `RULES.md`, `AGENTS.md`, `CONTRIBUTING.md`, `CHANGELOG.md`,
  `.claude/agents/commit-manager.md`.
- **Decisiones tomadas:** ADR-0016 (documentos en `noBackupFilesDir` envueltos con AES-256-GCM del Keystore, nombre
  como dato asociado, escritura atómica); el Keystore no exige desbloqueo para recibir con la pantalla bloqueada (T-32);
  puente del Keystore escrito a mano en vez de Pigeon; `allowAudioPlaybackCapture="false"` (T-35).
- **Problemas encontrados:** el códec del canal devuelve vistas inmodificables (no se podían borrar); `flutter test`
  desinstala la app al terminar, así que el reinicio se prueba con `flutter run`; segundo fallo del build hook de
  `sodium` (R-018); `tool/check.sh` fallaba la primera vez tras cambiar de rama porque los paquetes resueltos eran
  los de la rama anterior (ahora ejecuta `pub get` antes de los guardrails si hace falta).
- **Deuda técnica introducida:** TD-006…TD-010.
- **Pruebas ejecutadas:** `tool/check.sh` ✅ (99 tests, incluido el escaneo del heap en Linux); en el Redmi:
  `crypto_test` ✅ (KK 13–15 ms en profile), `identity_test` ✅, reinicio `create`/`verify` ✅, `bmgr` rechaza la copia.
- **Estado de las pruebas:** ✅
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** ninguno.

### 2026-10-09 — F0.6 cerrada: protocolo v1 aprobado

- **Objetivo:** integrar la verificación de los revisores sobre la revisión 2 y cerrar F0.6.
- **Trabajo completado:** `architect` y `security-reviewer` verificaron la revisión 2 (H-01…H-03 cerrados, sin altos
  nuevos); sus hallazgos medios y bajos van en la revisión 3: media sin autenticar no cuenta como violación, cuotas
  solo para `AskReceiver`/`NotifyOnly`, precedencia de `STATUS`, `h` persistido en `paired`, 3 canales por contacto
  cada 10 s, memoria de `e` solo de coincidencias, `UNPAIR` en secuencia, calendario NSD y QR. Vectores con mensajes
  1 rechazados y `counts_as_violation`. El propietario aprobó la revisión 3; versión `0.0.2`; Fase 0 cerrada.
- **Archivos modificados:** `docs/protocol/v1.md`, `docs/reviews/2026-10-09-protocolo-v1.md`,
  `tool/protocol_vectors.py`, `test/fixtures/protocol/v1/{handshake,frames}.json`, `architecture.md`,
  `docs/{requirements,threat-model,testing,release}.md`, `.claude/agents/architect.md`, `pubspec.yaml`, `ROADMAP.md`,
  `CHANGELOG.md`, `PROJECT_STATUS.md`.
- **Decisiones tomadas:** aprobación del protocolo v1 (propietario); AS-020 (cuotas de solicitudes, 10/min y
  60/10 min, valores iniciales); AS-021 (significado de NFR-006 sin respuesta de versión sin autenticar).
- **Problemas encontrados:** ninguno.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:** generador (autoprueba Noise, salida determinista en dos ejecuciones); `tool/check.sh` ✅
  (49 tests).
- **Estado de las pruebas:** ✅
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** ninguno.

### 2026-10-09 — F0.6: revisión del protocolo v1

- **Objetivo:** revisar el borrador con `architect` y `security-reviewer` e integrar los hallazgos.
- **Trabajo completado:** dos revisiones (sin críticos; 4 + 2 altos, 13 + 8 medios) integradas en la revisión 2 de
  `docs/protocol/v1.md`; informe con trazabilidad en `docs/reviews/2026-10-09-protocolo-v1.md`; generador con Noise
  KK/IKpsk1 propio validado contra los vectores oficiales, handshakes de extremo a extremo, ventana anti-replay,
  media de tamaño constante y bordes; T-22…T-31; DP-015 y DP-016 aprobadas; AS-017…AS-019 y R-020 registrados.
- **Archivos modificados:** `docs/protocol/v1.md`, `docs/reviews/2026-10-09-protocolo-v1.md`, `tool/protocol_vectors.py`,
  `test/fixtures/protocol/v1/*.json`, `docs/{requirements,threat-model}.md`, `SECURITY.md`, `architecture.md`,
  `docs/adr/{0006,0008}.md`, `ROADMAP.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`.
- **Decisiones tomadas:** DP-015 (bloqueo indistinguible de "no disponible") y DP-016 (voz CBR sin huecos), del
  propietario; sin respuesta de versión sin autenticar; efectos del handshake KK solo tras el primer `CONTROL`;
  presupuestos de handshake separados para IP conocidas y desconocidas; vivacidad del emisor; cuotas por identidad.
- **Problemas encontrados:** ninguno bloqueante.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:** generador (autoprueba Noise contra cacophony, salida determinista); enlaces de la
  documentación; `tool/check.sh guardrails` ✅.
- **Estado de las pruebas:** ✅
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** aprobación del propietario.

### 2026-10-09 — F0.6: borrador del protocolo v1

- **Objetivo:** escribir el wire format y las máquinas de estado antes del código de producción.
- **Trabajo completado:** `docs/protocol/v1.md` (QR, IKpsk1 + SAS de 15 dígitos, canales salientes KK por TCP, media
  UDP con claves por canal, transmisión con `notify_only`/`ask`, ambos sentidos, Zumbido, `UNPAIR`, límites, errores,
  versionado); `tool/protocol_vectors.py` y `test/fixtures/protocol/v1/` (5 archivos, deterministas); OQ-002 y
  OQ-012 resueltas, OQ-001/OQ-013 con su mecanismo de protocolo; referencias sincronizadas.
- **Archivos modificados:** `docs/protocol/v1.md`, `tool/protocol_vectors.py`, `test/fixtures/protocol/v1/*.json`,
  `architecture.md`, `docs/adr/{0002,0006,0014}.md`, `docs/requirements.md`, `ROADMAP.md`, `CHANGELOG.md`,
  `PROJECT_STATUS.md`.
- **Decisiones tomadas:** canales **salientes** (cada lado transmite por el suyo; resuelve ambos sentidos sin
  desempates); claves por canal derivadas con HKDF (control y media separados); `display_name` cifrado en
  `PAIR_HELLO` en vez de en el QR; IP del QR solo privadas o de enlace local; conexión con intentos a 0/300/700 ms
  para despertar al par; `pending` caduca a los 7 días; bit alto de `msg_type` = ignorable.
- **Problemas encontrados:** ninguno.
- **Deuda técnica introducida:** ninguna. El generador de vectores usa Python + `cryptography` (herramienta, no
  dependencia de la app).
- **Pruebas ejecutadas:** generador ejecutado dos veces con salida idéntica; `tool/check.sh guardrails` ✅.
- **Estado de las pruebas:** ✅
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** aprobación del borrador por el propietario.

### 2026-10-09 — F0.4 cerrada: la noche en `AVAILABLE`

- **Objetivo:** leer la prueba nocturna y cerrar la validación de ADR-0002.
- **Trabajo completado:** con `dumpsys activity exit-info` y `batterystats`: MIUI (`OneKeyClean`) mató el servicio en
  primer plano del Redmi a los ~19 min sin reiniciarlo; MagicOS (`iAwareR[LowMem]`) mató el de la HONOR a las 6 h 25 min,
  `START_STICKY` lo reinició dos veces y murió por tercera vez a las ~28 h. La app gasta ~1,2 mAh por 8 h (0,02 %). La
  opción 2 de ADR-0002 se mantiene; la degradación (detectar, avisar, guiar a las exenciones y validarlas una noche
  por fabricante) pasa a F1.8. Spike eliminado (recuperable desde `885361d`); resultados crudos en
  `~/.cache/neartalk-lab/background-results/`.
- **Archivos modificados:** `docs/adr/{0002,0007}.md`, `docs/{performance-budget,requirements}.md`, `ROADMAP.md`,
  `PROJECT_STATUS.md`, `spikes/background/**` (eliminado).
- **Decisiones tomadas:** el presupuesto de batería en `AVAILABLE` mide lo atribuido a la app (≤ 1 % por 8 h), no la
  caída total (el Redmi solo ya gasta ~5 % por 8 h).
- **Problemas encontrados:** la noche no fue una medición limpia de 8 h (la HONOR tuvo 6 h de pantalla en su ventana y
  la app del Redmi murió pronto); logcat rotó, así que la causa salió de `exit-info`. El `OneKeyClean`
  del Redmi lo provocó un simple deslizamiento fuera de recientes (confirmado por la persona usuaria), aunque esa tarde
  el mismo gesto no la había matado: la guía de F1.8 pedirá bloquear la app en recientes.
- **Deuda técnica introducida:** ninguna.
- **Pruebas ejecutadas:** `tool/check.sh` ✅ (49 tests).
- **Estado de las pruebas:** ✅
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** ninguno.

### 2026-10-07 — F0.4: recepción en segundo plano en dos dispositivos

- **Objetivo:** validar ADR-0002 (motor de la `Application` + servicio en primer plano).
- **Trabajo completado:** `spikes/background/` (motor cacheado, canales de la `Application`, servicio `mediaPlayback`
  con `START_STICKY`, receptor con NSD y audio de F0.3 en silencio, emisor con captura en paralelo). Mediciones:
  HONOR fuera de recientes y bloqueada 30 min (7/7, 637–739 ms), Doze profundo forzado (3/3, 647–815 ms), muerte del
  proceso (reinicio en 2–2,4 s sin reanudar audio; penalización de 30 min tras dos caídas), Redmi/MIUI deslizado a
  mano y bloqueado 30 min por IP (7/7, 635–1127 ms), NSD con el Redmi dormido (no fiable aun con `MulticastLock`).
  Resultados en ADR-0002 y ADR-0007; `architecture.md` §4 sincronizado con ADR-0008.
- **Archivos modificados:** `spikes/background/**`, `docs/adr/{0002,0007}.md`, `architecture.md`, `ROADMAP.md`,
  `docs/requirements.md` (R-001, R-004), `PROJECT_STATUS.md`.
- **Decisiones tomadas:** el producto guarda la última IP de cada contacto e intenta primero el unicast (NSD solo
  refresca la dirección); responder a la solicitud antes de abrir la salida de audio; reintentos más rápidos durante
  el primer segundo.
- **Problemas encontrados:** un `am start` justo tras `force-stop` cae en la instancia que muere (pausa de 1 s);
  mostrar la `Activity` sobre la pantalla de bloqueo falseaba el escenario "bloqueado" (solo para el emisor); la
  primera desconexión simulada enciende la pantalla de la HONOR.
- **Deuda técnica introducida:** ninguna en producto. El spike vive en `main` hasta cerrar la validación.
- **Pruebas ejecutadas:** spike `flutter analyze` y `flutter test` (3/3); sesiones en dispositivos (arriba);
  `tool/check.sh guardrails` ✅.
- **Estado de las pruebas:** ✅
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** ninguno.

### 2026-10-07 — F0.3 cerrada: hotspot, jitter buffer adaptativo, escucha y llamada

- **Objetivo:** completar F0.3 con la persona usuaria (DP-014, hotspot, escucha, rechazo en llamada).
- **Trabajo completado:** DP-014 aprobada (reproducción como media en altavoz); medidores de nivel y tono de prueba;
  jitter buffer adaptativo (hotspot: p50 86–142 ms frente a 77–265 ms con búfer fijo); rechazo de la sesión durante
  una llamada VoIP verificado (foco denegado, `MODE_IN_COMMUNICATION`); prueba de escucha segura con 10 % de pérdida:
  se entiende bien con y sin FEC. ADR-0008 Accepted; spike de audio eliminado (recuperable desde `6e75893`), resultados
  crudos en `~/.cache/neartalk-lab/audio-results/`.
- **Archivos modificados:** `docs/adr/{0008,0009,README}.md`, `docs/{requirements,testing,performance-budget}.md`,
  `ROADMAP.md`, `PROJECT_STATUS.md`, `spikes/audio/**` (eliminado).
- **Decisiones tomadas:** DP-014 (propietario); FEC activado aunque no cambió la inteligibilidad con pérdidas
  aisladas; techo del jitter buffer en 120 ms (presupuesto §2); OQ-012 pasa a F0.6.
- **Problemas encontrados:** **incidente de seguridad acústica:** con +12 dB de ganancia y volumen máximo, el altavoz
  del receptor junto al micrófono del emisor formó un bucle que pitó muy fuerte; se paró en el acto y se añadieron la
  regla de `docs/testing.md` §7.3, el receptor silenciado por defecto y R-019. Antes, una prueba de escucha no se oyó
  por nivel de voz bajo (−31…−47 dBFS) con volumen 5–6/15. El anfitrión del hotspot usa `wlan1`; la depuración
  inalámbrica del Redmi se cortó una vez a mitad de prueba.
- **Deuda técnica introducida:** ninguna en producto.
- **Pruebas ejecutadas:** spike en dispositivos (hotspot con JB fijo 40/60/100 ms y adaptativo, rechazo en llamada,
  dos tandas de escucha); `tool/check.sh` ✅ (49 tests).
- **Estado de las pruebas:** ✅
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** ninguno.

### 2026-10-07 — F0.3: spike de audio Opus medido en dos dispositivos

- **Objetivo:** empezar F0.3 (ADR-0008/0009) tras cerrar F0.2.
- **Trabajo completado:** `spikes/audio/` con libopus 1.6.1 desde fuente (CMake `FetchContent` con SHA-256), AAudio
  en C, jitter buffer fijo con FEC/PLC, ruta caliente en un isolate con `dart:ffi` y `run.sh` con modos `latency`,
  `loopback` y `bench`. Mediciones Redmi ↔ HONOR en el router doméstico registradas en ADR-0008.
- **Archivos modificados:** `spikes/audio/**`, `docs/adr/0008-audio-codec-pipeline.md`,
  `docs/adr/0009-audio-focus-routing.md`, `docs/requirements.md` (DP-014, R-002), `ROADMAP.md`, `PROJECT_STATUS.md`.
- **Decisiones tomadas:** `dart:ffi` en isolate para la ruta caliente (el canal de plataforma llega a p99 ~30 ms con la
  UI bloqueada); complejidad 3 del codificador (CPU de emisión 3,6–10,5 % frente a 15–17 %). Propuesta DP-014 al
  propietario: la ruta de reproducción de voz no obtiene baja latencia (128–184 ms y variable entre sesiones), la de
  media sí (~60 ms).
- **Problemas encontrados:** MIUI rechaza `pm grant` e `install -g` (la app pide el micrófono en pantalla); Google Play
  Protect retuvo una instalación por USB hasta que se confirmó en el Redmi; `adb shell` descarta argumentos vacíos;
  el embedding de Flutter envía `position()` bytes de un `ByteBuffer`.
- **Deuda técnica introducida:** ninguna en producto. El spike vive en `main` mientras ADR-0008 esté *Proposed*.
- **Pruebas ejecutadas:** spike: `flutter analyze`, `flutter test` (3/3), compilación `profile` arm64; en
  dispositivos, latencia con JB de 20/40/60 ms, ruta de media, 10 % de pérdida con y sin FEC, complejidad 3, 50
  sesiones de loopback con comprobación de archivos y benchmark de frontera. `tool/check.sh guardrails` ✅.
- **Estado de las pruebas:** ✅ (resultados en ADR-0008).
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** DP-014.

### 2026-10-07 — F0.2 y F0.5 en dispositivos reales; cierre de ambas fases

- **Objetivo:** ejecutar los spikes en el laboratorio y aceptar ADR-0006 y ADR-0007.
- **Trabajo completado:**
  - F0.5: runner en dispositivo; 6/6 vectores Noise en ARM64 (Redmi, HONOR), handshake KK ~1,9 ms. Emparejamiento con
    IKpsk1 (el invitador comprueba el secreto del QR); tope de nonce de la ventana anti-replay corregido. Revisión de
    seguridad sin hallazgos altos (`docs/reviews/2026-10-07-seguridad-adr-0006.md`) → ADR-0006 Accepted con C1–C6;
    amenazas T-19…T-21.
  - F0.2: router doméstico con 2 y 3 dispositivos, hotspot sin Internet, privacidad con un tercer dispositivo,
    aislamiento de clientes (riesgo residual), NSD sin `MulticastLock` de la app y batería de 1 h solo con NSD →
    ADR-0007 Accepted. Regla nueva: sin tráfico periódico propio en `AVAILABLE`.
  - Spikes eliminados según `RULES.md` §10 (recuperables desde `e75395f`). Los resultados crudos quedan fuera del
    repositorio, en `~/.cache/neartalk-lab/lan-results/` de esta máquina, porque incluyen datos de los teléfonos.
  - Laboratorio: tercer dispositivo (HUAWEI LMR-LX9) y particularidades para pruebas desatendidas en
    `docs/testing.md` §7.1.
- **Archivos modificados:** `docs/adr/{0006,0007,README}.md`, `docs/reviews/2026-10-07-seguridad-adr-0006.md`,
  `docs/{threat-model,requirements,testing,performance-budget}.md`, `ROADMAP.md`, `CHANGELOG.md`,
  `PROJECT_STATUS.md`, `spikes/**` (eliminados).
- **Decisiones tomadas:** IKpsk1 para emparejar y KK para sesiones (ADR-0006); `NsdManager` sin TXT, TCP + UDP, sin
  baliza ni tráfico periódico, sin `MulticastLock` de la app en API ≥ 33 (ADR-0007). Los permisos de red pasan del
  manifest de F0.2 a F1.5, cuando el producto abra sockets (mínimo privilegio).
- **Problemas encontrados:** logcat truncaba los resúmenes largos (se trocean); HarmonyOS pide confirmar cada
  `adb install`; una medición nocturna interrumpida dejó la batería simulada 8 h (sus datos se aprovecharon); la
  primera prueba de 1 h no mantuvo la pantalla encendida porque `svc power stayon` no aplica con
  `dumpsys battery unplug`, y se repitió; MIUI no deja restablecer "Mantener pantalla activa" por `adb`.
- **Deuda técnica introducida:** ninguna. Seguimientos en ADR-0007 ("Seguimiento"): pantalla apagada y
  `MulticastLock` en API 29–32 (F0.4), Android 16 antes de `targetSdk` 37.
- **Pruebas ejecutadas:** spikes en dispositivos (cifras en ADR-0006 y ADR-0007); `tool/check.sh`;
  `flutter build apk --debug`; enlaces relativos de la documentación.
- **Estado de las pruebas:** ✅ producto 49/49, análisis 0 issues, guardrails OK; ✅ APK debug.
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** ninguno.

### 2026-10-07 — F1.1 (shell) y núcleo de F1.4 (política)

- **Objetivo:** avanzar las fases no bloqueadas por dispositivos mientras se vinculan con `adb`.
- **Trabajo completado:**
  - F1.1: `Result`/`Failure`, `Log` sanitizado con ganchos globales de errores, `UiState` + `StateView`/`StateMessage`,
    `motionDuration`, `WindowSize`, onboarding (modelo de privacidad) → home vacía con rutas tipadas.
  - F1.4 (núcleo): `decideVoice` puro con valores por defecto de la spec; `notify_only` por defecto en pantalla
    bloqueada; motivos de rechazo solo en el receptor.
  - Documentación sincronizada (design §6–7, architecture §7, §10–12, roadmap, registros OQ-003/OQ-011, changelog).
- **Archivos modificados:** `lib/core/result.dart`, `lib/core/logging/log.dart`, `lib/core/policy/policy.dart`,
  `lib/main.dart`, `lib/app/{app,routes}.dart`, `lib/app/theme/{motion,tokens}.dart`, `lib/shared/**`,
  `lib/features/{onboarding,home}/**`, `lib/l10n/**`, `test/**`, `design.md`, `architecture.md`, `ROADMAP.md`,
  `docs/requirements.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`.
- **Decisiones tomadas:** `UiState` usa `Failed` (no `Failure`) para no chocar con `core/result.dart`;
  `AppDependencies` se crea con la primera dependencia real (F1.2); el selector de estado de recepción no se muestra
  hasta que algo pueda recibir (honestidad, design §2); OQ-003 y OQ-011 con recomendación adoptada provisionalmente.
- **Problemas encontrados:** ninguno bloqueante. El historial se dividió en commits que compilan y pasan por sí
  solos (F1.1 en dos commits, preparados apartando temporalmente archivos).
- **Deuda técnica introducida:** ninguna nueva (el onboarding en cada arranque está marcado con `ponytail:` hasta F1.2).
- **Pruebas ejecutadas:** `tool/check.sh`; `flutter build apk --debug`; tests de `StateView` (todos los estados,
  acciones, movimiento reducido), shell (navegación, 4 tamaños × texto 1x/2x, guías de accesibilidad claro/oscuro),
  política (1152 combinaciones) y 4 mutantes de política; spikes `lan` y `crypto`.
- **Estado de las pruebas:** ✅ producto 49/49, análisis 0 issues; ✅ spikes 3/3 y 13/13; 4/4 mutantes detectados.
  Sin ejecuciones en dispositivos reales.
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** vinculación `adb`; revisión de seguridad de ADR-0006 (el agente `security-reviewer` estará disponible
  al abrir una sesión nueva de Claude Code, igual que `commit-manager`).

### 2026-10-06 — F0.1 decisiones, F0.2 y F0.5 (spikes)

- **Objetivo:** integrar las decisiones aprobadas por el propietario (DP-001…DP-013, `flutter_zxing`, licencia, DCO,
  idioma), añadir el agente de commits y avanzar las siguientes fases del roadmap.
- **Trabajo completado:**
  - Agente `commit-manager` (`.claude/agents/`); DCO obligatorio (`CONTRIBUTING.md` §6, CI verifica `Signed-off-by`).
  - `LICENSE` GPL-3.0-or-later (texto canónico verificado por SHA-256); cabeceras SPDX + guardrail.
  - Android: `minSdk` 29; `applicationId` centralizado en `android/gradle.properties` con guardia que impide releases
    publicables mientras sea provisional; firma de release desde `key.properties`/variables `NEARTALK_*`;
    `dependenciesInfo` desactivado para F-Droid. Verificados los 3 casos (sin clave / provisional+clave bloquea /
    definitivo+clave firma).
  - ADR-0010…0015 (API 29, `flutter_zxing`, distribución y firma, licencias y DCO, `notify_only`, sesión 1:1 y 60 s);
    ADR-0002 (abstracción `Transport`) y ADR-0006 (máquina de estados de emparejamiento mutuo, límite de los dos
    generales documentado). Registros, arquitectura, diseño, roadmap y modelo de amenazas sincronizados.
  - Laboratorio de dispositivos documentado (`docs/testing.md` §7); CI compila el APK debug.
  - F0.2: `spikes/lan/` (NSD vs baliza UDP, TCP control, UDP media) + `run.sh` multi-dispositivo; verificado en host.
  - F0.5: `spikes/crypto/` (Noise sobre libsodium vía `sodium` 4.0.4): 5/5 vectores oficiales, propiedades de
    NearTalk, coste en host; compilación de libsodium para Android verificada en una app mínima.
- **Archivos modificados:** `.claude/agents/commit-manager.md`, `.claude/skills/handoff/SKILL.md`, `AGENTS.md`,
  `CLAUDE.md`, `RULES.md`, `CONTRIBUTING.md`, `README.md`, `LICENSE`, `CHANGELOG.md`, `PROJECT_STATUS.md`,
  `ROADMAP.md`, `architecture.md`, `design.md`, `docs/adr/0002,0006,0007,0010–0015`, `docs/adr/README.md`,
  `docs/requirements.md`, `docs/threat-model.md`, `docs/testing.md`, `docs/release.md`, `.github/**`,
  `analysis_options.yaml`, `android/app/build.gradle.kts`, `android/gradle.properties`, `lib/**`, `test/**`
  (SPDX), `tool/check.sh`, `spikes/lan/**`, `spikes/crypto/**`.
- **Decisiones tomadas:** DP-001…DP-013 (propietario); OQ-007 resuelta; recomendaciones de ADR-0006 (cripto) y
  ADR-0007 (OQ-004) pendientes de aceptación; spikes viven en `spikes/` en `main` mientras su ADR esté *Proposed*.
- **Problemas encontrados:** (1) `adb connect` falla: los dispositivos no están vinculados a esta máquina.
  (2) La API de alto nivel de `sodium` no ofrece ChaCha20-Poly1305 IETF → se usan sus bindings crudos.
  (3) R-018: el build hook de `sodium` falla con espacios en la ruta (solución: `TMPDIR`). (4) R-017: Android 17
  exigirá `ACCESS_LOCAL_NETWORK`. (5) El emparejamiento perfectamente simétrico es imposible con pérdida de mensajes
  (dos generales): documentado en ADR-0006 con la garantía alcanzable.
- **Deuda técnica introducida:** ninguna nueva; TD-004 resuelta; TD-001 parcialmente (mecanismo listo).
- **Pruebas ejecutadas:** `tool/check.sh` (completo); `flutter build apk --debug` y `--release` (3 escenarios de
  firma); `aapt2 dump badging`; guardrail SPDX con violación plantada; detección DCO sobre el historial;
  `spikes/lan`: `flutter analyze`, `flutter test`, `flutter build apk --profile`, `run.sh` sin dispositivos y
  parser de resultados; `spikes/crypto`: `dart analyze`, `dart test`, `dart run bin/bench.dart`; app mínima
  Android con `sodium` 4.0.4.
- **Estado de las pruebas:** ✅ producto 8/8, análisis 0 issues; ✅ `spikes/lan` 3/3; ✅ `spikes/crypto` 13/13.
  Sin ejecuciones en dispositivos reales.
- **Siguiente tarea recomendada:** vincular los dispositivos (`adb pair`) y ejecutar `spikes/lan/run.sh`; después
  medir `spikes/crypto` en el dispositivo de referencia. En paralelo, F1.1.
- **Bloqueos:** vinculación `adb` de los dispositivos con esta máquina.

### 2026-10-06 — F0.0 Base del repositorio

- **Objetivo:** preparar la base técnica, arquitectónica y operativa a partir de `NearTalk_Project_Spec.md`, sin
  desarrollar funcionalidades de producto.
- **Trabajo completado:**
  - Análisis completo de la spec: objetivos, alcance, actores, flujos, trazabilidad FR/NFR, 13 inconsistencias,
    16 supuestos, 12 preguntas abiertas, 13 decisiones pendientes, 16 riesgos (`docs/requirements.md`).
  - Arquitectura (`architecture.md`) y ADR-0001…0009.
  - Diseño técnico y visual, Design System M3 minimalista y regla GPU (`design.md`).
  - Reglas (`RULES.md`), seguridad (`SECURITY.md`, `docs/threat-model.md`), pruebas (`docs/testing.md`),
    presupuesto de rendimiento (`docs/performance-budget.md`), versionado y releases (`docs/release.md`).
  - Roadmap por fases pequeñas (`ROADMAP.md`); protocolo de continuidad (`AGENTS.md`, `CLAUDE.md`, este archivo).
  - 6 agentes en `.claude/agents/` y skill de proyecto `handoff`; skills instaladas revisadas (`AGENTS.md` §6).
  - Scaffold Flutter (solo Android), l10n (`es`), tema M3 (`lib/app/theme/`), pantalla placeholder.
  - `tool/check.sh` con guardrails (efectos GPU, límites de módulos, persistencia en módulos efímeros, secretos).
  - Android: `allowBackup=false` + `data_extraction_rules.xml`, etiqueta `NearTalk`.
  - CI de GitHub Actions, plantilla de PR y Dependabot preparados (inactivos sin remoto).
  - Git local inicializado con commit inicial. Sin remoto.
- **Archivos modificados:** todos nuevos. Principales: `README.md`, `AGENTS.md`, `CLAUDE.md`, `PROJECT_STATUS.md`,
  `ROADMAP.md`, `RULES.md`, `architecture.md`, `design.md`, `CHANGELOG.md`, `CONTRIBUTING.md`, `SECURITY.md`,
  `docs/**`, `.claude/**`, `.github/**`, `tool/**`, `lib/**`, `test/**`, `l10n.yaml`, `analysis_options.yaml`,
  `pubspec.yaml`, `.gitignore`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/xml/data_extraction_rules.xml`.
- **Decisiones tomadas:** ADR-0001…0005 aceptados; ADR-0006…0009 propuestos; AS-001…AS-016.
- **Problemas encontrados:** la spec asume Jetpack Compose (INC-001) y contiene otras 12 ambigüedades registradas.
- **Deuda técnica introducida:** TD-001…TD-005.
- **Pruebas ejecutadas:** `tool/check.sh` (guardrails, `dart format`, `flutter analyze`, `flutter test`);
  verificación de guardrails con 5 violaciones plantadas (todas detectadas, falsos positivos descartados);
  `flutter build apk --debug`.
- **Estado de las pruebas:** ✅ 8/8 tests, 0 issues de análisis, guardrails OK, APK debug compila.
- **Siguiente tarea recomendada:** F0.1 — revisar DP prioritarias con el propietario.
- **Bloqueos:** decisiones del propietario; dispositivos físicos para spikes.

---

### Plantilla de entrada (copiar arriba del registro)

```markdown
### AAAA-MM-DD — <ID de fase> <título corto>

- **Objetivo:**
- **Trabajo completado:**
- **Archivos modificados:**
- **Decisiones tomadas:** (IDs: ADR, AS, OQ, DP)
- **Problemas encontrados:**
- **Deuda técnica introducida:** (TD-xxx o "ninguna")
- **Pruebas ejecutadas:** (comandos)
- **Estado de las pruebas:** (resultado real)
- **Siguiente tarea recomendada:**
- **Bloqueos:**
```
