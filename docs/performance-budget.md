# Presupuesto de rendimiento

> Valores iniciales (AS-013) para el dispositivo de referencia de gama baja-media (AS-014). Se calibran tras
> los spikes F0.3/F0.4 y se congelan para la demo P0 (F1.9). Toda medición se hace en modo **profile** (UI) o
> **release** (tamaño, arranque), nunca en debug.
>
> Regla: no se acepta una solución visualmente atractiva que degrade estos números sin justificación funcional
> documentada (ADR-0003).

## 1. Principios

- Medir antes de optimizar; citar la medición en el PR.
- El audio en tiempo real tiene prioridad sobre la UI; la UI nunca debe hacer perder frames de audio.
- Un presupuesto excedido es un bug de prioridad igual a uno funcional.

## 2. Latencia de voz (NFR-001)

| Métrica | Objetivo | Límite |
|---|---|---|
| Boca-oído en LAN, p50 | ≤ 150 ms (ITU-T G.114 para conversación fluida) | — |
| Boca-oído en LAN, p95 | ≤ 250 ms | 300 ms |
| Pulsar PTT → feedback visual + háptico local | ≤ 50 ms | 100 ms |
| Pulsar PTT → `Hablando` (par disponible en LAN) | ≤ 500 ms | 1 s |
| Solicitud → audio audible con receptor en segundo plano | ≤ 1 s | 2 s |
| Jitter buffer | Adaptativo desde 40 ms (en hotspot subió hasta 100–120 ms, ADR-0008) | 120 ms |
| Inteligibilidad con 10 % de pérdida | Comprensible (prueba subjetiva; cumplida en F0.3) | — |

Medido en F0.3 (ADR-0008) con la ruta de media (DP-014) y jitter buffer adaptativo: boca-oído p50 64–81 ms en
router y 86–142 ms en hotspot. La ruta de voz de Android (`USAGE_VOICE_COMMUNICATION`) queda en 128–184 ms y varía
entre sesiones.

## 3. UI: arranque y fluidez

| Métrica | Objetivo |
|---|---|
| Arranque en frío hasta primer frame útil (release) | ≤ 1,5 s en referencia; ≤ 0,8 s en gama media-alta |
| Frames de UI y raster (60 Hz) | ≤ 16 ms; p90 ≤ 12 ms |
| Frames con jank en flujos clave (inicio, PTT, lista de contactos, emparejamiento) | < 1 % de frames > 16 ms; 0 frames > 32 ms al pulsar/soltar PTT |
| Pantallas a 90/120 Hz | Mismo porcentaje con su presupuesto (11/8 ms) |

## 4. Memoria

| Métrica | Objetivo |
|---|---|
| PSS total en primer plano, reposo | ≤ 180 MB |
| PSS con la app en segundo plano y servicio activo | ≤ 120 MB |
| Crecimiento tras 50 sesiones PTT | 0 tendencia (sin fugas; heap Dart estable ± 5 %) |
| Buffers de audio vivos fuera de sesión | 0 (verificado, ADR-0005) |

## 5. CPU y batería

| Métrica | Objetivo |
|---|---|
| CPU media en `AVAILABLE`, pantalla apagada, sin sesiones | < 2 % |
| CPU durante transmisión o recepción | < 15 % de un núcleo |
| Batería atribuida a la app en `AVAILABLE`, 8 h nocturnas | ≤ 1 % (F0.4: ~0,02 % en HONOR; el dispositivo solo, sin la app, ya gasta ~5 % en el Redmi, así que no se mide la caída total) |
| Batería en `OFFLINE` | Indistinguible de la app cerrada (sin servicio, sin sockets) |
| Tráfico periódico propio en `AVAILABLE` (balizas, keepalives) | Ninguno: la presencia la mantiene el mDNS del sistema (ADR-0007; una baliza de 1 Hz costó ~13 mAh/h en F0.2) |

## 6. GPU

| Métrica | Objetivo |
|---|---|
| Hilo raster p90 en pantallas clave | ≤ 8 ms |
| Capas `saveLayer` en estado estable | 0 (salvo excepción con ADR) |
| Efectos prohibidos (`design.md` §8) | 0 fuera de `tool/gpu_allowlist.txt` |
| Repintado al hablar | Solo el área del PTT/cronómetro (verificar con "Highlight repaints") |

## 7. Tamaño de la aplicación

| Métrica | Objetivo |
|---|---|
| APK release por ABI (arm64-v8a) | ≤ 20 MB |
| Crecimiento por dependencia nueva | Medido y anotado en el PR (`flutter build apk --analyze-size`) |

Medido en F1.3 (2026-10-12): **22,3 MB** con `flutter_zxing`, `camera` y `sodium` (desglose en ADR-0011). El APK guarda
las bibliotecas nativas sin comprimir (más rápido de instalar y de cargar): el motor de Flutter ya pesa 11,6 MB, así
que el límite inicial de 20 MB, fijado antes de medir (AS-013), no se alcanza con el motor, el código de Dart y las dos
bibliotecas nativas necesarias. Se recalibra en F1.9 o se comprime con el empaquetado clásico (R-021). El análisis
`--analyze-size` agotó la memoria del equipo (código 137) y no se pudo repetir.

## 8. Imágenes

- La UI no usa imágenes ráster salvo el icono de la app.
- QR generado una vez al tamaño mostrado y cacheado mientras la pantalla está abierta.
- Prohibido decodificar imágenes a resolución mayor que la mostrada (`cacheWidth`/`cacheHeight`).

## 9. Rebuilds y hilo principal

- Pulsar/soltar PTT reconstruye solo el botón y el indicador de estado (verificar con DevTools "Rebuild stats").
- Ninguna tarea síncrona > 8 ms en el isolate de UI; si existe, `Isolate.run` (`design.md` §9).
- Ninguna E/S síncrona (`*Sync`) en el isolate de UI fuera del arranque.
- Callbacks de audio y red no hacen trabajo de UI: publican estado y vuelven.

## 10. Cómo medir

| Qué | Herramienta |
|---|---|
| Frames, raster, rebuilds, capas | Flutter DevTools (Performance, "Track widget rebuilds", "Highlight repaints") en `flutter run --profile` |
| Jank automatizado | `integration_test` con `binding.traceAction` / `watchPerformance` en dispositivo, modo profile (F1.9) |
| Arranque | `flutter run --release --trace-startup` y `adb shell am start -W` |
| Memoria | DevTools Memory + `adb shell dumpsys meminfo <package>` |
| CPU/batería | Android Studio Profiler, `adb shell dumpsys batterystats` |
| Latencia de voz | Prueba de dos dispositivos con señal impulsiva grabada externamente (procedimiento en `docs/testing.md` §7) |
| Tamaño | `flutter build apk --release --split-per-abi --analyze-size` |

Resultados de cada medición formal se anotan en `PROJECT_STATUS.md` (sesión) y, si fijan un valor, aquí.

## Medición parcial TD-028 — 2026-10-20

Flutter 3.47.4, profile arm64, pantalla a 60 Hz. Harness
`integration_test/voice_feedback_profile_test.dart`: Home con contacto y sesión ficticios,
micrófono nativo real, 10 s de reposo y 15 s activos. Audio descartado inmediatamente;
sin LAN, reproducción ni apertura del almacén real de contactos. Ambiente no controlado.

| Métrica activa | Redmi Note 9S (Android 12) | HONOR ELN-W09 (Android 13) |
|---|---:|---:|
| Fotogramas | 905 | 903 |
| Build p90 | 2,495 ms | 3,454 ms |
| Raster p90 | 3,741 ms | 8,151 ms |
| Fotogramas >16 ms / >32 ms | 0 / 0 | 2 / 0 |
| Niveles por segundo | 21,84 Hz | 20,21 Hz |
| Máximo normalizado observado | 0 | 0,0483 |
| Nivel tras detener / captura o reproducción tras limpiar | 0 / ninguna | 0 / ninguna |

Ambos pasan las aserciones de integridad, límite de 25 Hz y limpieza. Esto no equivale
a aprobar el presupuesto completo: HONOR supera ligeramente el raster p90 de 8 ms (§6).
Los seis fotogramas recibidos en cada ventana inactiva no prueban repintado cero.

Muestras puntuales externas `top` observaron 46 % de un núcleo en Redmi y 15 % en HONOR;
no son una media de sesión ni una comparación controlada: incluyen el harness integration_test en fullyLive y no equivalen a CPU de la app normal. Requieren investigar el
objetivo de CPU <15 %. PSS puntual: Redmi 171080 KiB durante reposo del fixture,
HONOR 200680 KiB durante captura; no son mediciones del producto en estado AVAILABLE.
No cerrar CPU, memoria, repintados ni TD-028 con estos datos. Faltan voz normal/baja y
silencio controlados, aislamiento de repintados y comparación de CPU sin visualizador.
Ambos dispositivos restaurados con APK normal debug mediante install -r, sin borrar datos.

Prueba humana posterior en la app normal: el propietario confirma respuesta TX a voz normal, voz baja y silencio en ambos equipos. En recepción Redmi no reacciona: la fuente RX aún no estaba conectada; queda pendiente de implementación y validación. Las muestras de CPU de esta prueba son debug y no sirven para aprobar rendimiento profile/release.
