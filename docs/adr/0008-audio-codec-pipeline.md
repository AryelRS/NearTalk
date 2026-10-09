# ADR-0008: Codec y pipeline de audio

- **Estado:** Accepted (2026-10-07) — criterios de F0.3 cumplidos en dos dispositivos, en router y hotspot, con la
  ruta de media (DP-014) y jitter buffer adaptativo; seguimientos en "Seguimiento"
- **Fecha:** 2026-10-06 (propuesta) · 2026-10-07 (aceptación)
- **Decisores:** arquitectura
- **Relacionado:** spec §6, §7, FR-003, FR-013, NFR-001, NFR-003, R-002, ADR-0002, ADR-0005

## Contexto

Voz en vivo con latencia conversacional, tolerante a pérdida, sin tocar disco, con perfil de emergencia
(Opus mono 8–16 kbps, FEC, DTX; spec §7).

## Opciones a evaluar

| Tema | Opciones |
|---|---|
| Codec | **libopus vía NDK** (BSD-3, control total de FEC/DTX/bitrate/frame) vs. Opus de `MediaCodec` (encoder solo API 29+, control limitado) |
| E/S de audio | `AudioRecord`/`AudioTrack` (Kotlin, `VOICE_COMMUNICATION` con AEC/NS de plataforma) vs. AAudio/Oboe (C++, menor latencia) |
| Frontera Dart↔nativo por frame | `dart:ffi` síncrono a biblioteca C vs. `BasicMessageChannel` binario vs. Pigeon |
| Jitter buffer | Nativo, adaptativo, objetivo 40–60 ms |

## Propuesta inicial

libopus vía NDK, frames de 20 ms, mono, 16–24 kbps en perfil normal; `AudioRecord`/`AudioTrack` con
`VOICE_COMMUNICATION` primero (más simple); Oboe solo si no se cumple el presupuesto de latencia. Frontera
elegida por medición.

## Criterios de salida de F0.3

- ✅ Latencia boca-oído en LAN ≤ 150 ms p50 y ≤ 250 ms p95 (`docs/performance-budget.md` §2) entre dos dispositivos:
  con la ruta de media y jitter buffer adaptativo, 64–81 ms en router y 86–142 ms en hotspot.
- ✅ Voz inteligible con 10 % de pérdida simulada (prueba de escucha).
- ✅ Ningún archivo creado durante 50 sesiones (inspección del directorio de datos).
- ✅ CPU durante transmisión/recepción dentro de presupuesto (< 15 % de un núcleo con complejidad 3).

## Resultados del spike (2026-10-07)

`spikes/audio/` (ver su `README.md`): libopus 1.6.1 compilado desde fuente con el NDK (tarball oficial verificado por
SHA-256 en CMake), AAudio en C con el preset de captura `VOICE_COMMUNICATION`, jitter buffer fijo en el callback de
reproducción y ruta caliente en un isolate Dart con `dart:ffi`. Redmi Note 9S (Android 12) y HONOR ELN-W09
(Android 13) en el router doméstico, 20 s por sentido. Latencia con las marcas de tiempo de AAudio y los relojes
alineados por ping (RTT ~6 ms; deriva < 1 ms por sesión).

**Latencia boca-oído (p50 por sentido, ms):**

| Configuración | Redmi → HONOR | HONOR → Redmi | Captura → llegada | Llegada → altavoz |
|---|---|---|---|---|
| Ruta de voz (`USAGE_VOICE_COMMUNICATION`), JB 60 ms | 153 | 151 | 28–29 | 122–124 |
| Ruta de voz, JB 40 ms (4 ejecuciones, incluidas las de pérdida y complejidad 3) | 128–170 | 136–184 | 28–30 | 99–156 |
| Ruta de voz, JB 20 ms | 177 | 144 | 28–29 | 116–148 |
| **Ruta de media (`USAGE_MEDIA`), JB 40 ms** | **61** | **59** | 28–29 | 31–32 |

- Dentro de cada sesión la latencia es casi constante (p95 − p50 ≤ 2 ms), pero **cambia de una sesión a otra**. La
  parte que varía es la salida.
- **Ruta de voz:** el sistema no concede `LOW_LATENCY` (modo `NONE`, ráfagas de 20 ms). En 50 sesiones locales,
  llegada → altavoz fue de 30 a 120 ms según la sesión. Con JB de 40 ms, 4 de 8 sesiones entre dispositivos superaron
  el presupuesto de p50 ≤ 150 ms.
- **Ruta de media:** concede `LOW_LATENCY` (ráfagas de 2 ms, búfer de 4 ms): ~60 ms de punta a punta, con margen para
  un jitter buffer adaptativo. A cambio, no sale por el auricular ni por Bluetooth HFP, sigue el volumen multimedia y
  la AEC de la captura no tiene garantizada la referencia de eco → **DP-014**.
- El tamaño del jitter buffer no es lo que domina: con 20 ms la latencia no bajó.

**Pérdida del 10 %** (descarte aleatorio reproducible en el receptor, JB 40 ms, ruta de voz):

| | Tramas perdidas | Recuperadas con FEC | Ocultadas (PLC) |
|---|---|---|---|
| FEC activado (sesión con más margen) | 85 | 78 | 10 |
| FEC activado (sesión con menos margen) | 85 | 39 | 56 |
| FEC desactivado | 85 | 0 | 87–88 |

FEC necesita que el paquete siguiente haya llegado cuando toca reproducir el perdido: rinde con al menos una trama de
margen sobre el jitter real. La inteligibilidad falta por evaluarla escuchando.

**Frontera Dart↔nativo** (latencia de entrega de cada trama a Dart, 50 tramas/s durante 10 s):

| | Canal de plataforma (hilo Kotlin → hilo principal → Dart) | `dart:ffi` en un isolate de trabajo |
|---|---|---|
| UI en reposo, p50 / p99 / máx (ms) | 0,5–1,1 / 1,0–2,9 / 8,7–20,4 | 0,1 / 0,8–0,9 / 2,1–4,2 |
| UI bloqueada 30 ms cada 100 ms | 0,5–1,2 / **29–31** / 32–35 | 0,0–0,1 / **0,3–1,4** / 0,9–5,8 |

El canal de plataforma hereda el jank de la UI; el isolate con FFI no se entera (R-002).

**CPU** (todo el proceso en `profile`, UI incluida, % de un núcleo): emisor 15–17 % con complejidad 5
(codificación 1,9–2,2 ms por trama) → **3,6–10,5 % con complejidad 3** (0,3–1,1 ms); receptor 3–11 %.

**Persistencia:** 50 sesiones de captura → codificación → decodificación → reproducción en cada dispositivo: ningún
archivo nuevo; solo cambió `files/profileInstalled`, que escribe `androidx.profileinstaller` al arrancar la app, sin
relación con el audio.

**Otros:** 0 xruns en captura y reproducción; tamaño medio de paquete 11–18 kbps con objetivo 24 kbps (VBR con voz y
silencios); MIUI no permite `pm grant` ni `install -g` (el spike pide el micrófono en pantalla) y Google Play
Protect retiene una instalación por USB hasta que alguien la confirma.

**Hotspot de la HONOR sin Internet** (ruta de media, receptor silenciado; captura → llegada p50 23–33 ms, p99 53–132
ms, máx. 212 ms):

| Jitter buffer | HONOR recibe, p50 | Redmi recibe, p50 | Tardíos |
|---|---|---|---|
| Fijo 40 ms | 155 | 77 | 0,5 % / **4 %** |
| Fijo 60 ms | 92 | **221** | 0 / 0,2 % |
| Fijo 100 ms | 117 | **265** | 0 |
| **Adaptativo** desde 40 ms (2 ejecuciones) | **86–95** | **124–142** | ≤ 0,4 % |

El jitter buffer fijo arrastra toda la sesión el retraso con el que arranca: si los primeros paquetes llegan en ráfaga
(ahorro de energía del Wi-Fi), llegada → altavoz se queda en 194–238 ms con un objetivo de 60–100 ms. El adaptativo del
spike (un paquete tardío sube el objetivo una trama e inserta una trama ocultada; 100 ms por encima del objetivo + 1
descarta la más antigua; 10 s sin cambios baja el objetivo; techo de 200 ms) cumple p50 ≤ 150 ms en el hotspot con
≤ 0,4 % de tardíos. Mejoras para producto: recortar también al bajar el objetivo y hacer las inserciones y los recortes
en silencios o con estiramiento temporal.

**Prueba de escucha e incidente (2026-10-07):** con la ruta de media y el volumen multimedia a 5–6/15 no se oyó nada:
los medidores mostraron voz a −31…−43 dBFS RMS (un tono de prueba a −18 dBFS sí se oyó). Al repetir con +12 dB de
ganancia y el volumen al máximo, el altavoz del receptor llegó al micrófono del emisor y el bucle acústico produjo un
pitido muy fuerte; la prueba se detuvo en el acto. Consecuencias: regla de seguridad en `docs/testing.md` §7.3,
receptor silenciado por defecto en el spike, R-019 (control automático de ganancia con limitador y detección del
pitido en F1.7).

**Prueba de escucha (2026-10-07, segura según §7.3):** HONOR junto al PC, que leía diez frases numeradas con voz
sintética; Redmi en otro espacio, con volumen multimedia al máximo; solo HONOR → Redmi, 10 % de pérdida, jitter buffer
adaptativo, ruta de media. Con FEC (122 de 138 tramas perdidas recuperadas, 20 ocultadas, p50 64 ms) y sin FEC (141
ocultadas, p50 81 ms): **se entiende bien y no se aprecia diferencia** entre las dos. Con pérdidas aleatorias
aisladas de 20 ms, la ocultación de Opus basta. Es una sola persona oyente y voz sintética: valida el criterio, no
sustituye pruebas con usuarios. La voz llegó al micrófono a −39…−47 dBFS RMS: hace falta control automático de
ganancia.

## Spike

`spikes/audio/` se eliminó al aceptar este ADR (`RULES.md` §10); se recupera con
`git checkout 6e75893 -- spikes/audio` (su `README.md` explica los modos y las precauciones de seguridad).

## Decisión

- libopus 1.6.1 desde fuente vía NDK/CMake (tarball oficial con SHA-256 fijado), 48 kHz mono, tramas de 20 ms,
  `OPUS_APPLICATION_VOIP`, 24 kbps, complejidad 3, **tasa constante** (`OPUS_SET_VBR(0)`) con relleno hasta un
  tamaño fijo y sin DTX en 1:1 (DP-016, 2026-10-09: el spike midió con VBR; el tamaño variable revela el contenido de
  la voz cifrada). Medir calidad y batería con CBR en F1.7. FEC en banda activado con `PACKET_LOSS_PERC` según la pérdida
  observada: no cambió la inteligibilidad con pérdidas aisladas, pero recupera el 88–91 % de las tramas y solo gasta
  bits cuando se espera pérdida.
- AAudio en C, sin Oboe: `minSdk` 29 cubre AAudio y los presets de captura.
- Ruta caliente en un isolate con `dart:ffi` (descartado el canal de plataforma por frame).
- Jitter buffer **adaptativo** nativo como el del spike: empieza en 40 ms (en el hotspot subió hasta 100–120 ms), con
  techo de 120 ms (`docs/performance-budget.md` §2), y hace los recortes y las inserciones en silencios.
- Control automático de ganancia con limitador en la reproducción y detección del pitido de realimentación (R-019).
- Reproducción con `USAGE_MEDIA` en altavoz y cable (DP-014, aprobada el 2026-10-07).

## Seguimiento

- **F1.7:** contraste acústico de la latencia en un caso (`docs/testing.md` §7.3), porque todas las cifras salen de
  las marcas de tiempo del HAL; control automático de ganancia y detección del pitido (R-019); perfil de emergencia
  (8–16 kbps, spec §7) y DTX, no probados.
- **F0.6:** OQ-012 (ambos sentidos a la vez): la AEC de la captura cubre el eco del propio dispositivo, pero no el
  acoplamiento entre dos dispositivos cercanos (R-019).
- **F0.4:** el mismo pipeline dentro del servicio foreground y con la pantalla apagada.

