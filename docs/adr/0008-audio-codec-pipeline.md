# ADR-0008: Codec y pipeline de audio

- **Estado:** Proposed — spike medido en dos dispositivos (2026-10-07); DP-014 aprobada (ruta de media); faltan la
  prueba de escucha con pérdida y el hotspot
- **Fecha:** 2026-10-06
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

- Latencia boca-oído en LAN ≤ 150 ms p50 y ≤ 250 ms p95 (`docs/performance-budget.md` §2) entre dos dispositivos.
- Voz inteligible con 10 % de pérdida simulada.
- Ningún archivo creado durante 50 sesiones (inspección del directorio de datos).
- CPU durante transmisión/recepción dentro de presupuesto.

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

**Recomendación (pendiente de las pruebas que faltan y de DP-014):**

- libopus 1.6.1 desde fuente vía NDK/CMake, 48 kHz mono, tramas de 20 ms, `VOIP`, 24 kbps, FEC en banda con
  `PACKET_LOSS_PERC` según la pérdida observada, complejidad 3. DTX no se ha probado.
- AAudio en C, sin Oboe: `minSdk` 29 cubre AAudio y los presets de captura.
- Ruta caliente en un isolate con `dart:ffi` (descartado el canal de plataforma por frame).
- Jitter buffer **adaptativo** nativo: empezar con 2 tramas y crecer con llegadas tardías; el hotspot (F0.2: p95 de
  RTT 72–79 ms) necesitará más margen.
- Reproducción con `USAGE_MEDIA` en altavoz y cable (DP-014, aprobada el 2026-10-07).

**Falta para aceptar:** prueba de escucha con 10 % de pérdida; repetición en el hotspot; contraste acústico de
la latencia en un caso (`docs/testing.md` §7.3); OQ-012 (ambos sentidos a la vez y eco).

