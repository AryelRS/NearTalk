# Spike F0.4 — recepción en segundo plano

Prototipo **desechable** para validar [ADR-0002](../../docs/adr/0002-dart-core-native-edges.md) (motor Flutter de
ámbito de aplicación + servicio en primer plano). No es código de producto: no sigue la arquitectura de `lib/`, no pasa
por `tool/check.sh` y se elimina cuando la validación de ADR-0002 se cierre (`RULES.md` §10).

## Qué hace

| Pieza | Cómo |
|---|---|
| Motor | `App` (la `Application`) crea un `FlutterEngine`, ejecuta `main()` y lo guarda en `FlutterEngineCache`. La `Activity` solo se engancha para dibujar y nunca lo destruye |
| Canales | `Bridge`, propiedad de la `Application`: funcionan sin `Activity` (servicio, NSD, foco, estado de energía, permisos). Los eventos previos a que Dart escuche se encolan |
| Servicio | `ReceiverService`, en primer plano con tipo `mediaPlayback`, notificación persistente y `START_STICKY`. Si el sistema lo reinicia tras matar el proceso (`intent == null`), Dart arranca el receptor en estado conservador: disponible, en silencio y sin reanudar audio |
| Receptor | En el isolate principal del motor: UDP 47100 y anuncio NSD `nt-<8 hex>`. Ante una solicitud pide el foco (ADR-0009), abre la reproducción AAudio de F0.3 (media, jitter buffer adaptativo, **en silencio** salvo `listen=1`) y responde. Al terminar envía un informe con tiempos |
| Emisor | En primer plano con la pantalla encendida: cada `interval` s descubre al receptor por NSD, empieza a capturar (como al pulsar PTT), repite la solicitud cada 250 ms y, al aceptarse, envía 3 s de un tono a −30 dBFS desde un isolate con `dart:ffi` |
| Registro | Una línea `NTBG {json}` por evento en logcat; latido cada 60 s (los huecos muestran suspensiones) |

## Ejecutar

```bash
spikes/background/run.sh install                  # compila (profile, arm64) e instala en todos
spikes/background/run.sh rx <serial>              # receptor disponible
spikes/background/run.sh swipe <serial>           # quita la tarea de recientes (AOSP; el deslizamiento real va a mano)
spikes/background/run.sh lock <serial>            # apaga la pantalla (MIUI no lo permite: a mano)
spikes/background/run.sh tx <serial> nsd 300 7 3  # emisor: cada 300 s, 7 sesiones de 3 s
spikes/background/run.sh crash <serial>           # mata el proceso como lo haría el sistema
spikes/background/run.sh collect 2160 results/x   # recoge las líneas NTBG de todos los dispositivos
```

Para que haya Doze con el dispositivo conectado por USB: `adb shell dumpsys battery unplug` (y `reset` al terminar);
para forzar el Doze profundo: `adb shell dumpsys deviceidle force-idle` (`unforce` al terminar).

La primera vez, la HONOR acepta `pm grant` para notificaciones y micrófono; el Redmi (MIUI) pide el micrófono en
pantalla.

## Seguridad

El receptor reproduce en silencio salvo `listen=1` (`docs/testing.md` §7.3, R-019).
