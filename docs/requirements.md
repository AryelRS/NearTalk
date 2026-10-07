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
| NFR-005 | Compilable y ejecutable sin SDK/servicio propietario obligatorio | `RULES.md` §6 (política de dependencias), OQ-007 |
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
| INC-008 | §16 NFR-005 | Los escáneres QR más comunes en Flutter dependen de ML Kit/Google Play Services. | OQ-007 |
| INC-009 | §7 vs §17 | "Desactivar diagnósticos por defecto" vs "verificar mediante telemetría local de calidad". | AS-007 |
| INC-010 | §5 | `live_voice: ask_or_block` no define qué significa "ask" en voz en vivo. | OQ-001 |
| INC-011 | §5 | `locked_screen_output: notify_only` no define qué pasa con el audio en curso. | OQ-002 |
| INC-012 | §6 | Máximo "configurable localmente" no dice si aplica al emisor, al receptor o a ambos. | AS-006 |
| INC-013 | §18 Fase 0 | "Elegir nombre final": NearTalk puede ser provisional. | DP-001 |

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
| AS-005 | Si el Keystore no soporta la curva, la clave privada se guarda cifrada con una clave no exportable del Android Keystore (envoltura). | INC-007 | F0.5 |
| AS-006 | El límite de duración por transmisión lo aplica el emisor (UI) **y** el receptor (corta al superar su propio límite). | INC-012, INV-007 | F0.6 |
| AS-007 | "Telemetría local de calidad" = contadores en memoria (pérdida, jitter, RTT, bitrate, transporte, perfil de codec) visibles en una pantalla avanzada; nunca persistidos ni enviados; nunca contenido. | INC-009 | F2.7 |
| AS-008 | Idioma inicial de la UI: español (`es`). La arquitectura i18n existe desde el inicio; inglés se añade cuando se necesite. | spec en es-MX | F1.9 |
| AS-009 | *Dynamic color* (Material You) desactivado por defecto para preservar identidad y contraste verificado de colores de estado. | ADR-0003 | F1.1 |
| AS-010 | Sin TLS en LAN: la confidencialidad la da el canal seguro E2E. TLS se usará hacia relay/Internet además de E2E. | spec §11 | F3 |
| AS-011 | Hasta que exista relay/rendezvous (F3), la ruta de datos móviles del modo público no existe; la UI muestra "sin ruta remota disponible" (spec §17 lo exige). | INC-006 | F2.7 |
| AS-012 | En v0.1 solo se emite con la app en primer plano (sin botón de auricular/hardware ni emisión desde pantalla bloqueada). | No especificado | F2 |
| AS-013 | Los valores del presupuesto de rendimiento son iniciales y se calibran tras F0.3/F0.4 en el dispositivo de referencia. | NFR-D02 | F0.4 |
| AS-014 | Dispositivo de referencia de gama baja-media: Android 10+, ~3 GB RAM (modelo concreto por definir con los dispositivos disponibles). | NFR-D02 | F0.2 |
| AS-015 | Código, identificadores, comentarios de código y mensajes de commit en inglés; documentación del proyecto en español (es-MX). | Idioma de la spec | — |
| AS-016 | Escala esperada: decenas de contactos por usuario; listas sin paginación remota. | No especificado | F2 |

## 6. Registro: Open Questions

| ID | Pregunta | Recomendación actual | Bloquea |
|---|---|---|---|
| OQ-001 | ¿Qué significa `live_voice: ask` en voz en vivo? ¿El receptor ve "X quiere hablar" y acepta? ¿Cuánto espera el emisor? | Solicitud con timeout corto (≈10 s); el emisor ve `Conectando` y luego `No disponible` sin detalle; no se captura audio hasta aceptar. | F1.4 |
| OQ-002 | ¿Qué hace `locked_screen_output: notify_only` con el audio? | Se descarta antes de la salida de audio y se muestra una notificación sin contenido; no hay "unirse después". | F2.1 |
| OQ-003 | ¿El emisor debe ver `Bloqueado`? | No: el emisor ve `No disponible` genérico. `Bloqueado` solo describe contactos que **yo** bloqueé. | F1.4 |
| OQ-004 | ¿Cómo anunciar presencia en LAN para que solo pares emparejados la reconozcan, sin ID estable rastreable? | Investigar en F0.2/F0.5: nombre de servicio aleatorio rotativo + reconocimiento mediante handshake autenticado o etiqueta derivada de secreto por par con rotación temporal. | F1.5 |
| OQ-005 | ¿Qué autenticación de paquetes tiene sentido en canal público? | Clave efímera por participante y sesión (consistencia de emisor dentro de la sesión, sin autoridad ni confidencialidad). | F2.6 |
| OQ-006 | ¿Qué arbitraje de turno distribuido usar en canal público sin servidor? | Anuncio de "canal ocupado" + backoff aleatorio + límite de duración; aceptar colisiones residuales. | F2.6 |
| OQ-007 | ¿Qué escáner QR cumple NFR-005 (sin ML Kit/Play Services)? | Evaluar opciones basadas en ZXing o decodificación en Dart; prohibido depender de GMS. | F1.3 |
| OQ-008 | ¿Alternativa accesible a "mantener pulsado" (motricidad, TalkBack)? | Modo opcional "tocar para hablar / tocar para terminar" con corte por límite de duración; no afecta la política del receptor. | F1.7 |
| OQ-009 | ¿Qué muestran las notificaciones en pantalla bloqueada? | `VISIBILITY_PRIVATE` con versión pública genérica ("NearTalk activo"); nombres solo desbloqueado. | F1.8 |
| OQ-010 | ¿Nombre visible autodeclarado o alias local? ¿Cómo sanear? | Alias local editable, inicializado con `display_name` saneado (longitud, controles, caracteres bidi). | F1.3 |
| OQ-011 | ¿El "No molestar" del sistema Android equivale al `DO_NOT_DISTURB` de NearTalk? | Sí: NearTalk nunca es más intrusivo que el sistema. | F1.8 |
| OQ-012 | En 1:1, si ambos pulsan PTT, ¿half-duplex o dos flujos independientes? | Dos sesiones independientes por dirección, cada una sujeta a la política del receptor; la UI prioriza la escucha. Validar en F0.3 (eco/acoplamiento). | F0.6 |

## 7. Registro: Decision Pending (propietario del producto)

| ID | Decisión | Opciones / recomendación | Necesaria antes de |
|---|---|---|---|
| DP-001 | Nombre final del producto | "NearTalk" provisional | Primera publicación (F1.9) |
| DP-002 | Package ID / `applicationId` | Placeholder actual `org.neartalk.neartalk`. Debe ser un dominio inverso controlado por el proyecto. No se puede cambiar tras publicar. | F1.9 (idealmente F0.1) |
| DP-003 | Licencia definitiva y modelo de contribución | Dirección de la spec: app GPL-3.0-or-later, bibliotecas reutilizables MPL-2.0. Contribución recomendada: DCO (`Signed-off-by`), sin CLA. Falta añadir `LICENSE`. | Primer remoto público |
| DP-004 | PTT v0.1: 1:1 estricto o canal grupal mínimo (spec §19.1) | Recomendado: 1:1 estricto. Nota: el canal público (F2) ya requiere audio multi-parte. | F0.6 |
| DP-005 | Salida por defecto con pantalla bloqueada (spec §19.2) | Recomendado: `notify_only` (valor de spec §5). | F2.1 |
| DP-006 | Emparejamiento siempre mutuo y visible en ambos (spec §19.3) | Recomendado: sí. | F0.5 |
| DP-007 | Máximo por transmisión: 30/60/120 s (spec §19.4) | Recomendado: 60 s, configurable localmente. | F1.7 |
| DP-008 | Relay en arquitectura inicial (spec §19.5) | Recomendado (spec): diseñar la abstracción de transporte ahora, implementar en F3. Adoptado provisionalmente en ADR-0002. | F3 |
| DP-009 | Versión mínima de Android (spec §19.6) | Decidir tras F0.3/F0.4. Candidato: API 29 (Android 10); evaluar API 26 si el audio no requiere APIs 29+. Hoy: valor por defecto de Flutter (24). | F1.1 |
| DP-010 | Canales públicos iniciales (spec §19.7) | Spec sugiere `Emergencia 1`, `Emergencia 2`, `Coordinación local`. Mecanismo técnico en OQ-006. | F2.6 |
| DP-011 | Uso de datos móviles (spec §19.8) | Recomendado: desactivado por defecto; activación explícita independiente con aviso de costos. | F2.7 |
| DP-012 | Modelo de identificador humano (spec §19.9) | Aplazado a F3. | F3 |
| DP-013 | Canales de distribución: F-Droid, GitHub Releases, Google Play | Afecta firma, builds reproducibles, declaraciones de servicio foreground y dependencias permitidas. | F1.9 |

---

## 8. Registro de riesgos

Escala: Probabilidad (B/M/A) × Impacto (B/M/A).

| ID | Riesgo | P | I | Mitigación | Fase de control |
|---|---|:-:|:-:|---|---|
| R-001 | Recepción en segundo plano con el motor Dart vivo dentro de un servicio foreground no es fiable (ciclo de vida del engine, muerte del proceso). | M | A | Spike F0.4 con criterios de salida; alternativa documentada en ADR-0002 (motor nativo). | F0.4 |
| R-002 | Latencia/jitter por el cruce Dart↔nativo por frame o pausas de GC. | M | A | Medir en F0.3; elegir mecanismo (FFI vs canales); mover ruta caliente a isolate o a nativo si no cumple presupuesto. | F0.3 |
| R-003 | Restricciones de servicios foreground en Android 14+ (tipos, inicio desde segundo plano, políticas de tiendas). | A | A | Diseñar tipos `mediaPlayback`/`microphone` correctamente; degradación segura (spec §12). | F0.4, F1.8 |
| R-004 | Fabricantes con ahorro de batería agresivo matan el servicio. | A | M | Detectar y comunicar; guía al usuario; nunca afirmar soporte no sostenido. | F1.8 |
| R-005 | Redes con aislamiento de clientes o mDNS bloqueado impiden el descubrimiento. | A | M | Detectar y explicar; hotspot como alternativa (F2.5). | F0.2 |
| R-006 | No existe una implementación Dart auditada de Noise; componer el protocolo introduce errores. | M | A | Primitivas de biblioteca auditada + patrón estándar + vectores de prueba oficiales + revisión externa antes de v1.0. | F0.5 |
| R-007 | Persistencia accidental de audio (logs, crash dumps, cachés, buffers del SO). | M | A | ADR-0005, guardrails de `tool/check.sh`, test de inspección de almacenamiento, logging sanitizado. | F1.7, F1.9 |
| R-008 | Vectores de acoso: spam de Zumbidos, solicitudes de emparejamiento, rastreo de presencia. | M | A | Cuotas en receptor, DND sin bypass, presencia privada (OQ-004), bloqueo inmediato. | F1.4, F2.3 |
| R-009 | Abuso del canal público (saturación, suplantación). | A | M | Límites de duración, backoff, advertencias, sin identidad atribuida; moderación futura. | F2.6 |
| R-010 | Dependencias con Google Play Services (QR, ubicación) violan NFR-005 y bloquean F-Droid. | A | M | Política de dependencias (`RULES.md` §6), OQ-007. | F1.3 |
| R-011 | Consumo de batería en `AVAILABLE` (socket, multicast, servicio). | M | A | Presupuesto en `docs/performance-budget.md`; medir en F0.4. | F0.4 |
| R-012 | Jank en dispositivos de gama baja por decoración visual. | B | M | ADR-0003, guardrail GPU, presupuesto de frames. | Continuo |
| R-013 | "Mantener pulsado" no es accesible para todas las personas. | M | M | OQ-008. | F1.7 |
| R-014 | Fases demasiado grandes o pérdida de contexto entre sesiones. | M | M | Fases pequeñas (`ROADMAP.md`), protocolo de handoff (`AGENTS.md`). | Continuo |
| R-015 | Incompatibilidad de licencias de dependencias con GPL-3.0. | B | M | Revisión de licencia obligatoria antes de añadir dependencias. | Continuo |
| R-016 | Se requieren ≥ 2 dispositivos Android físicos para validar casi todo P0. | A | M | Conseguirlos antes de F0.2; emuladores solo para lógica. | F0.2 |
