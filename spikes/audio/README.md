# Spike F0.3 — voz Opus en vivo y latencia

Prototipo **desechable** para cerrar [ADR-0008](../../docs/adr/0008-audio-codec-pipeline.md) y la parte de F0.3 de
[ADR-0009](../../docs/adr/0009-audio-focus-routing.md). No es código de producto: no sigue la arquitectura de
`lib/`, no pasa por `tool/check.sh` y se elimina cuando el ADR se acepte (`RULES.md` §10).

## Qué hace

| Pieza | Cómo |
|---|---|
| Codec | libopus 1.6.1 compilado desde el tarball oficial con CMake `FetchContent` y `URL_HASH SHA256` (sin binarios precompilados). 48 kHz mono, tramas de 20 ms, `OPUS_APPLICATION_VOIP`, FEC en banda |
| E/S de audio | AAudio en C (`ntaudio.c`): captura con el preset `VOICE_COMMUNICATION` (AEC/NS de plataforma) y codificación en el callback; reproducción con decodificación, FEC y PLC en el callback |
| Jitter buffer | En C: arranca con `JB` tramas y reproduce cada 20 ms la siguiente (paquete, FEC del siguiente o PLC). Adaptativo por defecto: un paquete tardío sube el objetivo e inserta una trama ocultada, el exceso se recorta y el objetivo baja tras 10 s estables (techo 200 ms); `ADAPTIVE=0` lo deja fijo |
| Frontera Dart↔nativo | `dart:ffi` desde un isolate de trabajo: `nt_tx_pop` bloquea hasta la siguiente trama; `nt_rx_push` entrega los paquetes recibidos. El modo `bench` lo compara con un `BasicMessageChannel` desde un hilo Kotlin |
| Red | UDP en claro al puerto 47000 (el spike mide audio, no seguridad); sincronización de relojes por ping (RTT mínimo) antes y después de cada sesión |
| Latencia | Marcas de tiempo de AAudio: instante en que la primera muestra de cada trama entra por el micrófono y sale por el altavoz, en `CLOCK_MONOTONIC` de cada dispositivo, alineados con la sincronización. Se desglosa en captura→llegada y llegada→reproducción |
| Persistencia (ADR-0005) | El modo `loopback` lista los archivos del directorio de datos antes y después de N sesiones |
| Foco (ADR-0009) | El receptor pide `AUDIOFOCUS_GAIN_TRANSIENT` y rechaza la sesión si hay otra llamada (`MODE_IN_CALL`/`IN_COMMUNICATION`) |

## Ejecutar

Requisitos: dos dispositivos por `adb` (`docs/testing.md` §7) en la misma Wi-Fi. La primera vez, el Redmi (MIUI)
pide el permiso de micrófono en pantalla y Google Play Protect puede pedir confirmar la instalación.

```bash
spikes/audio/run.sh latency    # A → B y B → A, 20 s cada uno
spikes/audio/run.sh loopback   # 50 sesiones locales de 2 s por dispositivo + comprobación de archivos
spikes/audio/run.sh bench      # canal de plataforma frente a dart:ffi, en reposo y con la UI bloqueada
JB=2 LOSS=10 FEC=1 spikes/audio/run.sh latency   # pérdida simulada en el receptor
MEDIA=1 spikes/audio/run.sh latency              # reproducir como media en vez de voz
```

Variables: `SECONDS_PER_RUN` (20), `BITRATE` (24000), `FEC` (1), `LOSS` (0, % descartado en el receptor), `JB` (3
tramas de 20 ms), `COMPLEXITY` (5), `SESSIONS` (50), `MEDIA` (0), `TONE` (0), `ADAPTIVE` (1), `LISTEN` (0: el receptor reproduce en silencio; las
marcas de tiempo siguen valiendo). Los JSON quedan en `spikes/audio/results/`
(ignorado por git).

La primera compilación descarga libopus (~1 MB) y la compila para cada ABI (~1 min).

## Seguridad

Antes de escuchar, seguir `docs/testing.md` §7.3: el altavoz del receptor no debe llegar al micrófono del emisor, o el
bucle acústico pita muy fuerte (R-019). El tono de prueba (`TONE=1`) sale a −30 dBFS.

## Limitaciones conocidas

- La latencia se calcula con las marcas de tiempo que da cada HAL de audio; no se ha contrastado todavía con una
  medida acústica (`docs/testing.md` §7.3).
- Con `ADAPTIVE=0` la latencia de cada sesión depende del momento en que arranca la reproducción. El adaptativo no
  recorta al bajar el objetivo e inserta o recorta tramas sin esperar a un silencio.
- La CPU es la de todo el proceso en modo `profile`, incluida la UI de Flutter.
