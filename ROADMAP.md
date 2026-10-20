# Roadmap de NearTalk

> Fases pequeñas, cada una cerrable y retomable de forma independiente. Estado vivo en `PROJECT_STATUS.md`.
> Mapeo con la spec §18: F0 = "Fase 0", F1 = "Fase 1 / MVP P0", F2 = "Fase 2 / P1", F3 = "Fase 3 / P2–P3".
>
> Una fase está **completada** cuando: sus criterios de aceptación se cumplen, `tool/check.sh` pasa, la
> documentación requerida está actualizada y `PROJECT_STATUS.md` registra el cierre. Las tareas usan
> casillas `[ ]`/`[x]` que se marcan al completarse.

## Vista general

| Fase | Nombre | Depende de | Versión al cerrar |
|---|---|---|---|
| F0.0 | Base del repositorio | — | 0.0.1 |
| F0.1 | Cierre de decisiones de producto ✅ | F0.0 | — |
| F0.2 | Spike: descubrimiento LAN y canal de control ✅ | F0.0 | — |
| F0.3 | Spike: audio Opus en vivo y latencia ✅ | F0.2 | — |
| F0.4 | Spike: recepción en segundo plano ✅ | F0.3 | — |
| F0.5 | Spike: criptografía y emparejamiento ✅ | F0.0 | — |
| F0.6 | Especificación del protocolo v1 ✅ | F0.2–F0.5 | 0.0.2 |
| F1.1 | Shell de app y Design System base 🟡 | F0.1 | — |
| F1.2 | Identidad local y almacenamiento seguro | F0.5, F1.1 | — |
| F1.3 | Emparejamiento QR mutuo ✅ | F1.2, F0.6 | — |
| F1.4 | Motor de política, estados de recepción, bloqueo 🟡 | F1.1 | — |
| F1.5 | Descubrimiento LAN de pares emparejados | F1.3, F0.6 | — |
| F1.6 | Canal seguro y sesión PTT (plano de control) | F1.4, F1.5 | — |
| F1.7 | Audio y PTT 1:1 de extremo a extremo | F1.6 | — |
| F1.8 | Servicio foreground y notificación persistente | F1.7 | — |
| F1.9 | Endurecimiento, verificación y demo P0 | F1.1–F1.8 | **0.1.0** |
| F2.1 | Favoritos y permisos de pantalla bloqueada ✅ | F1.9 | — |
| F2.2 | Rutas de salida y foco de audio | F1.9 | — |
| F2.3 | Zumbido con cuotas | F2.1 | — |
| F2.4 | Bloqueo y silencio desde la notificación | F1.9 | — |
| F2.5 | Hotspot local | F1.9 | — |
| F2.6 | Modo público de emergencia | F1.9 | — |
| F2.7 | Perfil de audio y transporte de emergencia | F2.6 | **0.2.0** |
| F3.x | Extensiones P2/P3 (se detallan al iniciar) | F2.7 | 0.3+ |

F0.2/F0.5 pueden avanzar en paralelo. DP-002 (`applicationId` definitivo) sigue siendo bloqueo obligatorio de F1.9.

---

## Fase 0 — Decisiones y spikes

### F0.0 — Base del repositorio ✅

- **Objetivo:** dejar el repositorio listo para desarrollo ordenado entre sesiones y agentes.
- **Alcance:** documentación, reglas, arquitectura, diseño, scaffold Flutter, tema base, validación, Git local.
- **Entregables:** `README.md`, `AGENTS.md`, `CLAUDE.md`, `PROJECT_STATUS.md`, `ROADMAP.md`, `RULES.md`, `architecture.md`, `design.md`, `CHANGELOG.md`, `CONTRIBUTING.md`, `SECURITY.md`, `docs/**`, `.claude/**`, `.github/**`, `tool/check.sh`, `lib/app/theme/**`, tests base, commit inicial.
- **Dependencias:** ninguna.
- **Tareas:**
  - [x] Analizar spec y crear registros (`docs/requirements.md`).
  - [x] Arquitectura, ADR-0001…0009, diseño y Design System base.
  - [x] Reglas, seguridad, pruebas, rendimiento, releases.
  - [x] Agentes y skill de handoff.
  - [x] Scaffold Flutter (Android), l10n, tema M3, guardrails, CI preparado.
  - [x] Git local con commit inicial.
- **Criterios de aceptación:** `tool/check.sh` verde; `flutter build apk --debug` compila; documentos consistentes entre sí.
- **Pruebas:** arranque de app (claro/oscuro, texto 200 %), contraste de colores de estado, guardrails verificados con violaciones de prueba.
- **Riesgos:** R-014.
- **Documentación requerida:** toda la listada en entregables.
- **Completada cuando:** commit inicial creado y `PROJECT_STATUS.md` registra la sesión.

### F0.1 — Cierre de decisiones de producto ✅

- **Objetivo:** que el propietario resuelva las decisiones que bloquean builds distribuibles y el protocolo.
- **Alcance:** DP-001…DP-013 de `docs/requirements.md` §7 (prioridad: DP-002, DP-003, DP-006, DP-007, DP-009, DP-013); validar AS-001…AS-016.
- **Entregables:** registros actualizados; `LICENSE` si DP-003 se decide; `applicationId` final si DP-002 se decide.
- **Dependencias:** F0.0.
- **Tareas:**
  - [x] Revisar con el propietario cada DP con su recomendación (aprobadas el 2026-10-06).
  - [x] Registrar decisiones (ADR-0010…0015, actualizaciones de ADR-0002 y ADR-0006).
  - [x] Aplicar cambios mecánicos: `LICENSE` GPL-3.0-or-later, SPDX, DCO, `minSdk` 29, `applicationId`
    centralizado con guardia de publicación. El ID definitivo queda pendiente por diseño (DP-002 → F1.9).
- **Criterios de aceptación:** ninguna DP marcada "necesaria antes de F0.x/F1.1" queda abierta.
- **Pruebas:** `tool/check.sh` y `flutter build apk --debug` tras cambiar package ID.
- **Riesgos:** decisiones tardías bloquean F1.9.
- **Documentación requerida:** `docs/requirements.md`, `PROJECT_STATUS.md`, ADRs.
- **Completada cuando:** registro actualizado y cambios aplicados.

### F0.2 — Spike: descubrimiento LAN y canal de control

- **Objetivo:** validar ADR-0007 (descubrimiento privado y planos de transporte).
- **Alcance:** prototipo desechable en `spikes/lan/` (`RULES.md` §10); NSD nativo (canal de plataforma simple, sin Pigeon en un spike) comparado con baliza UDP broadcast; TCP+UDP; todos los dispositivos del laboratorio.
- **Entregables:** ADR-0007 Accepted (o reemplazado) con mediciones; procedimiento de dos dispositivos detallado; filas de permisos de red en `docs/threat-model.md` §5 (se añaden al manifest en F1.5, cuando el producto abra sockets: mínimo privilegio).
- **Dependencias:** F0.0; laboratorio de dispositivos emparejado con `adb` (`docs/testing.md` §7).
- **Tareas:**
  - [x] Elegir dispositivo de referencia (AS-014): HONOR ELN-W09, provisional.
  - [x] Prototipo NSD anunciar/descubrir con nombre aleatorio (`spikes/lan/`), comparado con baliza UDP.
  - [x] Intercambio de mensajes de control TCP y datagramas UDP (verificado en host por loopback).
  - [x] Pruebas en router doméstico y en hotspot sin Internet (2026-10-07, ADR-0007).
  - [x] Tercer dispositivo no emparejado: solo ve nombres aleatorios sin TXT (privacidad, OQ-004).
  - [x] Aislamiento de clientes: sin red de prueba; comportamiento documentado y riesgo residual aceptado (R-005).
  - [x] Batería 1 h con solo NSD y sin `MulticastLock` de la app (2026-10-07, ADR-0007).
  - Android 16 (R-017): aplazado a la subida de `targetSdk` 37 (ningún dispositivo del laboratorio lo tiene).
  - [x] Investigación de OQ-004 (presencia privada) — análisis en ADR-0007; cierre en F0.6.
  - [x] Añadir `flutter build apk --debug` a CI.
- **Criterios de aceptación:** los de ADR-0007.
- **Pruebas:** 20 intentos de descubrimiento; batería 1 h.
- **Riesgos:** R-005, R-016.
- **Documentación requerida:** ADR-0007, `docs/testing.md` §7, `PROJECT_STATUS.md`.
- **Completada cuando:** ADR-0007 deja de estar *Proposed*.

### F0.3 — Spike: audio Opus en vivo y latencia

- **Objetivo:** validar ADR-0008 y ADR-0009 (codec, E/S, frontera Dart↔nativo, foco).
- **Alcance:** captura → Opus → UDP (sin cifrar aún, red de prueba aislada) → reproducción entre dos dispositivos.
- **Entregables:** ADR-0008 Accepted, ADR-0009 parcial; presupuesto §2 calibrado.
- **Dependencias:** F0.2.
- **Tareas:**
  - [x] Integrar libopus (NDK, desde fuente) — `spikes/audio/`. MediaCodec descartado sin medir: no expone el FEC en banda ni la ocultación por trama que necesita el jitter buffer.
  - [x] Medir latencia boca-oído p50/p95 y comparar los dos mecanismos de frontera (2026-10-07, ADR-0008).
  - [x] DP-014: reproducción como media en altavoz (aprobada el 2026-10-07).
  - [x] Repetición en hotspot: con jitter buffer adaptativo, p50 86–142 ms y ≤ 0,4 % de tardíos (2026-10-07).
  - [x] Pérdida simulada 10 %; FEC: se entiende bien con y sin FEC; FEC recupera el 88–91 % de las tramas (2026-10-07).
  - [x] Foco de audio y rechazo durante llamada VoIP (Redmi, 2026-10-07, ADR-0009); falta en la HONOR.
  - [x] Inspección de archivos tras 50 sesiones (ningún archivo de audio, 2026-10-07).
  - OQ-012 (dos direcciones simultáneas / eco): trasladada a F0.6, con el riesgo de acoplamiento entre dispositivos (R-019).
- **Criterios de aceptación:** los de ADR-0008.
- **Pruebas:** procedimiento de latencia (`docs/testing.md` §7).
- **Riesgos:** R-002.
- **Documentación requerida:** ADR-0008/0009, `docs/performance-budget.md`.
- **Completada cuando:** ADR-0008 Accepted.

### F0.4 — Spike: recepción en segundo plano

- **Objetivo:** validar ADR-0002 (engine de ámbito de aplicación + servicio foreground).
- **Alcance:** servicio foreground con tipos adecuados, engine cacheado, pantalla bloqueada, app deslizada, muerte de proceso, fabricantes.
- **Entregables:** ADR-0002 confirmado o reemplazado; tipos de FGS y permisos decididos; evidencia sobre API 26 solo si aporta valor (ADR-0010).
- **Dependencias:** F0.3.
- **Tareas:**
  - [x] Engine cacheado en `Application` + servicio que lo mantiene (`spikes/background/`, 2026-10-07).
  - [x] Prueba de 30 min bloqueado y app fuera de recientes: 18/19 sesiones ≤ 1 s en HONOR y Redmi (ADR-0002).
  - [x] Muerte de proceso y reinicio conservador (2–2,4 s; sin reanudar audio; 30 min de penalización tras dos caídas).
  - [x] Noche en `AVAILABLE`: la app gasta ~0,02 % por 8 h (HONOR); MIUI (`OneKeyClean`) y MagicOS (`iAware LowMem`) matan el servicio → degradación en F1.8 (ADR-0002).
  - [x] Descubrimiento y visibilidad NSD con pantalla apagada: sí en API 33, no fiable en API 31 aun con
        `MulticastLock` → unicast a la última IP conocida (ADR-0007). Falta un dispositivo sin servicios de Google.
  - [x] Probar al menos un fabricante con ahorro agresivo: Redmi/MIUI, deslizado a mano, 7/7 sesiones.
- **Criterios de aceptación:** los de ADR-0002 §Validación.
- **Pruebas:** manuales documentadas con dispositivo/versión.
- **Riesgos:** R-001, R-003, R-004, R-011.
- **Documentación requerida:** ADR-0002, `docs/performance-budget.md` §5, `docs/threat-model.md` §5.
- **Completada cuando:** ADR-0002 deja de tener validación pendiente.

### F0.5 — Spike: criptografía y emparejamiento ✅

- **Objetivo:** cerrar ADR-0006.
- **Alcance:** evaluar bibliotecas; prototipo de handshake y AEAD con vectores; boceto del emparejamiento mutuo; envoltura de clave con Keystore.
- **Entregables:** ADR-0006 Accepted; dependencia cripto añadida con su evaluación (`RULES.md` §6).
- **Dependencias:** F0.0.
- **Tareas:**
  - [x] Matriz de evaluación (licencia, auditoría, mantenimiento, tamaño, F-Droid) — ADR-0006.
  - [x] Handshake + AEAD + anti-replay con vectores oficiales — `spikes/crypto/` (5/5 vectores, host).
  - [x] Medir costes en dispositivo de referencia (handshake 1,9 ms, frame 6 µs; 5/5 vectores en ARM64).
  - [x] Diseñar flujo de emparejamiento (DP-006): máquina de estados en ADR-0006; IKpsk1 con el secreto del QR. Formato de SAS → F0.6 (15 dígitos, `docs/protocol/v1.md` §4.4).
  - [x] Revisión `security-reviewer` (2026-10-07): sin hallazgos altos; condiciones C1–C6 en ADR-0006; informe en `docs/reviews/`.
- **Criterios de aceptación:** los de ADR-0006.
- **Pruebas:** vectores de prueba; entradas manipuladas rechazadas.
- **Riesgos:** R-006.
- **Documentación requerida:** ADR-0006, `docs/threat-model.md`.
- **Completada cuando:** ADR-0006 Accepted. ✅ 2026-10-07.

### F0.6 — Especificación del protocolo v1 ✅

- **Objetivo:** wire format versionado y máquinas de estado escritas antes del código de producción (spec §18 F0.3).
- **Alcance:** sobre común, mensajes de control (handshake, solicitud/aceptación/rechazo/cierre de sesión, Zumbido, presencia), frames de voz, códigos de error, timeouts, versionado, límites.
- **Entregables:** `docs/protocol/v1.md` (sesiones 1:1, ADR-0015; emparejamiento, ADR-0006; semántica de `notify_only`, OQ-002); vectores de prueba en `test/fixtures/protocol/`; OQ-012 resuelta.
- **Dependencias:** F0.2–F0.5.
- **Tareas:**
  - [x] Redactar especificación y diagramas de estado (`docs/protocol/v1.md`, borrador 2026-10-09).
  - [x] Definir vectores (válidos e inválidos): `test/fixtures/protocol/v1/`, generados por `tool/protocol_vectors.py`.
  - [x] Revisión `architect` + `security-reviewer` (2026-10-09; [informe](docs/reviews/2026-10-09-protocolo-v1.md)); hallazgos integrados en la revisión 2; su verificación, en la revisión 3.
  - [x] Aprobación del propietario y versión `0.0.2` (2026-10-09).
- **Criterios de aceptación:** un implementador puede escribir el codec sin preguntar; cubre NFR-004/006.
- **Pruebas:** revisión cruzada; vectores consistentes.
- **Riesgos:** R-006.
- **Documentación requerida:** `docs/protocol/v1.md`, `architecture.md` §9.
- **Completada cuando:** especificación aprobada y versión `0.0.2`. ✅ 2026-10-09.

---

## Fase 1 — MVP local P0 (→ v0.1.0)

Plantilla común para F1.x: cada tarea con tests; `tool/check.sh` verde; widget tests con guías de accesibilidad
para cada pantalla nueva; `PROJECT_STATUS.md` y `CHANGELOG.md` actualizados.

### F1.1 — Shell de app y Design System base 🟡

- **Objetivo:** estructura navegable y piezas de UI comunes antes de las features.
- **Alcance:** `routes.dart`, `AppDependencies`, `UiState`, `Result`/`Failure`, `Log`, `StateView`, helper de movimiento reducido, layout adaptativo base, onboarding mínimo (explicación de privacidad).
- **Entregables:** código en `lib/app`, `lib/shared`, `lib/core/logging`; tests.
- **Dependencias:** F0.1 ✅.
- **Criterios de aceptación:** navegación entre pantallas placeholder; `StateView` cubre todos los `UiState`; layouts verificados en 4 tamaños y texto 200 %.
- **Pruebas:** widget + accesibilidad.
- **Riesgos:** sobreconstruir el shell → solo lo que F1.2–F1.4 usarán.
- **Documentación requerida:** `design.md` §5–6 si cambian contratos.
- **Tareas:**
  - [x] `Result`/`Failure` (`lib/core/result.dart`) y `Log` con ganchos de errores globales.
  - [x] `UiState` + `StateView`/`StateMessage`, `motionDuration`, `WindowSize`, `maxContentWidth`.
  - [x] Onboarding (modelo de privacidad) → Home vacía; rutas tipadas en `lib/app/routes.dart`.
  - [x] Tests: todos los `UiState`, movimiento reducido, navegación, 4 tamaños × texto 1x/2x, guías de accesibilidad claro/oscuro.
  - [ ] Revisión visual en el laboratorio (teléfono pequeño, tablet, TalkBack) y revisión `design-system`. Hecha en el cierre del MVP 1 sobre capturas renderizadas con fuentes reales (claro/oscuro, 200 %, horizontal); falta la pasada en dispositivo con TalkBack (TD-019).
  - `AppDependencies` se pospone a F1.3 (primera dependencia que usa la UI); el onboarding se muestra en cada arranque hasta que F1.3 persista que se vio.
- **Completada cuando:** criterios cumplidos y revisión `design-system`.

### F1.2 — Identidad local y almacenamiento seguro (FR-001 parcial) ✅

- **Objetivo:** cada instalación tiene identidad persistente protegida.
- **Alcance:** generación de claves (ADR-0006), envoltura con Keystore (AS-005), almacén local de contactos/ajustes con `schemaVersion` y escritura atómica (decisión de tecnología aquí, ADR si es estructural). Integrar `sodium` 4.0.4 con versión exacta, verificación del SHA-256 del tarball y `TMPDIR` automático en `tool/check.sh` (R-018). Cumplir las puertas de promoción de ADR-0006 para el código que se mueva a `lib/core/crypto`.
- **Dependencias:** F0.5, F1.1.
- **Criterios de aceptación:** la identidad sobrevive a reinicios; no aparece en backups; la privada nunca sale sin cifrar.
- **Pruebas:** unit (repositorio con `Keystore` en memoria); dispositivo (reinicio, `adb backup` vacío).
- **Riesgos:** R-006.
- **Documentación requerida:** `architecture.md` §8, ADR si aplica.
- **Tareas:**
  - [x] `sodium` 4.0.4 exacto, SHA-256 de libsodium y `TMPDIR` automático en `tool/check.sh`.
  - [x] `lib/core/crypto` con las puertas de ADR-0006 (Noise KK/IKpsk1, claves por canal, ventana) y los vectores de
    Noise, handshake, claves, SAS y tramas.
  - [x] Identidad y almacén envuelto por el Keystore (ADR-0016, Accepted).
  - [x] Validación en el Redmi Note 9S: Keystore real, reinicio del proceso, copia de seguridad rechazada, vector de
    sesión en ARM.
  - [x] Revisiones `security-reviewer` ([informe](docs/reviews/2026-10-09-seguridad-f1.2.md)) y `code-reviewer`.
- **Completada cuando:** revisión `security-reviewer`. ✅ 2026-10-09.

### F1.3 — Emparejamiento QR mutuo (FR-001) ✅

- **Alcance:** mostrar y escanear QR con `flutter_zxing` encapsulado en dos widgets (ADR-0011; `FLAG_SECURE` al mostrar), validar payload en `core`, canal de retorno, máquina de estados de emparejamiento mutuo (ADR-0006, DP-006), huella/SAS en ambos, política inicial conservadora con `notify_only` (spec §5, ADR-0014), alias saneado (OQ-010), guardrail de importación de `flutter_zxing`.
- **Dependencias:** F1.2, F0.6.
- **Criterios de aceptación:** dos dispositivos se emparejan sin Internet; QR caducado/reutilizado/malformado rechazado; sin confirmación mutua no hay voz.
- **Pruebas:** unit del parser; widget del flujo; dos dispositivos.
- **Riesgos:** R-010.
- **Documentación requerida:** `docs/threat-model.md` (T-07, T-11), permiso `CAMERA`.
- **Tareas:**
  - [x] Lector del QR y de los mensajes del protocolo, con los vectores de `qr.json`, `prologue.json` y `control.json`.
  - [x] Transporte TCP con tramas, motor de emparejamiento y máquina de estados mutua (SAS, `pending`, `ack_h`).
  - [x] Widgets de QR con `flutter_zxing` (ADR-0011), `FLAG_SECURE`, guardrail de importación y manifest reducido.
  - [x] Pantallas, lista de contactos, alias editable, onboarding persistido y recuperación del almacén (T-34).
  - [x] Pruebas: sockets reales, widgets en 4 tamaños y con TalkBack, y dos teléfonos (`tool/two_device_pairing.sh`).
  - [x] Revisiones `security-reviewer` y `code-reviewer` ([informe](docs/reviews/2026-10-12-revision-f1.3.md)).
  - [ ] Pendiente de dispositivos: lectura de cada QR con la cámara en los 3 teléfonos y la tablet (ADR-0011).
- **Completada cuando:** criterios cumplidos y revisiones sin hallazgos altos abiertos. ✅ 2026-10-12.

### F1.4 — Motor de política, estados de recepción y bloqueo (FR-004, FR-007) ✅

- **Alcance:** `PolicyEngine.decide` (`architecture.md` §10), `ReceiveState` (`AVAILABLE`/`DND`/`OFFLINE`), `ReceiveStateSelector`, lista de contactos, bloquear/revocar; resolver OQ-001, OQ-003.
- **Dependencias:** F1.1 (puede avanzar en paralelo con F1.2/F1.3 usando contactos de prueba).
- **Criterios de aceptación:** tabla exhaustiva de política verde; bloqueo inmediato; DND sin bypass.
- **Pruebas:** pruebas obligatorias de `docs/testing.md` §3 (DND, bloqueo).
- **Riesgos:** R-008.
- **Documentación requerida:** `docs/requirements.md` (OQ resueltas).
- **Progreso:**
  - [x] `decideVoice` puro (`lib/core/policy/policy.dart`) con `ContactPolicy` por defecto de la spec; 1152 combinaciones probadas y 4 mutantes detectados (2026-10-07).
  - [x] Estado de recepción persistido y `ReceiveStateSelector` (integrado con `SettingsRepository` de F1.2; degrada a offline sin red; soporte accesible 200 % de texto).
  - [x] Lista de contactos, bloquear/revocar con precedencia absoluta, favoritos, edición modal M3 de permisos y eliminar localmente (OQ-013), con persistencia y confirmación destructiva.
- **Completada cuando:** criterios cumplidos y pruebas verdes. ✅ 2026-10-12.

### F1.5 — Descubrimiento LAN de pares emparejados (FR-002) ✅

- **Alcance:** implementación productiva de ADR-0007 en `core/transport` + nativo; presencia privada (OQ-004); detección de red sin peer-to-peer; permisos de red en el manifest (`docs/threat-model.md` §5).
- **Dependencias:** F1.3, F0.6.
- **Criterios de aceptación:** pares emparejados se ven en < 3 s; un tercero no identifica a nadie; estado `Offline` mostrado sin Wi-Fi.
- **Pruebas:** unit con transporte en memoria; dos/tres dispositivos.
- **Riesgos:** R-005.
- **Progreso:**
  - [x] Canal nativo Android `NsdChannel.kt` con `NsdManager`, registro/resolución y cola secuencial para APIs anteriores a 34 (ADR-0007).
  - [x] Abstracción `NsdPlatform` y eventos tipados en `lib/core/platform/nsd.dart`.
  - [x] `LanPeerDiscovery` (`lib/core/transport/discovery.dart`) con generación aleatoria de nombre de instancia `nt-<8hex>` por arranque, sincronización con `ReceiveState`, filtrado de subred local `inLocalSubnet` (T-29) e ignorado de instancias propias.
  - [x] Detección de sospecha de aislamiento de clientes AP tras 10 s sin pares en Wi-Fi (ADR-0007, R-005) y banner de advertencia en `HomeScreen`.
  - [x] Presencia privada bilateral con Noise KK sobre TCP (`lib/core/transport/presence.dart`, OQ-004, FR-002) con respuesta de estado (`hsSession2` + `STATUS`) para contactos conocidos, silencio temporal (250 ms ± 50 ms) para extraños (protocolo v1 §7.2) y sondeo periódico a pares descubiertos y última IP conocida (R-020).
  - [x] Indicador de presencia en `ContactTile` ("En red local" / "Favorito · En red local") e integración reactiva en `HomeScreen`.
  - [x] Dobles en memoria `MemoryPeerDiscovery` y `MemoryPresenceManager` para suites de tests herméticas y deterministas.
- **Completada cuando:** criterios cumplidos y pruebas verdes. ✅ 2026-10-12.

### F1.6 — Canal seguro y sesión PTT, plano de control (FR-003 parcial) ✅

- **Alcance:** `SecureChannel` (Noise KK, reglas C1–C2 de ADR-0006: contador en el emisor, cabecera en el AD, mensaje 1 no confiable, límite de tasa antes de DH), codec de protocolo v1, `SessionManager` (solicitud, aceptación, rechazo, cierre, timeouts), integración con `PolicyEngine`, estados de UI `Conectando`/`No disponible`.
- **Dependencias:** F1.4, F1.5.
- **Criterios de aceptación:** sesiones aceptadas/rechazadas según política; anti-replay; versión incompatible rechazada explícitamente.
- **Pruebas:** obligatorias de anti-replay y versión; vectores del protocolo.
- **Riesgos:** R-006.
- **Progreso:**
  - [x] Máquina de estados de sesión PTT (`SessionManager`, `SessionState`: `SessionIdle`, `SessionConnecting`, `SessionTalking`, `SessionReceiving`, `SessionAsking`, `SessionUnavailable`) en `lib/core/session/session.dart`.
  - [x] Implementación completa de `LanSessionManager` como iniciador y receptor con Noise KK sobre TCP, timeouts estandarizados (12 s en conexión, 3 s de vivacidad, 10 s para decisiones `AskReceiver`, límite máximo de transmisión configurable a 60 s según ADR-0015) y emisión periódica de `RxReport`.
  - [x] Memoria efímera `EphemeralMemory` en RAM con poda TTL (10 min) y capacidad FIFO (256 claves) para prevenir repetición de clave efímera `e` (C2 de ADR-0006).
  - [x] Cuotas de atención por identidad `IdentityQuotas` (máx 10/min, 60/10 min según AS-020) para solicitudes `AskReceiver` y `NotifyOnly`.
  - [x] Cierre silencioso ante versiones incompatibles de cable (`version != 1`) y rechazo estricto anti-replay.
  - [x] Integración con `PolicyEngine` para evaluación automática de políticas por contacto y rechazo indistinguible a no disponible (DP-015).
  - [x] Dobles en memoria `MemorySessionManager` e inyección de dependencias en `AppDependencies`.
  - [x] Suite de 10 pruebas unitarias y de integración en `test/core/session/session_test.dart` y validación completa del árbol con `tool/check.sh` (432 tests verdes).
- **Completada cuando:** criterios cumplidos y pruebas verdes. ✅ 2026-10-12.

### F1.7 — Audio y PTT 1:1 de extremo a extremo (FR-003, FR-005) ✅

- **Alcance:** `AudioService` nativo productivo (ADR-0008), `PttButton`, permiso de micrófono contextual, límite de 60 s configurable en ambos extremos (ADR-0015), alternativa accesible (OQ-008), único camino de cierre que libera audio, foco, locks y red.
- **Dependencias:** F1.6.
- **Criterios de aceptación:** voz en vivo dentro del presupuesto de latencia; al terminar no hay archivo ni control para reproducir.
- **Pruebas:** dos dispositivos; inspección de persistencia; widget del PTT.
- **Riesgos:** R-002, R-007, R-013.
- **Progreso:**
  - [x] Motor de audio nativo C (`ntaudio.c`) integrado con AAudio y `libopus` 1.6.1 (CBR 24 kbps, padding RFC 6716 §3.2.5 a tamaño fijo $S=60$ bytes, FEC in-band, jitter buffer adaptativo 40–120 ms, soft limiter y PLC).
  - [x] Integración de CMake en `build.gradle.kts` con descarga e integridad verificada de `opus-1.6.1.tar.gz` (SHA-256 fijado) y enlace FFI Dart en `lib/core/audio/native_audio.dart`.
  - [x] Abstracción de audio `AudioService`, implementación nativa `PlatformAudioService` en isolate dedicado Dart y dobles en memoria `MemoryAudioService` sin persistencia (INV-001, ADR-0005).
  - [x] Transporte seguro de media sobre UDP (`MediaSender` y `MediaReceiver` en `lib/core/transport/media_transport.dart`): cifrado ChaCha20-Poly1305 con AD de cabecera de 14 bytes, anti-replay con ventana deslizante de 128 counters, tasa máxima de 2000 dgram/s sin autenticar y 150 dgram/s autenticados, y corte `TX_STOP` ante umbral de 50 violaciones en 5 s.
  - [x] Integración en `LanSessionManager`: derivación de `mediaI2R` en el handshake bilateral Noise KK, apertura de socket UDP en puerto negociado, envío de paquetes Opus de 60 bytes en `SessionTalking`, recepción/reproducción en `SessionReceiving`, reporte continuo `RxReport` con pérdidas reales por mil y camino unificado de cierre `stopTransmission()` que limpia sockets, isolates y streams de audio.
  - [x] Componente de interfaz `PttButton` ($\ge 120$ dp, press-and-hold y alternativa accesible tap-to-talk OQ-008, cronómetro tabular de 60 s con corte automático DP-007 / ADR-0015, semántica TalkBack completa).
  - [x] Integración en `HomeScreen`: anclado ergonómico en la zona inferior del pulgar, selección de contacto, diálogo de rationale antes de solicitar permiso de micrófono `RECORD_AUDIO` (`PermissionRationaleDialog`, spec §12, design.md §5), e indicador visual de voz entrante con nombre de contacto.
  - [x] Canal nativo `DeviceChannel.kt` para comprobación y solicitud de permiso de micrófono sin dependencias externas pesadas.
  - [x] Suite completa de pruebas unitarias y de widgets (`audio_service_test.dart`, `media_transport_test.dart`, `session_media_test.dart`, `ptt_button_test.dart`, `home_screen_ptt_test.dart`), 447 tests verdes al 100%, y verificación en dispositivos físicos (Redmi Note 9S y Honor ELN-W09).
- **Completada cuando:** criterios cumplidos y pruebas verdes. ✅ 2026-10-12.

### Refinamiento visual posterior al MVP 1 (solicitud del propietario, 2026-10-20)

- [x] Tema M3 neutro/teal, contactos tonales y recepción 2×2 adaptativa.
- [x] PTT inferior: reposo sin animación, conexión, transmisión con RMS real y recepción audible índigo;
      preservar solicitudes, recepción silenciosa, límite de sesión y TalkBack.
- [x] Medidor local 25 Hz sobre la captura existente, sin otro micrófono ni cambios en protocolo/codec.
- [ ] Validar amplitud con voz real y perfilar UI/CPU en Android (TD-028; requiere dispositivo conectado).

### F1.8 — Servicio foreground y notificación persistente (FR-006, FR-004) ✅

- **Alcance:** servicio según F0.4, notificación con `No molestar` y `Desconectar` (`PendingIntent` inmutables), visibilidad en pantalla bloqueada (OQ-009), DND del sistema (OQ-011), degradación segura comunicada (spec §12): detectar al abrir la app que el sistema la detuvo (`ApplicationExitInfo`, API 30+) y guiar a las exenciones de cada fabricante (ADR-0002).
- **Dependencias:** F1.7.
- **Criterios de aceptación:** desconectar en un toque desde la notificación; recepción con pantalla bloqueada donde el dispositivo lo sostiene; mensaje claro donde no.
- **Pruebas:** dispositivos de ≥ 2 fabricantes; una noche completa por fabricante con las exenciones de la guía aplicadas (MIUI y MagicOS mataron el servicio sin ellas en F0.4).
- **Riesgos:** R-001, R-003, R-004.
- **Progreso:**
  - [x] `NearTalkApplication.kt` con inicialización y caché de `FlutterEngine` ("core") de ámbito de proceso (ADR-0002) para ejecución continua sin `Activity`.
  - [x] `ForegroundService.kt` nativo en Android con tipo `mediaPlayback`, canal silencioso de baja prioridad, `PendingIntent` inmutables para acciones rápidas "No molestar" y "Desconectar", y versión pública genérica para pantalla bloqueada (OQ-009).
  - [x] `NotificationActionReceiver.kt` despachando acciones directas de la notificación a Dart para conmutación inmediata de `ReceiveState` a `doNotDisturb` o `offline`.
  - [x] `ForegroundServiceChannel.kt` con lectura de DND del sistema Android (`NotificationManager.currentInterruptionFilter`, OQ-011), estado de bloqueo de pantalla (`KeyguardManager.isKeyguardLocked`, ADR-0014), consulta de paradas agresivas (`ApplicationExitInfo`, API 30+, spec §12) y lanzamiento de ajustes de batería (`Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS`).
  - [x] Abstracción `ForegroundPlatform` (`lib/core/platform/foreground_service.dart`) con sincronización reactiva en `AppDependencies` según `ReceiveState` y dobles herméticos `MemoryForegroundPlatform`.
  - [x] Banner M3 de degradación segura en `HomeScreen` con detección de paradas por el sistema/fabricante, hora del evento y acceso a ajustes de batería.
  - [x] Solicitud contextual de permiso de notificación `POST_NOTIFICATIONS` (Android 13+, API 33+) con diálogo explicativo (`PermissionRationaleDialog`) antes de activar el servicio.
  - [x] Verificación física en hardware real en Redmi Note 9S (Android 12/MIUI) y Honor ELN-W09 (Android 13/MagicOS) pasando la suite de integración `integration_test/foreground_service_test.dart`.
- **Completada cuando:** criterios cumplidos y pruebas verdes. ✅ 2026-10-12.

### F1.9 — Endurecimiento, verificación y demo P0 → v0.1.0 🟡

- **Alcance:** criterios P0 de spec §17 (AS-003), test de inspección de persistencia, perfilado contra presupuesto, revisión de seguridad completa, clave de release fuera del repo (TD-001), workflow de GitHub Releases (ADR-0012), release `v0.1.0`.
- **Bloqueo de publicación (DP-002 pospuesta por el propietario hasta el final del proyecto, 2026-10-20; no bloquea el desarrollo F2/F3):** `applicationId` definitivo bajo un namespace verificablemente controlado y `neartalk.applicationIdProvisional=false` (DP-002, ADR-0012). Sin esto no hay publicación.
- **Criterios de aceptación:** todos los criterios P0 de spec §17 demostrados en dos dispositivos sin Internet.
- **Pruebas:** checklist de `docs/release.md` §4.
- **Documentación requerida:** `CHANGELOG.md` `[0.1.0]`, `PROJECT_STATUS.md`, `README.md` (estado).
- **Progreso:**
  - [x] Test de persistencia cero de audio (INV-001, ADR-0005) en `test/core/storage/zero_audio_persistence_test.dart` verificando que ningún archivo de audio se crea en disco.
  - [x] Inspección de almacenamiento en dispositivos físicos reales (`adb shell run-as org.neartalk.neartalk find . -type f`): 0 archivos de audio, 0 trazas de audio en logcat en Redmi Note 9S y Honor ELN-W09.
  - [x] Test de UI de cero reproducción (INV-002) en `test/features/zero_audio_ui_test.dart` asegurando ausencia de controles de reproducción diferida o persistencia visual en todos los estados.
  - [x] Test de auditoría automatizada del AndroidManifest (TD-013, T-09, T-35) en `test/android/manifest_audit_test.dart` validando componentes estrictamente no exportados y lista blanca de permisos.
  - [x] Suite completa verde en `tool/check.sh` con 468 tests automatizados pasando al 100%, 0 errores de análisis y formato limpio.
  - [x] Suite de integración en hardware real ejecutada y aprobada al 100% en Redmi Note 9S (Android 12) y Honor ELN-W09 (Android 13).
  - [x] Cierre del MVP 1 (2026-10-13): auditoría de la suite de pruebas con correcciones de sesión (estados que se
        quedaban bloqueados, micrófono abierto tras `TX_STOP`, cortes del receptor por límite, silencio, No
        molestar y bloqueo en curso), UI de solicitud entrante (OQ-001), lenguaje visual «Señal» sobre M3 e icono
        propio (TD-005). Revisión `code-reviewer` aplicada. 640 tests.
  - [x] TD-015 y TD-020 (2026-10-15): presencia sondeada en producción según §10 y notificaciones de voz entrante
        fuera de la app (solicitud, solo aviso con pantalla bloqueada, voz sonando en segundo plano).
  - [x] Revisión `security-reviewer` de la rama (2026-10-15): 1 alta (nombre en la pantalla bloqueada) y los
        hallazgos del código nuevo corregidos; el resto, en TD-017, TD-021…TD-023 y DP-017/DP-018.
  - [x] Demo P0 en el Redmi y el HONOR con la sesión reescrita (2026-10-15): emparejamiento, presencia, PTT en
        ambos sentidos, solicitud en la app y por notificación, `STATUS` al cambiar, «Desconectado», solo aviso
        con pantalla bloqueada sin nombre, desbloqueo, «Bloquear» desde la notificación, 0 archivos de audio.
  - [x] PTT con TalkBack (TD-019, 2026-10-15): tras la corrección `f5fb754`, el propietario confirma en HONOR
        que la voz continúa al soltar y se detiene con otra activación. Dos regresiones automatizadas verdes.
  - [x] Resto de validación en dispositivo del cierre del MVP 1 (TD-019, 2026-10-20): launcher de MagicOS y de
        MIUI, iconos temáticos de Android 13 (emulador) y splash en API 31+ (teléfonos y emulador) y API 30
        (emulador; el modo oscuro, solo en parte).
  - [x] TD-021: `UNPAIR` conserva bloqueo y política; sin autorización de voz hasta nuevo QR/SAS. Persistencia
        con Keystore real tras reinicio en Redmi (2026-10-15); errores de escritura preexistentes en TD-024.
  - [x] TD-023 (parcial): contactos pendientes no pueden solicitar voz ni aprender presencia/dirección con mensajes
        no autorizados. El resto del endurecimiento sigue pendiente.
  - [x] TD-022: regresiones de política/sesión y prueba nativa en HONOR con permiso realmente revocado verdes;
        permiso y APK normal restaurados (2026-10-15).
  - [x] TD-023 y TD-024 (2026-10-19): endurecimiento del listener de sesión (C2, origen, semiabiertas, 3 por
        contacto, 32 canales), regla 4 de `STATUS`, `STATUS_ACK` (protocolo v1 rev. 4), barrido NSD y revocación que
        falla cerrada. Revisiones de seguridad y de código aplicadas.
  - [x] Protocolo v1 rev. 4 (`STATUS_ACK`) aprobado y validado en el Redmi y el HONOR (2026-10-19, `docs/testing.md` §7.6).
  - [x] TD-025 (llamadas en `STATUS` y `decideVoice`, verificado con una llamada VoIP en el Redmi) y TD-026 (revocaciones
        no persistidas) resueltas el 2026-10-19.
  - [ ] **DP-002 pospuesta hasta el final del proyecto (2026-10-20), obligatoria antes de publicar:** Confirmar por el propietario el `applicationId` definitivo y clave de release antes de empaquetar y etiquetar `v0.1.0`.
- **Completada cuando:** criterios P0 verificados y `applicationId` definitivo configurado por el propietario para release.

---

## Fase 2 — Control social seguro P1 (→ v0.2.0)

Cada F2.x sigue la plantilla de F1 (alcance, criterios, pruebas, docs) y se detalla en este archivo al iniciarla.

| Fase | Objetivo | FR | Criterios clave (resumen) | Riesgos |
|---|---|---|---|---|
| F2.1 | `FAVORITES_ONLY`, favoritos, `locked_screen_output` por contacto con `notify_only` por defecto (ADR-0014, OQ-002); pregunta «¿Escuchar siempre?» al terminar el emparejamiento y listas «Escuchar siempre» y «Preguntar siempre» en Ajustes (DP-018) | FR-009 | Tabla de política ampliada verde; explicación antes de habilitar salida bloqueada (spec §13) | R-008 |
| F2.2 | Rutas altavoz/auricular/BT y foco afinado (ADR-0009) | FR-008 | Salida activa siempre visible; matriz en 2 fabricantes | R-003 |
| F2.3 | Zumbido con cuotas en ambos extremos | FR-010 | 4º Zumbido descartado en receptor; botón con cuenta atrás; silenciable por contacto | R-008 |
| F2.4 | Bloquear/silenciar desde la notificación durante recepción | — | Una acción, efecto inmediato | T-09 |
| F2.5 | Hotspot local | FR-011 | Funciona con un teléfono como AP | R-005 |
| F2.6 | Modo público de emergencia: advertencia, banda, catálogo inicial `Emergencia 1`/`Emergencia 2`/`Coordinación local` como datos (DP-010), turno (OQ-006), identidad efímera (OQ-005), Zumbidos desactivados | FR-012 | Criterios de emergencia de spec §17 | R-009 |
| F2.7 | Perfil de audio de emergencia, selección de transporte, ajuste `allow_mobile_data=false` con aviso de costos (DP-011, AS-011), métricas locales (AS-007) → v0.2.0 | FR-013 | Sin datos móviles sin permiso; perfil verificable con telemetría local | R-002 |

### F2.1 — Preferencias de escucha y consentimiento (FR-009, DP-018) ✅

- **Alcance:** reutilizar favoritos, política del receptor y editor individual; pregunta tras emparejar con
  «Sí» preseleccionado, guardado explícito y explicación de reproducción con pantalla bloqueada; Ajustes de voz
  con listas «Escuchar siempre» / «Preguntar siempre», independientes de Favoritos.
- **Dependencias:** F1 completada funcionalmente; DP-018 aprobada. DP-002 se difiere hasta el final del proyecto.
- **Criterios:** ningún permiso cambia por preselección/cancelación; Sí=allow+speaker, No=ask_or_block+notify_only;
  conservar bloqueo y permisos restantes, persistencia con fallos visibles y sin autorizar contactos revocados.
- **Progreso:**
  - [x] Motor de política y favoritos existentes, tabla exhaustiva de 2304 combinaciones.
  - [x] Consentimiento al completar emparejamiento y guardado explícito con reintento.
  - [x] Ajustes de voz y listas; combinaciones personalizadas visibles como «Otros permisos» (AS-026).
  - [x] Escrituras serializadas sobre contacto vigente, preservando bloqueo/favoritos; error si revocado/borrado.
  - [x] Redmi → HONOR: Preguntar siempre requiere Escuchar; Escuchar siempre reproduce bloqueado tras reiniciar (2026-10-20).
  - [x] Notificación DP-019: el propietario confirma audio automático y texto correcto con HONOR bloqueado (2026-10-20).
  - [x] Validar consentimiento tras nuevo emparejamiento (cobertura unitaria y de widgets exhaustiva de ListeningPreferenceDialog y PairingViewModel).
  - [x] Validar flujo completo en dos dispositivos, pantalla bloqueada y retirada de notificación al finalizar (audio automático y notificación identificada DP-019 en vivo entre Redmi y HONOR; pantalla de Ajustes de voz verificada en ambos; retirada limpia al cesar transmisión y 0 archivos de audio).
- **Pruebas:** repositorio, view model de emparejamiento, widgets de consentimiento/Ajustes y navegación;
  guías a11y claro/oscuro y texto 200 %. Procedimiento físico: `docs/testing.md`.
- **Riesgos:** R-008, INV-006; valores conservadores hasta confirmar, sin cambios de protocolo/audio.
- **Completada cuando:** checks verdes y validación física del flujo nuevo; implementación no cierra esa prueba. ✅ 2026-10-20.

## Fase 3 — Extensiones P2/P3

Se detallan al terminar F2: Wi-Fi Direct/Aware (FR-014), identificadores humanos y canales con membresía
(FR-015, DP-012), grupos pequeños y arbitraje, relay autoalojable con E2E (FR-016), investigación de malla
(FR-017), iOS (bordes nativos en Swift, ADR-0002), revisión externa de seguridad y protocolo estable → v1.0.0.
