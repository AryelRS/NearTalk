# ADR-0009: Foco de audio, rutas de salida y DND del sistema

- **Estado:** Proposed
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura
- **Relacionado:** spec §5 (`output_route`), §6, §12, FR-008, INV-003, OQ-011

## Contexto

El receptor controla la salida y el foco de audio (spec §6). NearTalk debe respetar llamadas, alarmas y el DND
del sistema sin intentar evadirlos (spec §12).

## Propuesta inicial

- Recepción: `AudioAttributes` de comunicación de voz (o de media en altavoz, según DP-014: la ruta de voz no obtiene
  baja latencia en los dispositivos medidos, ADR-0008); foco transitorio (`AUDIOFOCUS_GAIN_TRANSIENT`, con
  *ducking* permitido para otras apps) solo mientras dura la sesión; liberar al terminar.
- Llamada telefónica activa o foco denegado → rechazar la sesión (el emisor ve `No disponible`).
- DND del sistema activo → comportamiento equivalente a `DO_NOT_DISTURB` de NearTalk (OQ-011).
- Rutas: `follow_system` por defecto; `speaker`/`earpiece`/`bluetooth` por contacto según `output_route`; la UI
  muestra siempre la salida activa (spec §12).
- Bluetooth (permiso `BLUETOOTH_CONNECT` en API 31+) en F2.2.

## Criterios de salida

F0.3: foco y rechazo en llamada verificados en el dispositivo de referencia. F2.2: matriz de rutas
(altavoz, auricular, BT) verificada en ≥ 2 fabricantes.
