# Análisis de requisitos y registros del proyecto

> Fuente de verdad del producto: [`NearTalk_Project_Spec.md`](../NearTalk_Project_Spec.md) (v0.2.0, 2026-10-06).
> Este documento **no** reemplaza la especificación: la analiza, la traza a fases y mantiene los
> registros vivos de supuestos, preguntas abiertas, decisiones pendientes, inconsistencias y riesgos.
>
> Nada aquí es un requisito nuevo salvo lo marcado como `Assumption`, `Open Question` o `Decision Pending`.

## Cómo usar este documento

- IDs estables. No se renumeran ni se reutilizan; si algo se resuelve se marca `Resuelto → <ADR/commit>`.
- `AS-xxx` = **Assumption** (supuesto adoptado para avanzar; se puede revertir).
- `OQ-xxx` = **Open Question** (requiere investigación o diseño).
- `DP-xxx` = **Decision Pending** (requiere decisión del propietario del producto).
- `INC-xxx` = inconsistencia o ambigüedad detectada en la especificación.
- `R-xxx` = riesgo.
- Al resolver un elemento: actualizar aquí, en `PROJECT_STATUS.md` y, si es arquitectónico, crear/actualizar un ADR.

---

## 1. Resumen del análisis

### 1.1 Qué es NearTalk

Aplicación FOSS de voz en vivo *push-to-talk* (PTT) para amigos, familia y equipos pequeños, que funciona
primero en redes cercanas (misma Wi-Fi, hotspot, Wi-Fi Direct/Aware) sin servidor ni Internet obligatorios.
El audio es estrictamente efímero: si nadie lo escucha en vivo, se pierde. El receptor es soberano: decide
quién puede sonar en su dispositivo y nadie puede anular esa decisión. Incluye un **modo público de
emergencia** tipo "frecuencia de radio" sin promesa de confidencialidad.

### 1.2 Objetivos (spec §0, §2)

En orden de prioridad (spec §0):

1. Control y consentimiento del receptor.
2. Audio estrictamente efímero.
3. Funcionamiento local sin Internet ni servidor obligatorio.
4. Seguridad criptográfica con bibliotecas auditadas.
5. UX simple y social sin convertir la app en fuente de acoso.

Objetivo principal: voz de baja latencia, usable con pantalla bloqueada cuando el usuario lo autorice, sin nube ni cuenta central.

### 1.3 Alcance

| Dentro de v0.1 (P0, fase F1) | Siguiente (P1, fase F2) | Posterior (P2/P3, fase F3) | Fuera de alcance explícito |
|---|---|---|---|
| Emparejamiento QR, descubrimiento LAN, PTT 1:1 cifrado Opus, estados `AVAILABLE`/`DND`/`OFFLINE`, no persistencia, notificación persistente, bloqueo/revocación | Rutas de audio, `FAVORITES_ONLY`, permisos de pantalla bloqueada, Zumbido, hotspot, modo público de emergencia y su perfil de audio | Wi-Fi Direct/Aware, identificadores humanos, familia/amigos/trabajo, relay autoalojable, malla multi-salto, iOS | Mensajes diferidos, reproducción, reenvío, descubrimiento público, cuentas/teléfono obligatorios, paridad iOS en v0.1 |

### 1.4 Actores

| Actor | Descripción | Notas |
|---|---|---|
| Emisor | Usuario que mantiene PTT para hablar | Nunca puede anular la política del receptor |
| Receptor | Usuario cuyo dispositivo recibe voz/Zumbidos | Soberano (INV-003) |
| Contacto emparejado | Par con identidad verificada por QR | Permisos por contacto, revocables |
| Participante de canal público | Persona en un canal de emergencia | Identidad efímera de sesión; sin contacto previo |
| Atacante en red local | Cualquiera en la misma Wi-Fi/hotspot | La LAN no es confiable (INV-005) |
| Contacto abusivo / cliente modificado | Par legítimo que intenta spam o acoso | Mitigado en el receptor (INV-007) |
| Sistema operativo Android | Servicios foreground, foco de audio, DND, ahorro de batería | Puede degradar capacidades; no se evade (spec §12) |
| Operador de relay (futuro) | Comunidad o usuario que autoaloja un relay | No debe poder leer contenido (spec §11) |
| Mantenedores y agentes | Personas y agentes de IA que desarrollan NearTalk | Ver `AGENTS.md` |

### 1.5 Flujos principales

| ID | Flujo | Fase | Spec |
|---|---|---|---|
| FL-01 | Primer arranque: crear identidad local, explicar el modelo de privacidad, estado inicial `OFFLINE` | F1.2 | §11 |
| FL-02 | Emparejamiento QR mutuo: mostrar QR → escanear → verificar huella → ambas partes confirman → política inicial conservadora | F1.3 | §5, §11 |
| FL-03 | Cambiar estado de recepción (pantalla y notificación) | F1.4, F1.8 | §4, §12 |
| FL-04 | Descubrir pares emparejados en LAN sin revelar identidad a terceros | F1.5 | §9 |
| FL-05 | PTT 1:1 nominal y sus finales: soltar, rechazo, timeout, pérdida de red, DND, bloqueo | F1.6, F1.7 | §6 |
| FL-06 | Recepción en segundo plano / pantalla bloqueada con servicio foreground y degradación segura | F1.8, F2.1 | §12 |
| FL-07 | Bloquear o silenciar un contacto durante una recepción (pantalla y notificación) | F1.4, F2.4 | §5 |
| FL-08 | Enviar y recibir Zumbido con cuotas en ambos extremos | F2.3 | §8 |
| FL-09 | Entrar a canal público de emergencia: advertencia → banda persistente → PTT con turno → salir | F2.6 | §4A |
| FL-10 | Gestionar permisos por contacto, revocar, re-emparejar | F1.4, F2.1 | §5 |
| FL-11 | Selección de transporte y consentimiento de datos móviles en emergencia | F2.7 | §9 |

### 1.6 Invariantes (resumen; texto normativo en spec §3)

INV-001 audio efímero · INV-002 sin bandeja · INV-003 receptor soberano · INV-004 sin servidores obligatorios ·
INV-005 LAN no confiable · INV-006 consentimiento explícito · INV-007 límites verificables en receptor ·
INV-008 presencia visible · INV-009 emergencia explícita · INV-010 alcance degradable.

La **regla de decisión final** (spec §20) se aplica a toda propuesta nueva (ver AS-002).

---

## 2. Trazabilidad de requisitos funcionales

| ID | Requisito (resumen) | Prioridad | Fase | Módulo principal (ver `architecture.md` §5) | Verificación |
|---|---|---:|---|---|---|
| FR-001 | Emparejar por QR sin cuenta central | P0 | F1.2, F1.3 | `core/identity`, `core/crypto`, `features/pairing` | Unit + integración 2 dispositivos |
| FR-002 | Descubrir pares emparejados en LAN sin Internet | P0 | F1.5 | `core/transport`, nativo NSD | Integración 2 dispositivos, router sin Internet |
| FR-003 | PTT 1:1 con voz Opus cifrada | P0 | F1.6, F1.7 | `core/session`, `core/crypto`, nativo audio | Unit (sesión) + 2 dispositivos |
| FR-004 | Estados `AVAILABLE`, `DO_NOT_DISTURB`, `OFFLINE` | P0 | F1.4 | `core/policy`, `features/home` | Unit exhaustivo de política |
| FR-005 | El audio no persiste ni se reproduce después | P0 | F1.7, F1.9 | todos (ADR-0005) | Guardrail + test de inspección de almacenamiento |
| FR-006 | Notificación persistente mientras se puede recibir | P0 | F1.8 | nativo FGS | Manual + integración |
| FR-007 | Bloquear y revocar permisos por contacto | P0 | F1.4 | `core/policy`, `features/contacts` | Unit + widget |
| FR-008 | Foco de audio y rutas de salida | P1 | F2.2 | nativo audio | Manual matriz de dispositivos |
| FR-009 | `FAVORITES_ONLY` y permisos de pantalla bloqueada | P1 | F2.1 | `core/policy` | Unit |
| FR-010 | Zumbido con límites locales y remotos | P1 | F2.3 | `core/policy`, `features/buzz` | Unit (cuotas) + 2 dispositivos |
| FR-011 | Hotspot local | P1 | F2.5 | `core/transport` | Manual |
| FR-012 | Modo público de emergencia | P1 | F2.6 | `features/emergency`, `core/session` | Widget + 2 dispositivos |
| FR-013 | Perfil de audio y transporte de emergencia | P1 | F2.7 | nativo audio, `core/transport` | Medición en red real |
| FR-014 | Wi-Fi Direct / Aware | P2 | F3 | `core/transport`, nativo | — |
| FR-015 | Identificadores humanos, familia/amigos/trabajo | P2 | F3 | — | — |
| FR-016 | Relay autoalojable opcional | P3 | F3 | `relay/` (futuro) | — |
| FR-017 | Investigación de malla multi-salto | P3 | F3 | — | — |

## 3. Requisitos no funcionales

### 3.1 De la especificación

| ID | Requisito | Dónde se concreta |
|---|---|---|
| NFR-001 | Latencia conversacional fluida en LAN, medida en redes reales | `docs/performance-budget.md` §2 |
| NFR-002 | Usable sin Internet con Wi-Fi local | ADR-0002, `architecture.md` |
| NFR-003 | Tolerar pérdida y variación de red sin escribir audio a disco | ADR-0005, ADR-0008 (Proposed) |
| NFR-004 | Versionado de protocolo en todo mensaje | `architecture.md` §9 |
| NFR-005 | Compilable y ejecutable sin SDK/servicio propietario obligatorio | `RULES.md` §6 (política de dependencias), ADR-0011, ADR-0012 |
| NFR-006 | Cambios de protocolo incompatibles fallan explícita y seguramente | `architecture.md` §9, `docs/release.md` §5 |
| NFR-007 | Tests automáticos de DND, bloqueo, cuotas, anti-replay, no persistencia | `docs/testing.md` §3 |

### 3.2 Derivados (marcados `Assumption`; la spec no los define)

| ID | Requisito derivado | Estado |
|---|---|---|
| NFR-D01 | Accesibilidad equivalente a WCAG 2.2 AA en la UI móvil (contraste, objetivos táctiles ≥ 48 dp, TalkBack, escalado de texto hasta 200 %) | Assumption |
| NFR-D02 | Presupuesto de rendimiento de `docs/performance-budget.md` | Assumption (AS-013) |
| NFR-D03 | Sin efectos GPU costosos salvo excepción justificada, medida y documentada | Decisión del propietario (ADR-0003) |
| NFR-D04 | UI internacionalizable desde el inicio (sin cadenas en código) | Assumption (AS-008) |
| NFR-D05 | Sin SDKs de analítica, publicidad ni crash reporting de terceros | Assumption, derivado de spec §14 "Fuga por telemetría" |

---

## 4. Inconsistencias y ambigüedades detectadas

| ID | Ubicación | Descripción | Tratamiento |
|---|---|---|---|
| INC-001 | §10 | La arquitectura lógica dice "UI / Jetpack Compose" y módulos `android-app/`. El proyecto se desarrolla en Flutter. | Resuelto por AS-001, ADR-0001, ADR-0002 |
| INC-002 | §20 | Dice "cuatro preguntas" y enumera cinco. | AS-002 |
| INC-003 | §17 vs §15/§18 | Los criterios de la "primera demo" incluyen Zumbido y modo público (P1, Fase 2 de la spec). | AS-003 |
| INC-004 | §6 | La UI debe mostrar `Bloqueado` al emisor, pero también "sin revelar más de lo necesario"; revelar un bloqueo puede escalar el acoso. | OQ-003 |
| INC-005 | §4A | "Proteger paquetes contra manipulación" en un canal donde cualquier clave es pública. | OQ-005 |
| INC-006 | §9 vs FR-016 | El modo público puede usar datos/Internet, pero el relay/rendezvous es P3. | AS-011 |
| INC-007 | §11 | "La clave privada permanece en el almacén seguro" — el Android Keystore no soporta X25519/Ed25519 en todas las versiones. | AS-005, ADR-0006 |
| INC-008 | §16 NFR-005 | Los escáneres QR más comunes en Flutter dependen de ML Kit/Google Play Services. | Resuelto → ADR-0011 (`flutter_zxing`) |
| INC-009 | §7 vs §17 | "Desactivar diagnósticos por defecto" vs "verificar mediante telemetría local de calidad". | AS-007 |
| INC-010 | §5 | `live_voice: ask_or_block` no define qué significa "ask" en voz en vivo. | OQ-001 |
| INC-011 | §5 | `locked_screen_output: notify_only` no define qué pasa con el audio en curso. | OQ-002 |
| INC-012 | §6 | Máximo "configurable localmente" no dice si aplica al emisor, al receptor o a ambos. | AS-006 |
| INC-013 | §18 Fase 0 | "Elegir nombre final": NearTalk podía ser provisional. | Resuelto → DP-001 (NearTalk es definitivo) |

### Requisitos incompletos (a completar en las fases indicadas)

- Protocolo de emparejamiento completo: canal de retorno de la clave del escaneador, confirmación mutua, expiración del QR (F0.5/F0.6).
- Semántica de revocación: ¿se notifica al otro extremo? (recomendación: no revelar; el par simplemente deja de ser aceptado) (F1.4).
- Half-duplex vs. ambos pulsando PTT a la vez en 1:1 (OQ-012).
- Timeouts concretos (establecimiento de sesión, inactividad) (F0.6).
- Mezcla de audio y colisiones con varios hablantes en canal público (OQ-006, F2.6).
- Presupuesto de batería en `AVAILABLE` (AS-013, F0.4).
- Número máximo de contactos (supuesto: decenas, no miles; AS-016).
- Requisitos de accesibilidad y rendimiento (derivados en §3.2).

---

## 5. Registro: Assumptions

| ID | Supuesto | Origen | Revisar en |
|---|---|---|---|
| AS-001 | Flutter es el framework de UI por decisión del propietario; sustituye "Jetpack Compose" (spec §10). La lógica de Android que lo requiera se escribe en Kotlin. | Prompt de inicio del proyecto | — (ADR-0001) |
| AS-002 | Se aplican las cinco preguntas de spec §20; la quinta solo a modo público. | INC-002 | F0.1 |
| AS-003 | Los criterios de spec §17 se dividen: los P0 definen la demo de F1 (v0.1.0); Zumbido y emergencia definen la demo de F2 (v0.2.0). | INC-003 | F0.1 |
| AS-004 | Una identidad por instalación. Sin multi-dispositivo ni respaldo de claves en v0.1: reinstalar implica re-emparejar. | spec §11, §14 | F3 |
| AS-005 | Si el Keystore no soporta la curva, la clave privada se guarda cifrada con una clave no exportable del Android Keystore (envoltura). **Implementado en F1.2** con AES-256-GCM del Keystore para todos los documentos locales (ADR-0016). | INC-007 | F1.2 ✅ |
| AS-006 | El límite de duración por transmisión lo aplica el emisor (UI) **y** el receptor (corta al superar su propio límite). | INC-012, INV-007 | F0.6 |
| AS-007 | "Telemetría local de calidad" = contadores en memoria (pérdida, jitter, RTT, bitrate, transporte, perfil de codec) visibles en una pantalla avanzada; nunca persistidos ni enviados; nunca contenido. | INC-009 | F2.7 |
| AS-008 | Idioma inicial de la UI: español (`es`). La arquitectura i18n existe desde el inicio; inglés se añade cuando se necesite. | spec en es-MX | F1.9 |
| AS-009 | *Dynamic color* (Material You) desactivado por defecto para preservar identidad y contraste verificado de colores de estado. | ADR-0003 | F1.1 |
| AS-010 | Sin TLS en LAN: la confidencialidad la da el canal seguro E2E. TLS se usará hacia relay/Internet además de E2E. | spec §11 | F3 |
| AS-011 | Hasta que exista relay/rendezvous (F3), la ruta de datos móviles del modo público no existe; la UI muestra "sin ruta remota disponible" (spec §17 lo exige). | INC-006 | F2.7 |
| AS-012 | En v0.1 solo se emite con la app en primer plano (sin botón de auricular/hardware ni emisión desde pantalla bloqueada). | No especificado | F2 |
| AS-013 | Los valores del presupuesto de rendimiento son iniciales y se calibran tras F0.3/F0.4 en el dispositivo de referencia. | NFR-D02 | F0.4 |
| AS-014 | Dispositivo de referencia: el de menores prestaciones del laboratorio. Provisional (2026-10-07): HONOR ELN-W09 (Snapdragon 680, 3,7 GB, Android 13); se reevalúa al registrar los teléfonos restantes (`docs/testing.md` §7.1). | NFR-D02 | F0.3 |
| AS-015 | Código, identificadores, comentarios de código y mensajes de commit en inglés; documentación del proyecto en español (es-MX). **Confirmado por el propietario (2026-10-06).** | Propietario | — |
| AS-016 | Escala esperada: decenas de contactos por usuario; listas sin paginación remota. | No especificado | F2 |
| AS-017 | La captura del emisor puede abrirse al pulsar PTT, antes de `TX_ACCEPT`, para cumplir pulsar → Hablando ≤ 500 ms; ninguna muestra se encola ni se envía antes de aceptar y la captura se cierra si no hay aceptación en 2 s. Matiza "no se captura audio hasta aceptar" de OQ-001 y el orden de spec §6. | Revisión F0.6 (M6) | F1.7 |
| AS-018 | La "sesión criptográfica" es el canal (claves por canal, ≤ 10 min, se destruyen al cerrarlo), no cada pulsación: es la "sesión corta" de spec §11. | Revisión F0.6 (M12) | F1.6 |
| AS-019 | El nombre visible no va en el QR (spec §11 lo marca opcional): viaja cifrado en `PAIR_HELLO`, para que una foto del QR no lo revele. | Protocolo v1 | F1.3 |
| AS-020 | Cuotas por contacto de solicitudes de transmisión (spec §8 solo las define para el Zumbido): cuentan solo las resueltas como `AskReceiver` o `NotifyOnly`, que reclaman atención; 10 por minuto y 60 cada 10 min. `AcceptVoice` no cuenta, para no cortar una conversación normal. Valores iniciales a calibrar con uso real. | Verificación F0.6 (N2) | F1.4 |
| AS-021 | "Fallan explícita y seguramente" (NFR-006) significa: la incompatibilidad se muestra al escanear el QR o por `VERSIONS` dentro de un canal autenticado; una trama con versión desconocida recibe silencio, porque una respuesta sin autenticar permitiría bloquear contactos o empujar a instalar un APK falso. | Revisión F0.6 (H-01) | F1.6 |
| AS-022 | El receptor aplica su límite de transmisión (ADR-0015, AS-006) con **2 s de margen** sobre el valor local (corta a los 62 s con el valor por defecto): su temporizador empieza al enviar `TX_ACCEPT`, antes que el del emisor (que espera a recibirlo y abrir el micrófono), y sin margen el receptor cortaría con `TX_STOP` justo antes del `TX_END(limit)` normal del emisor. | Cierre del MVP 1 (revisión de código) | F1.9 |
| AS-023 | Las versiones 0.0.x (no distribuibles) no garantizan entre sí más compatibilidad que el fallo seguro de NFR-006. La errata `STATUS_ACK` (protocolo v1 revisión 4, §7.3; T-41) se aplica sin cambiar `version`: un 0.0.2 ignora `STATUS_ACK`, y a un iniciador 0.0.2 un respondedor nuevo no le reenvía cambios de `STATUS` hasta su primer `CONTROL` válido, así que su presencia puede quedar obsoleta hasta que cierre el canal (30 s) y vuelva a sondear. Se acepta porque los dos teléfonos de prueba se actualizan juntos; PTT no se ve afectado. | Cierre del MVP 1 (TD-023, T-41) | F1.9 |
| AS-024 | Con la pantalla bloqueada, `Escuchar` (solo para contactos que preguntan) no exige desbloquear, como prevé ADR-0014 y como se aplicó el 2026-10-15. El propietario no lo mencionó al aprobar DP-017. Coste aceptado: quien tenga el teléfono bloqueado puede oír esa voz en vivo (T-42). | DP-017 (2026-10-19) | F2.1 |
| AS-025 | Rediseño PTT solicitado por el propietario (2026-10-20): el medidor local usa RMS del mismo frame PCM TX; puerta inicial de −50 dBFS, rango −50…−6 dBFS y suavizado 0,70/0,30 a un máximo de 25 Hz. Son valores visuales iniciales a calibrar en dispositivo, sin afectar audio ni política. RX admite un stream normalizado opcional, sin fingir amplitud cuando no existe. | Petición visual del propietario | UI posterior al MVP 1 |
| AS-026 | En F2.1, las listas de DP-018 agrupan únicamente los pares exactos allow+speaker y ask_or_block+notify_only de contactos emparejados. Las combinaciones individuales restantes se muestran en «Otros permisos» sin normalizarlas; Favoritos y Bloqueado se conservan. Cambiar de lista modifica solo esos dos permisos desde el contacto vigente. | Compatibilidad con editor individual existente y DP-018 | F2.1 |

## 6. Registro: Open Questions

| ID | Pregunta | Recomendación actual | Bloquea |
|---|---|---|---|
| OQ-001 | ¿Qué significa `live_voice: ask` en voz en vivo? ¿El receptor ve "X quiere hablar" y acepta? ¿Cuánto espera el emisor? | Solicitud con timeout corto (≈10 s); el emisor ve `Conectando` y luego `No disponible` sin detalle; no se captura audio hasta aceptar. **Protocolo (F0.6):** el receptor no responde a `TX_REQUEST` mientras pregunta (≤ 10 s); el emisor espera hasta 12 s en `Conectando` y no envía media antes de `TX_ACCEPT` (`docs/protocol/v1.md` §8). Matiz (revisión F0.6): la captura puede abrirse al pulsar, pero nada se envía antes de aceptar (AS-017). **Resuelta en F1.4:** integrado en `PolicyEngine.decide` y selector de permisos por contacto. La UI («X quiere hablarte» con «Escuchar» / «Rechazar») llegó en el cierre del MVP 1: hasta entonces, con la política por defecto, la solicitud caducaba sola. | F1.4 ✅ |
| OQ-002 | ¿Qué hace `locked_screen_output: notify_only` con el audio? (el valor por defecto ya está decidido: DP-005) | Propuesta en ADR-0014: notificación en vivo; frames descartados antes de decodificar; `Escuchar`/desbloquear une al flujo desde ese instante; sin rastro al terminar. Cerrar el mecanismo de protocolo en F0.6. **Resuelta en F0.6:** `TX_ACCEPT` + descarte antes de decodificar hasta `Escuchar`/desbloqueo; el emisor no distingue `notify_only` (`docs/protocol/v1.md` §8.2). | F0.6 ✅ |
| OQ-003 | ¿El emisor debe ver `Bloqueado`? | **Recomendación adoptada y confirmada:** el motivo del rechazo (`RejectReason`) se queda en el receptor; el emisor ve `No disponible` genérico. `Bloqueado` solo describe contactos que **yo** bloqueé. **DP-015 (2026-10-09):** un contacto bloqueado tampoco puede distinguir el bloqueo por el comportamiento del protocolo (`docs/protocol/v1.md` §7.2). **Resuelta en F1.4:** bloqueo con precedencia absoluta en `ContactTile` y `PolicyEngine`. | F1.4 ✅ |
| OQ-004 | ¿Cómo anunciar presencia en LAN para que solo pares emparejados la reconozcan, sin ID estable rastreable? | **Diseño decidido (2026-10-07):** nombre de servicio aleatorio por arranque sin TXT (ADR-0007) + reconocimiento por handshake `Noise_KK` probando los contactos candidatos con límite de tasa (ADR-0006, C2). Verificado con un tercer dispositivo no emparejado (2026-10-07): solo ve `nt-<8 hex>` sin TXT, distinto en cada arranque (ADR-0007). | F0.2 ✅ |
| OQ-005 | ¿Qué autenticación de paquetes tiene sentido en canal público? | Clave efímera por participante y sesión (consistencia de emisor dentro de la sesión, sin autoridad ni confidencialidad). | F2.6 |
| OQ-006 | ¿Qué arbitraje de turno distribuido usar en canal público sin servidor? | Anuncio de "canal ocupado" + backoff aleatorio + límite de duración; aceptar colisiones residuales. | F2.6 |
| OQ-007 | ¿Qué escáner QR cumple NFR-005 (sin ML Kit/Play Services)? | **Resuelta → ADR-0011:** `flutter_zxing`. | — |
| OQ-008 | ¿Alternativa accesible a "mantener pulsado" (motricidad, TalkBack)? | Modo opcional "tocar para hablar / tocar para terminar" con corte por límite de duración; no afecta la política del receptor. **TD-019 (2026-10-15):** alternativa conectada automáticamente al detectar navegación accesible; pendiente opción manual independiente para motricidad. | F1.7, parcial |
| OQ-009 | ¿Qué muestran las notificaciones en pantalla bloqueada? | `VISIBILITY_PRIVATE` con versión pública genérica ("NearTalk activo"); nombres solo desbloqueado. **Resuelta en F1.8:** canal con `VISIBILITY_PRIVATE`, `NotificationCompat.Builder` con `setPublicVersion` genérica sin datos de sesión ni remitentes en pantalla bloqueada (ADR-0014). **Corregida el 2026-10-15:** la versión pública solo se muestra si la persona oculta el contenido sensible (no es el ajuste por defecto), así que la notificación de voz entrante va sin nombre mientras el keyguard está puesto, se redacta al apagarse la pantalla y recupera el nombre al desbloquear (T-18); verificado en el HONOR. **Sustituida el 2026-10-20 por DP-019:** nombre en versión privada incluso bloqueado; versión pública anónima cuando Android oculta contenido sensible. | F1.8 ✅ |
| OQ-010 | ¿Nombre visible autodeclarado o alias local? ¿Cómo sanear? | Alias local editable, inicializado con `display_name` saneado (longitud, controles, caracteres bidi). | F1.3 |
| OQ-011 | ¿El "No molestar" del sistema Android equivale al `DO_NOT_DISTURB` de NearTalk? | **Recomendación adoptada y confirmada:** sí, NearTalk nunca es más intrusivo que el sistema Android. **Resuelta en F1.8:** lectura en tiempo real de `NotificationManager.currentInterruptionFilter` (`INTERRUPTION_FILTER_ALL` vs DND/priority) expuesta a Dart mediante `ForegroundPlatform.isSystemDndEnabled()` e integrada reactivamente en `LanSessionManager.deviceConditionsProvider`. | F1.8 ✅ |
| OQ-012 | En 1:1, si ambos pulsan PTT, ¿half-duplex o dos flujos independientes? | Dos sesiones independientes por dirección, cada una sujeta a la política del receptor; la UI prioriza la escucha. F0.3: la AEC de la captura cubre el eco del propio dispositivo, pero dos dispositivos cercanos pueden acoplarse y pitar (R-019); decidir en F0.6 si, con ambos pulsando, se silencia la reproducción mientras se habla. **Resuelta en F0.6:** dos transmisiones independientes, una por canal saliente; mientras la persona local transmite, la voz entrante se descarta antes de decodificar (`docs/protocol/v1.md` §8.3). | F0.6 ✅ |
| OQ-013 | ¿Cómo se mantiene la simetría de DP-006 al **eliminar** un contacto, sin revelar bloqueos (OQ-003)? | "Eliminar contacto" envía un aviso autenticado de mejor esfuerzo y el otro lado lo muestra como desemparejado; "Bloquear" es silencioso (spec §5). Si el aviso se pierde, la siguiente sesión falla y el otro lado marca el contacto como "requiere re-emparejar". **Protocolo (F0.6):** mensaje `UNPAIR` autenticado de mejor esfuerzo; bloquear no envía nada (`docs/protocol/v1.md` §9.1). **Resuelta en F1.4:** eliminación local simétrica con confirmación destructiva en UI y borrado local del registro sin revelar bloqueos. **TD-021 (2026-10-15):** recibir `UNPAIR` conserva el registro como `unpaired` con su bloqueo; solo un nuevo QR/SAS mutuo lo reactiva. | F1.4 ✅ |

## 7. Registro: Decision Pending (propietario del producto)

DP-001…DP-013 fueron **aprobadas por el propietario el 2026-10-06**, DP-014 el 2026-10-07 y DP-015/DP-016 el
2026-10-09; son vinculantes salvo evidencia técnica concreta en contra (en ese caso se documenta el problema; no se
cambia la decisión en silencio). DP-017 y DP-018 se aprobaron el 2026-10-19.

| ID | Decisión | Resolución | Formalizada en |
|---|---|---|---|
| DP-001 | Nombre del producto | **NearTalk**, definitivo. Nombre técnico de repositorio/paquete: `neartalk`. | ADR-0012 |
| DP-002 | Package ID / `applicationId` | `org.neartalk.neartalk` **solo provisional para desarrollo**; centralizado en `android/gradle.properties`; Gradle impide releases publicables mientras sea provisional; no se asume ningún dominio. **Pendiente; el propietario pospone identidad/firma hasta el final del proyecto (2026-10-20).** Sigue siendo requisito obligatorio antes de publicar; no bloquea F2/F3. Inmutable una vez publicado. | ADR-0012 |
| DP-003 | Licencia y contribución | App `GPL-3.0-or-later` (`LICENSE`); módulos de biblioteca independientes `MPL-2.0`; SPDX por archivo; **DCO** (`Signed-off-by`); sin CLA. | ADR-0013 |
| DP-004 | Alcance PTT v0.1 | Estrictamente **1:1**; modelo de sesión por `session_id` que no impide multiparte en F2. | ADR-0015 |
| DP-005 | Pantalla bloqueada por defecto | **`notify_only`**. | ADR-0014 |
| DP-006 | Emparejamiento | Siempre **mutuo y visible en ambos**; máquina de estados con confirmación bilateral y commit en dos fases. | ADR-0006 (sección aprobada) |
| DP-007 | Duración máxima por transmisión | **60 s** por defecto, configurable localmente (10–120 s), aplicada por emisor y receptor; no se sincroniza entre pares. | ADR-0015 |
| DP-008 | Relay | Abstracción `Transport` ahora; `RelayTransport` en F3. | ADR-0002 (actualización) |
| DP-009 | Versión mínima de Android | **API 29 (Android 10)**; reconsiderar API 26 solo con evidencia de F0.3/F0.4. | ADR-0010 |
| DP-010 | Canales públicos iniciales | `Emergencia 1`, `Emergencia 2`, `Coordinación local` como catálogo inicial de datos (`channel_id` estable y versionado; etiquetas traducidas aparte); el dominio no depende de estos textos. Mecanismo técnico en OQ-006. | `design.md` §13.1 (F2.6) |
| DP-011 | Datos móviles | Ajuste independiente `allow_mobile_data = false` por defecto; al activarlo, aviso de consumo, posibles cargos del operador y dependencia del uso. No se mezcla con Wi-Fi. | `architecture.md` §8 (F2.7) |
| DP-012 | Identificador humano | **Aplazado a F3.** Solo identificadores técnicos internos, que no se exponen como contrato público. | — |
| DP-013 | Distribución | **GitHub Releases → F-Droid → Google Play**; F-Droid es objetivo de primera clase; firma siempre fuera del repositorio; builds reproducibles cuando sea razonable. | ADR-0012 |
| DP-014 | Ruta de reproducción de la voz recibida | **Aprobada (a) el 2026-10-07.** Opciones evaluadas: (a) `USAGE_MEDIA` con baja latencia para altavoz y auriculares con cable: ~60 ms boca-oído medidos; los botones de volumen controlan el volumen multimedia. El auricular del teléfono y Bluetooth (HFP) seguirían con `USAGE_VOICE_COMMUNICATION` (F2.2), porque `USAGE_MEDIA` iría por A2DP, con más latencia. (b) Siempre `USAGE_VOICE_COMMUNICATION`: rutas y volumen de llamada; 128–184 ms medidos, incumple p50 ≤ 150 ms en la mitad de las sesiones. Recomendación técnica: (a). En ambas, la captura usa el preset de voz con AEC; con (a), el eco solo importaría si ambos hablan a la vez (OQ-012). | ADR-0008, ADR-0009 |
| DP-015 | Comportamiento ante un contacto bloqueado | **Aprobada el 2026-10-09:** el bloqueado completa el handshake y siempre ve `unavailable`; sus solicitudes reciben `TX_REJECT` sin efecto y sus Zumbidos se descartan, así que el bloqueo es indistinguible de "no disponible" incluso con un cliente modificado. Solo extraños y contactos borrados reciben silencio. Cambia "silencio ante bloqueados" de ADR-0006. | `docs/protocol/v1.md` §7.2 |
| DP-017 | Botones de la notificación de voz con la pantalla bloqueada (T-42) | **Aprobada por el propietario el 2026-10-19.** Con la pantalla bloqueada, `No molestar` funciona sin desbloquear y `Bloquear` sigue en la notificación, pero exige desbloquear: es permanente e invisible por DP-015. La voz de un contacto que suena solo («Escuchar siempre», DP-018) no necesita `Escuchar`. `Escuchar` queda para los contactos que preguntan y no exige desbloquear (ADR-0014, AS-024). Coincide con lo aplicado el 2026-10-15 (`e7f319c`). | ADR-0014 (errata), T-42 |
| DP-018 | Desbloquear durante `notify_only` con `live_voice: ask_or_block`, y valor inicial de la voz (T-43) | **Aprobada por el propietario el 2026-10-19.** (1) Al desbloquear solo suena un contacto `allow`; con `ask_or_block` hace falta `Escuchar`, como se aplicó el 2026-10-15. (2) Al terminar un emparejamiento, la app pregunta «¿Escuchar siempre a <nombre>, también con la pantalla bloqueada?» con «Sí» preseleccionado. Antes, explica quién podrá sonar y cómo desactivarlo (spec §13). «Sí» = `live_voice: allow` + `locked_screen_output: speaker`; «No» = `ask_or_block` + `notify_only`. Hasta responder rige el valor conservador de spec §5; el consentimiento explícito cumple INV-006. (3) En Ajustes hay dos listas, «Escuchar siempre» y «Preguntar siempre», independientes de Favoritos, que fijan esos dos pares de valores por contacto. El propietario quería que por defecto se escuchara; esta forma mantiene intactas la spec §5 e INV-006. Implementación en F2.1 (FR-009). | ADR-0014 (errata), T-43, FR-009 |
| DP-019 | Identidad y estado de la notificación de voz | **Aprobada por el propietario el 2026-10-20 durante pruebas físicas.** Mostrar el nombre local del contacto: solicitud «<nombre> quiere hablarte» con Escuchar; recepción audible «<nombre> está hablando», sin Escuchar si ya suena. También con pantalla bloqueada, sujeto al ajuste de Android para ocultar contenido sensible: conservar VISIBILITY_PRIVATE y publicVersion anónima. Sustituye la redacción forzada de OQ-009 del 2026-10-15; acepta que el nombre sea visible si Android permite contenido sensible. No cambia permisos ni autenticación de Bloquear. | ADR-0014 (errata), OQ-009 |
| DP-016 | Tamaño de los paquetes de voz | **Aprobada el 2026-10-09:** Opus a tasa constante con relleno hasta un tamaño fijo, un paquete cada `frame_ms` y sin DTX en 1:1, para que el tamaño de los paquetes cifrados no revele el contenido (ataques publicados sobre VoIP con VBR). | `docs/protocol/v1.md` §6.3, ADR-0008 |

---

## 8. Registro de riesgos

Escala: Probabilidad (B/M/A) × Impacto (B/M/A).

| ID | Riesgo | P | I | Mitigación | Fase de control |
|---|---|:-:|:-:|---|---|
| R-001 | Recepción en segundo plano con el motor Dart vivo dentro de un servicio foreground no es fiable (ciclo de vida del engine, muerte del proceso). | M | A | Spike F0.4 con criterios de salida; alternativa documentada en ADR-0002 (motor nativo). F0.4 (ADR-0002): con el motor de la `Application` y el servicio en primer plano, 18/19 sesiones ≤ 1 s con la app fuera de recientes, bloqueada y en Doze, en HONOR y Redmi; la muerte del proceso se recupera en 2–2,4 s. | F0.4 |
| R-002 | Latencia/jitter por el cruce Dart↔nativo por frame o pausas de GC. | M | A | Medir en F0.3; elegir mecanismo (FFI vs canales); mover ruta caliente a isolate o a nativo si no cumple presupuesto. F0.3: con `dart:ffi` en un isolate de trabajo la entrega por trama es p99 ≤ 1,4 ms incluso con la UI bloqueada; el canal de plataforma llega a p99 29–31 ms (ADR-0008). | F0.3 |
| R-003 | Restricciones de servicios foreground en Android 14+ (tipos, inicio desde segundo plano, políticas de tiendas). | A | A | Diseñar tipos `mediaPlayback`/`microphone` correctamente; degradación segura (spec §12). | F0.4, F1.8 |
| R-004 | Fabricantes con ahorro de batería agresivo matan el servicio. | A | M | Detectar y comunicar; guía al usuario; nunca afirmar soporte no sostenido. Visto en F0.2 sin servicio foreground: el Redmi (MIUI) bloqueó la red de la app (`EPERM`) ~40 s después de apagarse la pantalla y MagicOS congeló el proceso (ADR-0007). F0.4 con servicio en primer plano: MIUI no mató el proceso al deslizarlo fuera de recientes ni en 30 min bloqueado; dos caídas seguidas sí dejan el servicio 30 min sin reiniciar. **Materializado en F0.4 (noche):** MIUI (`OneKeyClean`, a los ~19 min) y MagicOS (`iAware LowMem`, a las 6 h) mataron el servicio en primer plano; F1.8 detecta, avisa y guía a las exenciones (ADR-0002). | F0.4, F1.8 |
| R-005 | Redes con aislamiento de clientes o mDNS bloqueado impiden el descubrimiento. | A | M | Detectar y explicar; hotspot como alternativa (F2.5). F0.2: sin red de prueba; aviso tras ~10 s sin pares en una red con Internet y riesgo residual aceptado (ADR-0007). | F0.2 ✅, F1.5 |
| R-006 | No existe una implementación Dart auditada de Noise; componer el protocolo introduce errores. | B | A | Primitivas de libsodium + patrones estándar + 6/6 vectores oficiales en host y ARM64 + revisión de seguridad interna sin hallazgos altos (2026-10-07) + puertas de promoción de ADR-0006; revisión externa antes de v1.0. | F1.6 |
| R-007 | Persistencia accidental de audio (logs, crash dumps, cachés, buffers del SO). | M | A | ADR-0005, guardrails de `tool/check.sh`, test de inspección de almacenamiento, logging sanitizado. | F1.7, F1.9 |
| R-008 | Vectores de acoso: spam de Zumbidos, solicitudes de emparejamiento, rastreo de presencia. | M | A | Cuotas en receptor, DND sin bypass, presencia privada (OQ-004), bloqueo inmediato. | F1.4, F2.3 |
| R-009 | Abuso del canal público (saturación, suplantación). | A | M | Límites de duración, backoff, advertencias, sin identidad atribuida; moderación futura. | F2.6 |
| R-010 | Dependencias con Google Play Services (QR, ubicación) violan NFR-005 y bloquean F-Droid. | B | M | Política de dependencias (`RULES.md` §6); QR resuelto con `flutter_zxing` (ADR-0011); revisar manifest fusionado en F1.3. | F1.3 |
| R-011 | Consumo de batería en `AVAILABLE` (socket, multicast, servicio). | M | A | Presupuesto en `docs/performance-budget.md`; medir en F0.4. F0.2: con solo NSD la app cuesta ≤ 1,8 mAh/h y una baliza de 1 Hz ~13 mAh/h, así que no habrá tráfico periódico propio en `AVAILABLE` (ADR-0007). **Medido en F0.4:** ~1,2 mAh por 8 h atribuidos a la app en `AVAILABLE` (HONOR, 0,02 %); presupuesto redefinido como consumo atribuido (≤ 1 %). | F0.4 ✅ |
| R-012 | Jank en dispositivos de gama baja por decoración visual. | B | M | ADR-0003, guardrail GPU, presupuesto de frames. | Continuo |
| R-013 | "Mantener pulsado" no es accesible para todas las personas. | M | M | OQ-008. | F1.7 |
| R-014 | Fases demasiado grandes o pérdida de contexto entre sesiones. | M | M | Fases pequeñas (`ROADMAP.md`), protocolo de handoff (`AGENTS.md`). | Continuo |
| R-015 | Incompatibilidad de licencias de dependencias con GPL-3.0. | B | M | Revisión de licencia obligatoria antes de añadir dependencias. | Continuo |
| R-016 | Se requieren ≥ 2 dispositivos Android físicos para validar casi todo P0. | B | M | **Mitigado:** laboratorio de 3 teléfonos + 1 tablet con depuración inalámbrica (`docs/testing.md` §7). Riesgo residual: emparejar `adb` con cada máquina de desarrollo. | F0.2 |
| R-018 | El build hook de `sodium` 4.0.4 no compila libsodium si la ruta del proyecto contiene espacios y `TMPDIR` está en otro sistema de archivos (`rename` falla con EXDEV). | M | B | Usar `TMPDIR` sin espacios en el mismo sistema de archivos (`spikes/crypto/README.md`, recuperable de `e75395f`); al integrarlo en F1.2, que `tool/check.sh` lo configure automáticamente; reportar al proyecto `libsodium_dart_bindings`. **Mitigado (F1.2):** `tool/check.sh` usa `~/.cache/neartalk-tmp` si la ruta tiene espacios (`NEARTALK_KEEP_TMPDIR` lo desactiva). Segundo fallo visto: tras un build interrumpido, el `rename` falla con "Directory not empty"; se resuelve con `rm -rf .dart_tool/hooks_runner/shared/sodium`. Falta reportarlo al proyecto (TD-007). | F1.2 |
| R-019 | Acoplamiento acústico (efecto Larsen) entre dispositivos cercanos: el altavoz del receptor llega al micrófono del emisor y el bucle produce un pitido fuerte que puede dañar el oído y los altavoces. Ocurrió en F0.3 con volumen máximo y +12 dB de ganancia. La AEC no lo evita porque el eco viene de otro dispositivo. | M | A | Sin ganancia fija; control automático de ganancia con limitador; detectar un tono sostenido (energía estrecha y creciente) y silenciar la reproducción con aviso; probar con los dispositivos separados (`docs/testing.md` §7.3). | F1.7 |
| R-020 | Despertar a un par dormido por TCP con intentos a 0/300/700 ms no está medido: F0.4 midió el despertar por UDP. Si el primer SYN se pierde de forma sistemática, pulsar → Hablando (≤ 500 ms) y solicitud → audio en segundo plano (≤ 1 s) pueden incumplirse. | M | M | Medir 20 conexiones al Redmi dormido antes de F1.5 (spike recuperable con `git checkout 885361d -- spikes/background`); si falla, enviar un datagrama UDP de despertar en paralelo. | F1.5 |
| R-021 | El APK release de arm64-v8a mide 22,3 MB frente al límite inicial de 20 MB (`docs/performance-budget.md` §7): `libflutter.so` 11,6 MB, `libapp.so` 5,7 MB, `flutter_zxing` 2,6 MB. El límite se fijó antes de medir (AS-013). | M | B | Recalibrar el límite con el dispositivo de referencia en F1.9, o empaquetar las bibliotecas comprimidas (`useLegacyPackaging`, a cambio de más espacio instalado); medir con `--analyze-size` en una máquina con más memoria. | F1.9 |
| R-017 | Android 17 (`targetSdk` 37) bloquea por defecto todo tráfico LAN (TCP/UDP, multicast, mDNS) sin el permiso de ejecución `ACCESS_LOCAL_NETWORK` (grupo NEARBY_DEVICES). NearTalk necesita conexiones entrantes, así que no le sirve el selector del sistema. | A | A | Declarar y pedir `ACCESS_LOCAL_NETWORK` en contexto al subir a `targetSdk` 37; manejar denegación/revocación (`EPERM` en UDP, timeouts en TCP); probar en Android 16 con `adb shell am compat enable RESTRICT_LOCAL_NETWORK <paquete>` antes de subir `targetSdk` a 37 (ningún dispositivo del laboratorio tiene Android 16; aplazado en F0.2). | `targetSdk` 37, F1.5 |
| R-022 | Si falla la persistencia de una revocación remota, el contacto conserva su autorización previa y pueden seguir vivos otros canales (hallazgo preexistente de revisión, TD-024). | B | M | Cerrar todos los canales y aplicar revocación temporal en memoria hasta persistir; probar fallo del Keystore y recuperación sin aparentar un guardado correcto (T-38). **Mitigado el 2026-10-19:** la revocación se aplica en memoria aunque falle el guardado, la siguiente escritura correcta la persiste y nada la da por guardada. Residual: si la app muere antes de una escritura correcta, el contacto vuelve a `paired` en disco; la otra persona ya lo borró, así que no autoriza voz nueva desde ese lado. TD-026 (2026-10-19): reintentos automáticos a los 2 s, 10 s, 1 min y 5 min; el residual queda solo si fallan todos. | Antes de v0.1.0 ✅ |
