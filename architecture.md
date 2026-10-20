# Arquitectura de NearTalk

> Estado: base de Fase 0 (F0.0). Las decisiones marcadas *Proposed* se cierran con spikes en F0.2–F0.5.
> Documentos relacionados: [`design.md`](design.md) (UI y contratos), [`RULES.md`](RULES.md) (normas),
> [`docs/adr/`](docs/adr/README.md) (decisiones), [`docs/requirements.md`](docs/requirements.md) (registros).

## 1. Contexto y drivers

NearTalk es una app PTT de voz en vivo, local-first, sin servidor obligatorio (ver `README.md`). La
arquitectura se ordena por los invariantes de la spec §3 y por la prioridad de spec §0.

Atributos de calidad, en orden:

1. **Privacidad y control del receptor** — la política del receptor se evalúa en el receptor, en un solo lugar, con tests exhaustivos.
2. **Efimeridad** — el audio nunca toca almacenamiento; se verifica con guardrails y tests (ADR-0005).
3. **Funcionamiento offline** — ninguna ruta crítica depende de Internet ni de un backend.
4. **Seguridad** — E2E con bibliotecas auditadas; la LAN es hostil.
5. **Latencia y fluidez** — voz conversacional y UI sin jank (`docs/performance-budget.md`).
6. **Simplicidad y mantenibilidad** — pocas capas, pocas dependencias, sin abstracciones especulativas.

Principio rector: **la estructura más simple que preserve los invariantes**. Se añade una capa, interfaz
o dependencia solo cuando existe una necesidad presente y demostrable (ver `RULES.md` §4).

## 2. Vista de sistema

```text
 ┌────────────── Teléfono A ──────────────┐        LAN / hotspot         ┌──────── Teléfono B ────────┐
 │ NearTalk (Flutter + Kotlin)            │◄═══ E2E (control + voz) ═══►│ NearTalk                   │
 │  identidad local · contactos · política│      mDNS/NSD (presencia)    │                            │
 └────────────────────────────────────────┘                              └────────────────────────────┘
                     ╲  (F3, opcional)
                      ╲═══► Relay autoalojable: reenvía paquetes cifrados, no lee contenido
```

- No hay backend propio, cuentas, push remoto ni analítica.
- Cada instalación es un nodo autónomo con identidad criptográfica propia (AS-004).
- El relay (FR-016) es futuro y opcional; la sesión ya es independiente del transporte (DP-008).

## 3. Arquitectura lógica

Correspondencia con spec §10 (que asumía Jetpack Compose; ver INC-001/ADR-0001):

```text
┌──────────────────────────────────────────────────────────────────────────┐
│ UI (Flutter, Material 3)          lib/features/*/ui, lib/shared, lib/app  │
│   Views (widgets)  ◄── ViewModels (ChangeNotifier)                        │
├──────────────────────────────────────────────────────────────────────────┤
│ Repositorios de feature           lib/features/*/data                     │
├──────────────────────────────────────────────────────────────────────────┤
│ Núcleo Dart (sin widgets)         lib/core                                │
│   policy   ← estado de recepción, permisos por contacto, DND, cuotas     │
│   session  ← máquina de estados, negociación, arbitraje PTT              │
│   protocol ← wire format versionado, codificación/validación             │
│   crypto   ← envoltorio fino sobre biblioteca auditada (ADR-0006)        │
│   transport← abstracción + LAN (ADR-0007)                                 │
│   identity, storage, logging                                             │
├──────────────────────────────────────────────────────────────────────────┤
│ Puentes de plataforma (Pigeon / dart:ffi)   lib/core/platform            │
├──────────────────────────────────────────────────────────────────────────┤
│ Android nativo (Kotlin/C)          android/app/src/main/kotlin, cpp       │
│   servicio foreground · captura/reproducción · Opus · foco y rutas        │
│   NSD/mDNS · Keystore · Wi-Fi Direct/Aware (F3)                          │
└──────────────────────────────────────────────────────────────────────────┘
```

Responsabilidades:

| Capa | Hace | No hace |
|---|---|---|
| View | Pintar estado, capturar gestos, semántica de accesibilidad | Lógica de negocio, E/S, decisiones de política |
| ViewModel | Exponer estado de UI (`UiState`) y comandos; traducir errores a estados | Hablar con plataforma directamente; conocer widgets |
| Repositorio | Fuente única de datos de una feature; combina núcleo y almacenamiento | Lógica de presentación |
| Núcleo | Reglas del producto y protocolo, puras y testeables en host | Importar Flutter UI, persistir audio |
| Puente | Traducir llamadas Dart↔nativo con tipos generados | Lógica de negocio |
| Nativo | Lo que solo puede hacer la plataforma, en tiempo real | Decidir política del receptor (se decide en `core/policy`) |

**Decisión clave (ADR-0002):** la política del receptor, la sesión y el protocolo existen **una sola vez**, en Dart.
Lo nativo es un "borde" de E/S. Esto evita divergencias de política entre lenguajes y deja iOS (F3) con solo
los bordes por reescribir.

## 4. Modelo de ejecución

- **Un `FlutterEngine` de ámbito de aplicación** (cacheado en la `Application` de Android). La `Activity` se
  adjunta a él para dibujar; el **servicio foreground** lo mantiene vivo para recibir con la app en segundo
  plano o la pantalla bloqueada. El núcleo Dart sigue ejecutándose sin superficie de dibujo.
- **Isolate principal** para núcleo + UI; la **ruta caliente de audio** va en un isolate de trabajo con
  `dart:ffi` (ADR-0008: con la UI bloqueada, el canal de plataforma llegó a p99 ~30 ms por frame y el isolate con
  FFI se quedó en ≤ 1,4 ms).
- **Ruta caliente de audio:** captura → Opus (C, callback de AAudio) → (Dart: cifrar, enviar) / (Dart: recibir,
  anti-replay, descifrar) → jitter buffer adaptativo, Opus y reproducción (C). Cruza la frontera Dart↔nativo una
  vez por frame y dirección.
- **Medidor visual local:** la energía del mismo frame PCM TX acompaña sus metadatos FFI, sin viajar en el
  paquete Opus. El isolate normaliza/suaviza a ≤25 Hz y `AudioService.captureLevels` publica solo escalares
  efímeros para el PTT; en recepción (RX), cada frame decodificado y limitado calcula su energía PCM y `AudioService.playbackLevels`
  publica la amplitud en tiempo real a ≤25 Hz para retroalimentación en receptor; la UI escucha en el subárbol visual `_VoiceFeedback`,
  sin repintar la lista de contactos.
- **Muerte del proceso:** el servicio se reinicia (`START_STICKY`) en estado conservador; nunca reanuda audio.
- **Validación obligatoria:** spike F0.4 (R-001). Si falla, alternativa documentada en ADR-0002: motor completo en
  Kotlin con Flutter solo como UI.

## 5. Estructura de módulos y reglas de dependencia

Un único paquete Flutter en la raíz (sin monorepo hasta que haga falta). Estructura objetivo; las carpetas se
crean cuando llega su primera línea de código (nada de andamiaje vacío):

```text
lib/
  main.dart                 # composition root (ADR-0004)
  app/                      # MaterialApp, rutas, tema, AppDependencies (DI manual)
    theme/                  # tokens, AppTheme, StatusColors (design.md §3–4)
  core/                     # núcleo de producto, sin widgets
    policy/  session/  protocol/  crypto/  transport/  identity/
    pairing/  contacts/  settings/
    audio/                  # API Dart del motor de audio nativo
    platform/               # bindings generados (Pigeon) y FFI
    storage/  logging/
  features/                 # una carpeta por capacidad de producto
    <feature>/ui/           # <feature>_screen.dart, <feature>_view_model.dart, widgets/
                            # F1.3: home, onboarding, pairing, recovery
    <feature>/data/         # <feature>_repository.dart (solo si la feature lo necesita)
  shared/                   # widgets y utilidades de UI reutilizables (Design System)
  l10n/                     # ARB + código generado (gen/)
test/                       # espejo de lib/
integration_test/           # pruebas en dispositivo (cuando exista la primera)
android/                    # Kotlin/C: servicio, audio, NSD, Keystore
tool/                       # scripts de validación (check.sh)
docs/                       # requisitos, ADRs, seguridad, pruebas, releases
spikes/                     # prototipos desechables de F0 (no se importan desde lib/)
```

Features previstas: `onboarding`, `home`, `contacts`, `pairing`, `ptt`, `buzz`, `emergency`, `settings`, `diagnostics`.

Reglas (verificadas por `tool/check.sh` donde se indica):

| Regla | Verificación |
|---|---|
| `core/` no importa `flutter/material|widgets|cupertino|painting|rendering` ni `app/`, `features/`, `shared/`. Puede usar `flutter/foundation.dart` y `flutter/services.dart`. | Automática |
| `shared/` no importa `features/`. | Automática |
| Una feature no importa otra feature. Lo compartido sube a `core/` (lógica) o `shared/` (UI). | Automática |
| `core/{audio,session,crypto,protocol,transport}` no usan APIs de almacenamiento. | Automática |
| Solo `main.dart` construye servicios de ámbito de aplicación. | Revisión |
| Solo `core/platform/` habla con canales de plataforma o FFI; excepción: `core/crypto/sodium.dart`, único archivo que toca libsodium (ADR-0006). | Revisión |
| Solo `features/pairing/ui/widgets/qr_{scanner,code}_view.dart` importan `flutter_zxing` o `camera` (ADR-0011). | Automática (guardrail 8) |
| `spikes/` nunca se importa desde `lib/`. | Revisión |

**Extracción a paquetes:** cuando `core/protocol` y `core/crypto` estabilicen (≥ F1.6) podrán moverse a
`packages/` (pub workspace) para publicarse como bibliotecas MPL-2.0 (DP-003). No antes.

## 6. Navegación

- `Navigator` de Flutter con rutas declaradas en `lib/app/routes.dart` (F1.1): una función por ruta que
  construye la pantalla y su ViewModel con dependencias explícitas y argumentos tipados.
- Back predictivo de Android 14+: usar `PopScope` (nunca `WillPopScope`).
- Diálogos críticos (advertencia de emergencia, confirmación de emparejamiento) son rutas modales que
  devuelven un resultado tipado.
- Layout adaptativo (lista-detalle en pantallas expandidas) se resuelve en la vista, no en el router
  (`design.md` §10).
- Migrar a `go_router` solo si aparecen deep links o navegación anidada compleja (ADR-0004).

## 7. Gestión de estado e inyección de dependencias

Patrón MVVM de la guía oficial de arquitectura de Flutter (ADR-0004):

- **ViewModel** = `ChangeNotifier` por pantalla; expone `UiState<T>` (`design.md` §6) y métodos-comando.
- **Vista** escucha con `ListenableBuilder`/`ValueListenableBuilder` acotados al subárbol que cambia.
- **Núcleo** expone `Stream`s (eventos) y `ValueListenable`s (estado actual): estado de recepción, sesiones
  activas, presencia de pares.
- **Estado efímero de widget** (foco, animación, campo de texto) vive en `StatefulWidget`.
- **DI manual:** `main.dart` crea un objeto `AppDependencies` inmutable con servicios y repositorios y lo pasa
  a `NearTalkApp`; las rutas construyen ViewModels a partir de él. Sin service locator global ni paquete de estado.
  `AppDependencies` se crea con la primera dependencia que use la UI (`IdentityRepository`, en F1.3); antes sería
  una clase vacía.
- Estado de una sola fuente: cada dato tiene un dueño (p. ej., `ReceiveState` → `core/policy`). Las vistas no
  duplican estado que pueden derivar.

## 8. Persistencia local

Qué se persiste (y solo esto; ADR-0005):

| Dato | Sensibilidad | Dónde |
|---|---|---|
| Identidad: clave privada X25519 y `device_id` | Crítica | Documento binario envuelto por una clave AES-256-GCM no exportable del Android Keystore (AS-005, ADR-0016); en memoria, en `sodium_malloc` |
| Contactos: clave pública, `device_id`, alias, política por contacto, favorito, bloqueo, `h` del emparejamiento (`docs/protocol/v1.md` §4.5) | Alta (grafo social) | Almacén local cifrado (ADR-0016) |
| Emparejamientos `pending` (`device_id`, clave pública, nombre, `h`, fecha) y marca `ack_h` (`docs/protocol/v1.md` §4.5) | Alta | Mismo almacén; caducan a los 7 días |
| Contactos `unpaired` por aviso remoto (`UNPAIR`, TD-021), con su política y bloqueo | Alta | Mismo almacén; sin caducidad hasta eliminación local o nuevo QR/SAS; sin endpoint ni sesiones |
| Última dirección conocida de cada contacto (IPv4 y puerto; `docs/protocol/v1.md` §7.1) | Media | Mismo almacén; se borra con el contacto o al recibir `UNPAIR` |
| Ajustes: estado de recepción preferido, `maxTransmissionSeconds` (60, ADR-0015), salida de audio, `allow_mobile_data` (`false` por defecto, DP-011) | Media | Mismo almacén |
| Contadores de cuota (Zumbido, solicitudes), memoria de efímeras, caché de instancias NSD | Baja | **Memoria** (se reinician al reiniciar el proceso; aceptable) |

Nunca se persiste: PCM, frames Opus, jitter buffers, claves de sesión, nonces, historial de sesiones,
registros de quién habló ni contenidos de Zumbidos.

- Sin copias de seguridad ni transferencia entre dispositivos (`android:allowBackup="false"` y
  `data_extraction_rules.xml`).
- Cada documento persistido lleva `schemaVersion`; las migraciones son funciones puras con tests (`docs/release.md` §6).
- Escrituras atómicas (escribir temporal + renombrar) para no corromper datos ante cierres abruptos.

## 9. Protocolo y consumo de APIs

No hay APIs remotas en v0.1. La "API" de NearTalk es su **protocolo entre pares**:

- Especificación: [`docs/protocol/v1.md`](docs/protocol/v1.md); vectores en `test/fixtures/protocol/v1/`
  (generados por `tool/protocol_vectors.py`).
- Toda trama y datagrama empieza por `version | kind` (NFR-004). Los mensajes de handshake son mensajes Noise; las
  tramas de control y los datagramas de media van cifrados con AEAD y la cabecera en claro como dato asociado.
- Versión desconocida → silencio, porque una respuesta sin autenticar serviría para bloquear contactos o empujar a
  instalar un APK falso. La incompatibilidad se comunica de forma explícita solo al escanear el QR o dentro de un canal
  autenticado (`VERSIONS`); nunca "mejor esfuerzo" (NFR-006, AS-021, `docs/protocol/v1.md` §13).
- Validación estricta de entrada: longitudes máximas, tipos conocidos, contador monótono (anti-replay).
- Sesiones PTT de v0.1 estrictamente 1:1, identificadas por `session_id` para admitir multiparte en F2 (ADR-0015).
- Separación de planos (ADR-0007): **control** por TCP (handshake, solicitud/aceptación/cierre de transmisión,
  Zumbidos, estado) y **media** por UDP (frames de voz), en canales salientes con claves por canal.
- Futuro relay (F3): mismo protocolo E2E encapsulado; el relay solo ve metadatos mínimos de enrutamiento.

## 10. Autenticación y autorización

**Autenticación** (sin cuentas): cada instalación tiene un par de claves; un contacto es una clave pública
verificada por QR + huella confirmada por ambas partes (DP-006). Toda sesión empieza con un handshake
autenticado mutuo; mensajes de control y audio van autenticados (ADR-0006).

**Autorización = política del receptor**, una función pura en `core/policy`:

```text
decideVoice(políticaContacto?, estadoRecepción, condicionesDispositivo)
  → AcceptVoice | AskReceiver | NotifyOnly | RejectVoice(motivoInterno)        (lib/core/policy/policy.dart)
```

`AskReceiver` pide confirmación en la app antes de reproducir (OQ-001); `NotifyOnly` publica una notificación en vivo
sin audio (ADR-0014). Las cuotas de Zumbido (F2.3) y el modo público (F2.6) añadirán sus propias decisiones.

Orden de evaluación (el primero que rechaza gana):

1. Remitente no autenticado o versión incompatible → rechazar.
2. `blocked: true` → rechazar (precedencia absoluta, spec §5).
3. Estado `OFFLINE` → rechazar. `DO_NOT_DISTURB` → rechazar sin excepciones (spec §4).
4. DND del sistema o llamada en curso → rechazar o silenciar (OQ-011, spec §6).
5. `FAVORITES_ONLY` y contacto no favorito → rechazar.
6. Permiso específico del evento (`live_voice`, `buzz`) → aplicar.
7. Pantalla bloqueada → aplicar `locked_screen_output` (por defecto `notify_only`: notificar sin reproducir, ADR-0014);
   con `speaker`, `allow` reproduce y `ask_or_block` se convierte en notificación (no se puede preguntar en la pantalla de bloqueo).
8. Cuotas (Zumbido; solicitudes resueltas como `AskReceiver` o `NotifyOnly`, `docs/protocol/v1.md` §8.2; duración)
   → descartar excedentes.

Al emisor solo se le comunica `No disponible` genérico (OQ-003); el motivo interno queda en el receptor.
En modo público no hay contactos: se aplican estado de recepción, silencio local, cuotas de turno y duración.

## 11. Manejo de errores

- **Errores esperados** (red, permisos, política, protocolo) se devuelven como valores: `Result<T>` sellado
  (`Ok`/`Err`, `lib/core/result.dart`) con una jerarquía sellada `Failure`. Existen `NetworkFailure`,
  `PermissionFailure`, `StorageFailure` (almacén local ilegible, con `permanent` para decidir si se ofrece empezar de
  cero, ADR-0016), `InvalidQrFailure` (código escaneado que no es una invitación, o de otra versión) y
  `UnexpectedFailure`; las demás (p. ej.
  par inalcanzable, rechazo de política, protocolo incompatible, timeout) se añaden con el primer código que las
  produzca.
- **Excepción en `core/crypto`** (ADR-0006 B-02): ante entrada del par, un handshake lanza la única `CryptoFailure` y
  los openers devuelven `null`, sin decir nunca por qué falló. La capa de protocolo los traduce a silencio o cierre
  del canal (`docs/protocol/v1.md` §12); no llegan a la UI.
- **Errores de programación** (`StateError`, `ArgumentError`) se lanzan y no se capturan para ocultarlos.
- El ViewModel traduce `Failure` → `UiState` (`design.md` §6); la vista nunca ve excepciones.
- Fallar cerrado: ante cualquier duda de seguridad o política, rechazar y destruir la sesión.
- `FlutterError.onError` + `PlatformDispatcher.instance.onError` (`lib/main.dart`) registran errores no
  controlados con el logger sanitizado (solo el tipo de excepción); nunca envían nada fuera del dispositivo.

## 12. Logging

- Un único `Log` en `lib/core/logging/log.dart`. Prohibido `print`.
- Niveles: `debug` (solo builds debug/profile), `info`, `warning`, `error`.
- **Nunca** se registran: audio, claves, nonces, payloads, contenido de QR, claves públicas completas,
  nombres de contacto, IPs en release. Se usan IDs truncados/hasheados por proceso cuando haga falta correlacionar.
- En release solo `warning`/`error` con mensajes estáticos. Sin ficheros de log.

## 13. Configuración por entornos

- No hay servidores, por lo que casi no hay configuración por entorno. Se usan los **modos de build**
  (`debug`/`profile`/`release`) y, si hace falta, flags de compilación con `--dart-define`
  leídos con `bool.fromEnvironment` en un único `AppConfig` (se crea con el primer flag real).
- Ningún secreto en configuración: NearTalk no tiene API keys. La firma de release vive fuera del repo
  (`android/key.properties` o variables `NEARTALK_*`; `docs/release.md` §4).
- Identidad Android centralizada en `android/gradle.properties` (`neartalk.applicationId`, provisional hasta DP-002;
  ADR-0012). `minSdk` 29 (ADR-0010).
- *Flavors* (`dev`/`prod` con `applicationIdSuffix`) solo si se necesita instalar dos variantes a la vez.

## 14. Internacionalización

- `flutter_localizations` + `gen-l10n` (`l10n.yaml`); plantilla `lib/l10n/app_es.arb` (AS-008).
- Ninguna cadena visible en código. Las claves ARB describen intención (`receiveStateDoNotDisturb`), no texto.
- Identificadores internos (`channel_id`, estados) nunca se traducen (spec §4A); solo sus etiquetas.
- Formatos (números, duraciones) con `intl`; diseño preparado para textos 30–40 % más largos y RTL.

## 15. Testing

Resumen (detalle en `docs/testing.md`): el núcleo puro concentra la lógica y la mayoría de pruebas unitarias;
la UI se prueba con widget tests; la integración real con 2+ dispositivos. Los invariantes (DND, bloqueo,
cuotas, anti-replay, no persistencia) tienen pruebas obligatorias (NFR-007). Las fronteras de plataforma
(`transport`, `audio`, `platform`) tienen dobles de prueba en memoria; la lógica pura no lleva interfaces.

## 16. Observabilidad

- Sin telemetría remota, analítica ni crash reporting de terceros (NFR-D05).
- Métricas locales en memoria (AS-007): transporte activo, RTT, pérdida, jitter, bitrate, perfil de codec,
  estado del servicio. Visibles en una pantalla de diagnóstico avanzada; se pierden al cerrar.
- Profiling con Flutter DevTools en modo `profile` (`docs/performance-budget.md` §10).

## 17. Seguridad

Resumen (detalle en `docs/threat-model.md` y `SECURITY.md`): LAN hostil; E2E autenticado con bibliotecas
auditadas; claves en almacén respaldado por Keystore; sin backups; componentes Android no exportados salvo el
launcher; `PendingIntent` inmutables en notificaciones; validación estricta del wire format y del QR; política
evaluada siempre en el receptor; logs sanitizados; dependencias revisadas.

## 18. Rendimiento

Resumen (detalle en `docs/performance-budget.md` y `design.md` §8–9): audio en tiempo real fuera del hilo de
UI y en nativo; UI sin efectos GPU costosos; rebuilds acotados; listas lazy; nada pesado en `build()`;
trabajo > 8 ms fuera del isolate de UI.

## 19. Escalabilidad

NearTalk escala en **capacidades**, no en usuarios de un servidor:

- Transportes nuevos se añaden como implementaciones de `Transport` (`LocalTransport` en F1; `RelayTransport` en
  F3) sin tocar sesión ni política (ADR-0002, DP-008).
- El concepto de canal (`channel_id` versionado) sirve a emergencia (F2) y a familia/trabajo (F3).
- El protocolo evoluciona por versión; la incompatibilidad se comunica solo por el QR o por un canal autenticado.
- Escala de datos local pequeña (AS-016): sin bases de datos complejas mientras no haga falta.

## 20. Mantenibilidad y continuidad

F2.1 mantiene las preferencias de escucha en `ContactPolicy`, sin esquema adicional: las listas de Ajustes se
derivan de `liveVoice` y `lockedScreen`. `ContactsRepository.setAlwaysListen` cambia solo esos campos dentro
de la cola de escritura usando el contacto vigente y rechaza contactos que ya no estén emparejados. El diálogo
compartido recoge consentimiento explícito; las rutas conectan Ajustes y Home sin imports entre features.

- Decisiones en ADRs; estado en `PROJECT_STATUS.md`; plan en `ROADMAP.md`; normas en `RULES.md`.
- Una sola herramienta de validación: `tool/check.sh`.
- Código pequeño y explícito; simplificaciones deliberadas marcadas con `ponytail:` (`RULES.md` §2).

## 21. ADRs

Índice y estado en [`docs/adr/README.md`](docs/adr/README.md).
