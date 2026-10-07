---
title: NearTalk Project Specification
language: es-MX
status: draft-for-implementation
version: 0.2.0
updated: 2026-10-06
primary_platform: Android
license_direction:
  app: GPL-3.0-or-later
  reusable_libraries: MPL-2.0-or-later
  protocol: public-versioned-specification
---

# NearTalk

## 0. Instrucciones para agentes implementadores

Este documento es la fuente de verdad inicial para NearTalk. Priorizar, en este orden:

1. Control y consentimiento del receptor.
2. Audio estrictamente efímero.
3. Funcionamiento local sin Internet ni servidor obligatorio.
4. Seguridad criptográfica con bibliotecas auditadas.
5. UX simple y social sin convertir la aplicación en una fuente de acoso.

No inventar características que contradigan las invariantes de la sección 3. Si un requisito de plataforma entra en conflicto con ellas, degradar la capacidad (por ejemplo, no recibir con pantalla bloqueada) en vez de relajar la privacidad o el control del receptor.

Palabras normativas: **DEBE**, **NO DEBE**, **DEBERÍA**, **PUEDE** se interpretan como requisitos de implementación.

## 1. Resumen del producto

NearTalk es una aplicación FOSS de voz en directo, estilo *push to talk* (PTT), para amigos, familia y equipos pequeños. Funciona primero en redes cercanas: misma Wi-Fi, hotspot local, Wi-Fi Direct o Wi-Fi Aware cuando el hardware lo permita. Internet es opcional y nunca condición necesaria para usar el producto en local.

El modelo es una conversación de voz en vivo, no mensajería de voz. Mantener pulsado transmite; soltar termina. Si el receptor no escucha en ese instante, el audio se pierde. NearTalk no conserva notas de voz, grabaciones, buzón de audio, transcripciones ni historial reproducible.

La diferencia esencial frente a aplicaciones intrusivas de walkie-talkie es que el receptor conserva el control: autoriza por contacto, puede cambiar a No molestar o desconectarse con un toque, y nadie puede anular esas elecciones.

Además del modo privado por contactos, NearTalk tendrá un **modo público de emergencia**. Es un canal abierto, comparable a sintonizar una frecuencia: cualquiera que entre al mismo canal puede escuchar y, si el canal le concede turno, transmitir. Este modo prioriza que el mensaje llegue mediante cualquier transporte disponible sobre fidelidad de voz o privacidad.

## 2. Objetivo y alcance

### Objetivo principal

Entregar una experiencia de voz de baja latencia, usable con pantalla bloqueada cuando el usuario lo autorice, sin depender de una nube o cuenta central.

### Casos de uso prioritarios

- Dos o más teléfonos en una casa, oficina, escuela, evento, campamento o red de emergencia local sin Internet.
- Comunicación rápida entre contactos ya verificados.
- Interacción social breve mediante voz en vivo y Zumbidos limitados.
- Uso por Bluetooth o por la salida de audio configurada por el receptor.
- Difusión de voz en una frecuencia pública de emergencia mediante datos, Wi-Fi local o Wi-Fi Direct.

### Fuera del alcance de v0.1

- Mensajes de audio diferidos, reproducción posterior, reenvíos o descarga de contenido.
- Descubrimiento público, PIN público, directorio de usuarios o contacto de desconocidos.
- Cuentas obligatorias, números telefónicos obligatorios o agenda de contactos obligatoria.
- Interconexión remota universal sin relay. Fuera de LAN, NAT y redes móviles pueden requerir infraestructura opcional.
- Paridad total con iOS en la primera versión; Android es la plataforma de referencia inicial.
- Identificadores humanos permanentes, listas de familia/amigos y canales de trabajo; se diseñarán como una fase posterior.

## 3. Invariantes de producto

| ID | Invariante | Interpretación operativa |
|---|---|---|
| INV-001 | Audio efímero | Los frames de audio solo existen en memoria volátil durante la sesión y un jitter buffer mínimo. Al acabar o rechazar la sesión se descartan. |
| INV-002 | Sin bandeja de entrada | Si un audio no fue escuchado en vivo, no existe ninguna forma de recuperarlo, reproducirlo, descargarlo ni reenviarlo. |
| INV-003 | Receptor soberano | La política local del receptor decide si acepta voz, Zumbidos, notificaciones y salida de audio. El emisor nunca puede anularla. |
| INV-004 | Sin servidores obligatorios | Dos dispositivos conectados a una misma red local deben poder emparejarse y hablar sin Internet ni backend propio. |
| INV-005 | Red local no confiable | La voz y los eventos de control se autentican y cifran extremo a extremo; una Wi-Fi local no se considera segura por sí sola. |
| INV-006 | Consentimiento explícito | Agregar un contacto no concede automáticamente el derecho de reproducir audio en el dispositivo receptor. |
| INV-007 | Límites verificables | Cuotas como la de Zumbidos se aplican en el receptor, no solo en la interfaz emisora. |
| INV-008 | Presencia visible | Mientras la aplicación esté disponible para recibir en segundo plano, debe mostrar un indicador persistente propio de la plataforma. |
| INV-009 | Emergencia explícita | El modo público se activa solo tras una advertencia clara y siempre muestra que se está en un canal abierto. |
| INV-010 | Alcance degradable | En emergencia se adapta codec, latencia y transporte para maximizar la probabilidad de entrega sin falsear cobertura o disponibilidad. |

## 4. Estados de recepción

```text
OFFLINE
  └─ no se anuncia presencia ni se aceptan sesiones

AVAILABLE
  └─ acepta voz de contactos autorizados

FAVORITES_ONLY
  └─ acepta voz únicamente de contactos marcados favoritos

DO_NOT_DISTURB
  └─ descarta voz y Zumbidos; no guarda contenido para después
```

| Estado | Voz entrante | Zumbido | Presencia | Persistencia |
|---|---|---|---|---|
| `OFFLINE` | Rechazar | Rechazar | No anunciar | Ninguna |
| `AVAILABLE` | Aceptar si el contacto tiene permiso | Según permiso | Anunciar localmente | Ninguna |
| `FAVORITES_ONLY` | Aceptar solo favoritos autorizados | Solo favoritos autorizados | Anunciar localmente | Ninguna |
| `DO_NOT_DISTURB` | Rechazar o descartar antes de salida de audio | Rechazar | Puede anunciar DND sin revelar detalle | Ninguna |

Regla absoluta: `DO_NOT_DISTURB` no tiene bypass por contacto, grupo, Zumbido, prioridad del emisor ni cliente modificado.

## 4A. Modo público de emergencia

### Propósito

Este modo habilita comunicación de voz abierta cuando las personas cercanas no están emparejadas o cuando una situación requiere coordinarse rápidamente. La metáfora es una radio: los participantes seleccionan una frecuencia/canal y comparten el medio. No sustituye los servicios de emergencia ni garantiza que alguien esté escuchando.

### Activación y advertencia

La primera activación y cada cambio a un canal público DEBEN mostrar una advertencia de confirmación:

```text
MODO PÚBLICO DE EMERGENCIA

Vas a escuchar y posiblemente transmitir en un canal abierto.
No compartas información médica, ubicación exacta, contraseñas
ni otros datos sensibles. La voz puede ser oída o grabada por
personas desconocidas. NearTalk no sustituye a los servicios de emergencia.

[Cancelar] [Entrar al canal]
```

La UI debe mantener una banda de alto contraste que diga `CANAL PÚBLICO DE EMERGENCIA · <canal>` y ofrecer `Salir del canal` permanentemente. El usuario elige si permite reproducción por altavoz en pantalla bloqueada; la entrada al canal no debe habilitarlo de forma implícita.

### Propiedades del modo

| Propiedad | Decisión |
|---|---|
| Audiencia | Abierta para quien pueda alcanzar el canal. No requiere contacto previo. |
| Confidencialidad | No se debe prometer. El canal puede proteger paquetes contra manipulación oportunista, pero se considera público para el usuario. |
| Identidad | En la primera fase, identidad efímera de sesión; no se requieren ni se muestran nombres de usuario permanentes. |
| Entrega | Mejor esfuerzo. La aplicación muestra transporte y conectividad conocidos, nunca una garantía de alcance. |
| Prioridad | Cobertura, tolerancia a pérdida y comprensión de voz por encima de fidelidad musical o latencia mínima. |
| Persistencia | Sigue siendo cero: tampoco existe grabación, inbox ni repetición en modo público. |
| Control de turno | PTT y arbitraje local para evitar transmisiones simultáneas; no se promete eliminar colisiones de radio. |
| Zumbidos | Desactivados. No son apropiados para un canal público de emergencia. |

### Canales iniciales

La app puede exponer una lista pequeña de etiquetas locales, por ejemplo `Emergencia 1`, `Emergencia 2` y `Coordinación local`. Internamente cada una debe ser un `channel_id` estable y versionado, no un nombre traducido. Más adelante, los canales de familia, amigos y trabajo usarán el mismo concepto de canal con control de membresía, pero no forman parte de la v0.1.

### Uso responsable

- El modo no debe llamarse ni presentarse como una línea oficial de auxilio.
- No debe incluir alarmas invasivas, Zumbidos, búsqueda de desconocidos ni perfilado de usuarios.
- Debe permitir silenciar la reproducción o salir de inmediato.
- El cliente debe avisar si está utilizando datos móviles, ya que puede haber costos y la conectividad dependerá de la red disponible.
- No se deben atribuir nombres, credenciales, ubicación o autoridad a los participantes sin un mecanismo de verificación futuro.

## 5. Modelo de permisos

Los permisos son locales, por contacto y revocables. El valor inicial al emparejar debe ser conservador.

```yaml
contact_policy:
  live_voice: ask_or_block       # allow | ask_or_block | block
  locked_screen_output: notify_only  # speaker | notify_only | block
  buzz: favorites_only           # allow | favorites_only | mute | block
  output_route: follow_system    # speaker | earpiece | bluetooth | follow_system
  favorite: false
  blocked: false
```

`blocked: true` tiene precedencia sobre todas las demás propiedades. El usuario debe poder bloquear o silenciar durante una recepción desde la notificación y desde la pantalla activa.

## 6. Funcionalidad PTT

### Flujo nominal

1. El usuario selecciona un contacto o canal autorizado.
2. Mantiene pulsado el botón PTT.
3. La aplicación comprueba el estado conocido y solicita una sesión efímera.
4. El receptor autentica al emisor y aplica su política local.
5. Si acepta, el emisor captura micrófono y transmite frames Opus cifrados.
6. El receptor reproduce con un jitter buffer corto.
7. Al soltar PTT, perder conectividad, denegar o agotar el tiempo, ambos extremos destruyen el estado de la sesión.

### Reglas

- La UI DEBE indicar claramente `Conectando`, `Hablando`, `No disponible`, `No molestar` o `Bloqueado`, sin revelar más de lo necesario.
- La duración máxima inicial recomendada por pulsación es 60 segundos; debe ser configurable localmente.
- El receptor DEBE controlar la salida de audio y el foco de audio del sistema.
- Si existe una llamada telefónica, alarma u otro caso de alta prioridad, NearTalk DEBERÍA rechazar o silenciar el stream según la política de sistema.
- No se debe guardar audio para manejar reconexiones. Una pérdida de red termina el stream.

## 7. Audio efímero

### Definición

Audio efímero significa que NearTalk no implementa una funcionalidad de mensaje de voz. El audio es un flujo en tiempo real y no un objeto del producto.

### Obligaciones de implementación

- NO escribir PCM, frames Opus, jitter buffers ni claves de sesión a archivos, base de datos, caché persistente, *crash dump* o registro de depuración.
- Mantener buffers de RAM tan pequeños como sea compatible con la estabilidad de audio.
- Al finalizar la sesión: parar captura/reproducción, invalidar la clave de sesión, liberar buffers y eliminar referencias.
- Desactivar por defecto diagnósticos que puedan capturar rutas, payloads o muestras de audio.
- No mostrar elementos de UI como `reproducir`, `historial`, `mensaje perdido`, `descargar` o `reenviar` para voz.

### Matiz importante

No se puede garantizar que un sistema operativo comprometido, grabador externo, captura Bluetooth o una persona con otro dispositivo no grabe el sonido. La garantía del producto es: NearTalk no almacena ni reexpone el contenido de audio recibido o emitido.

### Perfil de audio de emergencia

Cuando `emergency_public_mode = true`, el motor de adaptación debe elegir una configuración orientada a inteligibilidad y alcance:

```yaml
emergency_audio_profile:
  codec: opus
  channels: 1
  target_bitrate_kbps: 8_to_16
  frame_duration_ms: 20_or_40
  inband_fec: enabled_when_supported
  discontinuous_transmission: enabled_when_safe
  jitter_buffer: adaptive
  priority: delivery_and_intelligibility_over_fidelity
```

Los valores definitivos se deben medir en dispositivos y redes reales. El requisito no es un bitrate específico: es degradar de manera controlada, conservar voz comprensible y no bloquear la transmisión porque una red no permita calidad alta.

## 8. Zumbido

Un Zumbido es un evento autenticado breve: vibración + sonido opcional + animación. No es urgente y debe obedecer la política del receptor.

```yaml
buzz_policy:
  max_burst: 3
  burst_window_seconds: 60
  sender_cooldown_after_burst_seconds: 45
  max_per_contact_per_10_minutes: 10
  dnd_bypass: false
  custom_loud_sounds: false
```

### Validación en ambos extremos

- El emisor debe deshabilitar visualmente el cuarto Zumbido y mostrar el tiempo de espera.
- El receptor debe mantener su propia ventana de cuotas por identidad verificada y descartar los eventos excedentes.
- El receptor no debe reproducir ni vibrar por eventos descartados.
- El Zumbido debe poder silenciarse o bloquearse por contacto sin bloquear necesariamente la voz.

## 9. Topología de red y transportes

### Prioridad de implementación

| Orden | Transporte | Requiere Internet | Requiere servidor | Objetivo |
|---:|---|---:|---:|---|
| 1 | LAN Wi-Fi con mDNS/NSD | No | No | MVP confiable y universal dentro de una red local |
| 2 | Hotspot local | No | No | Usar un teléfono como red temporal |
| 3 | Wi-Fi Direct | No | No | Android sin router |
| 4 | Wi-Fi Aware | No | No | Cercanía sin infraestructura cuando el hardware lo soporte |
| 5 | Datos móviles / Internet | Sí | A veces | Unir un canal público más allá de la cercanía física |
| 6 | Relay autoalojable opcional | Sí | Sí, elegido por usuario o comunidad | Fallback remoto sin servicio central obligatorio |

### Decisiones

- El protocolo de sesión debe ser independiente del transporte.
- El descubrimiento local no debe exponer contactos públicamente. Solo pares emparejados deben poder interpretar una presencia como identidad conocida.
- La aplicación debe detectar capacidad de Wi-Fi Direct/Aware y degradar con claridad a LAN/hotspot.
- El modo público de emergencia puede elegir el mejor transporte disponible por paquete o por sesión: Wi-Fi local, Wi-Fi Direct, Wi-Fi Aware o datos. La selección debe ser observable en la UI avanzada.
- Para acceso remoto por datos/Internet, no prometer conectividad universal sin relay o infraestructura de rendezvous. El relay, si existe, debe reenviar paquetes cifrados sin acceso al audio y poder autoalojarse.
- En v0.1, varios transportes son alternativas de conectividad, no una malla multi-salto. Reenviar voz de un teléfono a otro para ampliar alcance es una fase posterior: consume batería, complica prevención de bucles y puede afectar privacidad y latencia.

### Selección de transporte en emergencia

```text
1. Mantener el enlace local directo ya activo, si existe.
2. Preferir Wi-Fi LAN o hotspot para pares en la misma zona.
3. Intentar Wi-Fi Direct / Wi-Fi Aware cuando el hardware lo soporte.
4. Si el usuario permite datos y existe una ruta remota configurada, usar Internet.
5. Si no hay ruta, indicar "sin enlace disponible"; nunca simular presencia ni entrega.
```

La política exacta debe considerar batería, metered data y calidad observada. La aplicación nunca debe activar datos móviles sin permiso del usuario.

## 10. Arquitectura lógica

```text
UI / Jetpack Compose
        |
Policy Engine  <--- estado local, permisos, DND, cuotas y modo de canal
        |
Session Manager <--- autenticación, negociación, ciclo de sesión y arbitraje PTT
        |
Audio Engine <---- micrófono, Opus, jitter buffer, foco de audio
        |
Transport Manager <--- LAN | hotspot | Wi-Fi Direct | Wi-Fi Aware | Internet opcional
        |
Secure Channel <--- acuerdo de claves + AEAD + anti-replay
```

### Módulos sugeridos

```text
neartalk/
  android-app/          # UI, servicios Android, permisos, integración de audio
  core-protocol/        # tipos de mensajes, máquinas de estado, versionado
  core-crypto/          # envoltorio pequeño sobre biblioteca criptográfica auditada
  core-audio/           # Opus, captura, jitter buffer, pruebas de calidad
  transport-lan/        # mDNS/NSD y sockets locales
  transport-direct/     # Wi-Fi Direct y Wi-Fi Aware
  emergency-channels/   # modo público, IDs de canal, reglas de turno y adaptación
  relay/                # opcional y autoalojable; no requerido por v0.1
  docs/                 # especificación, modelo de amenazas y ADRs
  integration-tests/    # dos o más dispositivos/emuladores y pruebas de protocolo
```

## 11. Identidad, emparejamiento y cifrado

### Identidad

Cada instalación genera una identidad local. La clave privada permanece en el almacén seguro del sistema cuando exista. No usar identificadores publicitarios, números de teléfono ni cuentas como identidad criptográfica.

### Emparejamiento QR

El QR debe incluir, como mínimo:

```yaml
pairing_payload:
  protocol_version: 1
  device_public_key: bytes
  device_id: opaque_random_identifier
  display_name: optional_string
  pairing_nonce: random_one_time_value
  expiration: optional_short_timestamp
```

El otro dispositivo muestra la huella de seguridad antes de habilitar voz. El flujo definitivo de aceptación mutua debe decidirse antes de P0; por defecto, ambas partes deben confirmar.

### Seguridad del canal

- Usar construcción estándar y bibliotecas auditadas para acuerdo de claves, firma/autenticación, cifrado autenticado y anti-replay.
- No implementar primitivas criptográficas propias.
- Usar claves de sesión nuevas por transmisión o por sesión corta; no reutilizar nonces.
- Autenticar eventos de control, incluida la negociación, el cierre, Zumbidos y cambios de presencia.
- Diseñar para que un relay opcional no pueda leer contenido.

La selección exacta de librería y patrón de protocolo es una decisión de arquitectura (ADR) previa a enviar audio real. Candidatos a evaluar: bibliotecas modernas y mantenidas que ofrezcan X25519, Ed25519 y AEAD, o una implementación auditada de un patrón Noise adecuado.

## 12. Android y pantalla bloqueada

### Requisitos Android

- Mientras el usuario esté en `AVAILABLE` o `FAVORITES_ONLY`, usar un servicio foreground apropiado para recepción de audio y mostrar notificación persistente.
- La notificación debe exponer acciones rápidas: `No molestar` y `Desconectar`.
- La interfaz debe reflejar la salida activa: altavoz, auricular o Bluetooth.
- Solicitar permisos de micrófono y notificaciones de forma contextual, explicando el beneficio.
- Respetar foco de audio y modos DND del sistema. No intentar evadir las políticas del sistema operativo.

### Degradación segura

Si una versión de Android, fabricante, ahorro de batería o permiso impide recepción confiable con pantalla bloqueada, la app debe comunicarlo y pasar a notificación o recepción solo en primer plano. No afirmar soporte donde no pueda sostenerse.

## 13. Diseño UX

### Pantalla principal

Elementos permanentes:

- Estado de recepción grande y tocable: `Disponible`, `Solo favoritos`, `No molestar` o `Desconectado`.
- Lista corta de contactos emparejados con estado de disponibilidad con privacidad.
- Botón PTT grande para el destinatario seleccionado.
- Acción secundaria `Zumbido`, visualmente menos dominante que PTT.
- Acceso inmediato a ajustes de salida de audio y bloqueo.

### Reglas de lenguaje

- Decir `No molestar` y `Desconectado`, no mensajes ambiguos como `ausente` cuando la política es una elección.
- Antes de habilitar salida por pantalla bloqueada, explicar qué contacto podrá iniciar audio y cómo desactivarlo.
- Evitar gamificación que presione a estar disponible o recompense interrupciones.
- No mostrar últimos vistos, indicadores de lectura ni historial de voz en v0.1.

## 14. Modelo de amenazas y mitigaciones

| Amenaza | Mitigación requerida |
|---|---|
| Persona no autorizada en la misma Wi-Fi | Autenticación de identidad y cifrado E2E antes de audio. |
| Cliente emisor modificado para spam | El receptor valida cuotas, DND, bloqueos y firmas. |
| Contacto abusivo | Bloquear/silenciar desde recepción y notificación; permisos por contacto. |
| Dispositivo extraviado | Claves en almacén seguro; revocación de contacto y reemparejamiento. |
| Relay curioso | Paquetes cifrados extremo a extremo; relay no interpreta identidad de aplicación más allá de lo imprescindible. |
| Fuga por telemetría | Telemetría desactivada por defecto; sin payloads de audio ni claves en logs. |
| Interrupción en situación sensible | DND sin bypass, integración de foco de audio, control de pantalla bloqueada. |
| Escucha maliciosa en canal público | Advertencia previa, etiqueta visible de canal abierto, sin promesa de confidencialidad ni identidad verificada. |
| Saturación del canal público | PTT, límites de duración, backoff, detección de colisión y futura moderación/roles si se requieren. |
| Consumo inesperado de datos | Consentimiento independiente para datos móviles, indicador de transporte y opción de limitar uso medido. |

## 15. Requisitos funcionales iniciales

| ID | Requisito | Prioridad |
|---|---|---:|
| FR-001 | Emparejar dos dispositivos por QR sin cuenta central. | P0 |
| FR-002 | Descubrir pares emparejados en la misma LAN sin Internet. | P0 |
| FR-003 | Hacer PTT uno a uno con voz Opus cifrada. | P0 |
| FR-004 | Ofrecer `AVAILABLE`, `DO_NOT_DISTURB` y `OFFLINE`. | P0 |
| FR-005 | Garantizar que el audio no persista ni se pueda reproducir después. | P0 |
| FR-006 | Mostrar notificación persistente mientras el dispositivo está disponible para recibir. | P0 |
| FR-007 | Permitir bloquear y revocar permisos por contacto. | P0 |
| FR-008 | Gestionar foco de audio y rutas de salida. | P1 |
| FR-009 | Implementar `FAVORITES_ONLY` y permisos por contacto para pantalla bloqueada. | P1 |
| FR-010 | Implementar Zumbido con límites locales y remotos. | P1 |
| FR-011 | Soportar hotspot local. | P1 |
| FR-012 | Activar modo público de emergencia con advertencia explícita, canales predefinidos y audio efímero. | P1 |
| FR-013 | Adaptar codec y política de transporte de emergencia para alcance e inteligibilidad. | P1 |
| FR-014 | Añadir Wi-Fi Direct y/o Wi-Fi Aware según hardware. | P2 |
| FR-015 | Añadir identificadores humanos, contactos de familia/amigos y canales de trabajo con membresía. | P2 |
| FR-016 | Añadir relay opcional autoalojable para Internet. | P3 |
| FR-017 | Explorar malla multi-salto con controles de batería, privacidad y prevención de bucles. | P3 |

## 16. Requisitos no funcionales

| ID | Requisito |
|---|---|
| NFR-001 | Latencia de voz objetivo en LAN: percepción conversacional fluida, con medición y pruebas de red reales. |
| NFR-002 | La aplicación debe seguir siendo utilizable sin Internet si existe conectividad Wi-Fi local. |
| NFR-003 | El diseño debe tolerar pérdida de paquetes y variación de red sin escribir audio a disco. |
| NFR-004 | Todo mensaje de control y audio debe incluir versionado de protocolo. |
| NFR-005 | La aplicación debe poder compilarse y ejecutarse sin SDK o servicio propietario obligatorio aparte de los requisitos de plataforma. |
| NFR-006 | Los cambios de protocolo incompatibles deben fallar de forma explícita y segura. |
| NFR-007 | Pruebas automatizadas deben cubrir DND, bloqueo, cuotas de Zumbido, anti-replay y ausencia de persistencia. |

## 17. Criterios de aceptación de la primera demo

- Dos Android conectados al mismo router sin Internet se emparejan por QR.
- Ambos se descubren sin backend y eligen el contacto correcto.
- Un contacto autorizado puede transmitir al mantener PTT y la voz se escucha en vivo.
- Al terminar, no existe archivo ni control de UI que permita oír el audio otra vez.
- Si el receptor cambia a `DO_NOT_DISTURB`, el emisor no consigue hacer sonar ni vibrar el dispositivo y no queda audio pendiente.
- Bloquear un contacto impide nuevas sesiones y eventos de Zumbido de inmediato.
- Tres Zumbidos se entregan según política; el cuarto se descarta en el receptor durante la ventana activa.
- El usuario puede desconectarse desde una notificación persistente en un toque.
- Una inspección de logs, cachés y almacenamiento de la aplicación no encuentra datos de audio persistentes.
- Al entrar a un canal público de emergencia, la aplicación exige confirmación, muestra la advertencia persistente y desactiva Zumbidos.
- Con dos dispositivos en LAN sin Internet, ambos pueden hablar en el mismo canal público de emergencia sin haberse agregado como contactos.
- Si el usuario no autorizó datos móviles, la aplicación no usa datos para el canal público y explica que no hay ruta remota disponible.
- El perfil de emergencia se puede activar y verificar mediante telemetría local de calidad sin guardar contenido de audio.

## 18. Plan de implementación

### Fase 0 — decisiones antes de código de producción

1. Elegir nombre final, package ID, licencia y modelo de contribución.
2. Crear ADRs para criptografía, transporte LAN, codec, persistencia cero y políticas de foco de audio.
3. Definir wire format versionado y suite de pruebas de protocolo.
4. Crear prueba técnica de descubrimiento LAN y stream Opus entre dos Android.

### Fase 1 — MVP local P0

1. Identidad local y almacenamiento seguro de claves.
2. Emparejamiento QR mutuo.
3. Descubrimiento LAN de pares ya emparejados.
4. Motor PTT uno a uno con canal seguro y Opus.
5. Estados `AVAILABLE`, `DO_NOT_DISTURB`, `OFFLINE`.
6. Servicio foreground, notificación persistente y controles de salida.
7. Pruebas de no persistencia de contenido.

### Fase 2 — control social seguro P1

1. Favoritos y permisos detallados por contacto.
2. Zumbido con cuotas aplicadas por receptor.
3. Hotspot local, Bluetooth y manejo afinado de foco de audio.
4. Flujo de bloqueo y silenciado desde la notificación.
5. Modo público de emergencia, advertencia, canales predefinidos y perfil de audio de alcance.

### Fase 3 — extensiones P2/P3

1. Wi-Fi Direct y Wi-Fi Aware con detección de capacidades.
2. Identificadores humanos opcionales, relaciones de familia/amigos y canales de trabajo con membresía.
3. Grupos pequeños y arbitraje de quién habla.
4. Relay opcional autoalojable y cifrado E2E remoto.
5. Investigación de malla multi-salto para ampliar alcance en emergencia.
6. Investigación e implementación específica para iOS.

## 19. Decisiones pendientes

1. ¿PTT de v0.1 será estrictamente uno a uno o incluirá un canal grupal mínimo?
2. ¿Cuál será la política predeterminada de salida de audio para recepción con pantalla bloqueada?
3. ¿La aceptación de emparejamiento siempre debe ser mutua y visible en ambos teléfonos? Recomendación: sí.
4. ¿Qué límite máximo por transmisión resulta cómodo: 30, 60 o 120 segundos?
5. ¿Se incluye relay autoalojable desde la arquitectura inicial o se aplaza hasta validar el MVP local? Recomendación: diseñar la abstracción, aplazar la implementación.
6. ¿Qué versión mínima de Android permite cumplir de manera confiable con foreground service, permisos y networking local?
7. ¿Qué canales públicos iniciales se incluyen y qué mecanismo de arbitraje PTT se necesita para evitar que todos hablen a la vez?
8. ¿En qué condiciones se permite usar datos móviles: siempre con confirmación, solo bajo Wi-Fi ausente o con un presupuesto configurable?
9. ¿Qué modelo de identificador humano posterior equilibra facilidad de uso y privacidad: alias local, clave corta verificable o invitación QR?

## 20. Regla de decisión final

Ante cualquier propuesta nueva, aprobarla solo si responde **sí** a estas cuatro preguntas:

1. ¿El receptor conserva un control simple, visible y revocable?
2. ¿La función sigue funcionando sin Internet cuando se usa en local?
3. ¿El audio sigue siendo estrictamente efímero?
4. ¿La función reduce o, al menos, no aumenta el potencial de acoso o interrupción?
5. Si es modo público, ¿el usuario entiende que no hay garantía de confidencialidad ni alcance?

Si alguna respuesta es `no`, la propuesta requiere rediseño antes de implementarse.
