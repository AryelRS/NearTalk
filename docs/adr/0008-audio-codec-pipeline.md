# ADR-0008: Codec y pipeline de audio

- **Estado:** Proposed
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
