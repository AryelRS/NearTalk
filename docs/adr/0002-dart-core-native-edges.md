# ADR-0002: Núcleo en Dart, bordes nativos y un engine de ámbito de aplicación

- **Estado:** Accepted — validado en F0.4 (2026-10-09) con la degradación por fabricante documentada
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura
- **Relacionado:** spec §10, §12, INV-003, DP-008, R-001, R-002, ADR-0001, ADR-0008

## Contexto

Con Flutter hay que decidir dónde vive el "motor" (política, sesión, protocolo, cripto, transporte, audio) y cómo
sigue funcionando con la pantalla bloqueada (spec §12). La política del receptor es el corazón del producto
(INV-003): si existiera en dos lenguajes, divergiría.

## Opciones consideradas

1. **Motor nativo (Kotlin), Flutter solo UI.** Fiable en segundo plano y en tiempo real; la política vive en Kotlin,
   la UI la consulta por canal. Contras: poca lógica testeable en Dart, iOS exige reescribir todo el motor.
2. **Núcleo Dart + bordes nativos, un engine de ámbito de aplicación.** Política, sesión, protocolo y orquestación en
   Dart; nativo solo para E/S en tiempo real y APIs de sistema. Un `FlutterEngine` cacheado en la `Application`,
   mantenido vivo por el servicio foreground. Contras: riesgo de ciclo de vida del engine en segundo plano;
   cruce Dart↔nativo por frame de audio.
3. **Núcleo en Rust (flutter_rust_bridge).** Rendimiento y portabilidad; añade toolchain, FFI generado y curva de
   aprendizaje desproporcionados para el equipo y la fase.

## Decisión

Opción 2.

- Dart (`lib/core`): política, sesión, protocolo, envoltorio cripto, orquestación de transporte, identidad, almacenamiento.
- Nativo (`android/`): servicio foreground y notificación, captura/reproducción, Opus, foco/rutas de audio, NSD,
  Keystore; más adelante Wi-Fi Direct/Aware.
- Puentes: Pigeon para APIs de control (tipadas, generadas); `dart:ffi` o mensajes binarios para la ruta caliente
  de audio según medición (ADR-0008).
- La abstracción de transporte se diseña ahora para admitir relay en F3 sin implementarlo (DP-008).

## Consecuencias

- Una única implementación de los invariantes, probada en host con `flutter test`.
- iOS (F3) solo reescribe bordes nativos.
- Hay que gestionar el `FlutterEngine` cacheado y su arranque desde el servicio.
- El núcleo comparte isolate con la UI al principio; se separa si la medición lo exige (architecture.md §4).

## Validación (criterios de salida de F0.4)

- Con la app deslizada fuera de recientes y la pantalla bloqueada 30 min, un par en LAN inicia sesión y el
  receptor reproduce audio en ≤ 1 s desde la solicitud, en el dispositivo de referencia y en al menos un
  fabricante con ahorro de batería agresivo (o se documenta la degradación).
- Tras muerte del proceso por el sistema, el servicio vuelve en estado conservador sin reanudar audio.
- Si no se cumple: nuevo ADR que reemplaza a este adoptando la opción 1 para la ruta de recepción.

## Resultados del spike F0.4 (2026-10-07)

`spikes/background/` (ver su `README.md`): la `Application` crea y cachea el `FlutterEngine`; un servicio en primer
plano `mediaPlayback` con `START_STICKY` mantiene el proceso; los canales los posee la `Application`, así que Dart
funciona sin `Activity`. El receptor (isolate principal del motor) atiende solicitudes UDP, pide el foco y abre la
reproducción de F0.3 en silencio; el emisor, con la pantalla encendida, pide una sesión de 3 s cada 5 min y empieza a
capturar en paralelo, como al pulsar PTT. Total = espera del emisor hasta la respuesta + respuesta → primer audio en
el receptor (cota superior: incluye el viaje de vuelta de la respuesta).

| Receptor (escenario) | Sesiones | Total petición → audio | Notas |
|---|---|---|---|
| HONOR ELN-W09, Android 13 (referencia): fuera de recientes (`finishAndRemoveTask`), bloqueada, batería simulada, 30 min | 7/7 | 637–739 ms | Descubierta por NSD dormida (31–421 ms); el proceso nunca se suspendió (latidos cada 60 s) |
| HONOR, Doze profundo forzado (`deviceidle force-idle`) | 3/3 | 647–815 ms | La red del servicio en primer plano sigue activa en Doze |
| Redmi Note 9S, Android 12 / MIUI (ahorro agresivo): **deslizada a mano** fuera de recientes, bloqueada, batería real, 30 min, IP directa | 7/7 | 635–1127 ms (mediana 781) | MIUI no mató el proceso; la CPU se suspende (latidos con huecos de hasta 179 s) y el primer paquete la despierta: 2–5 intentos de solicitud |
| Redmi dormido, buscado por NSD | 0/1 | — | No descubrible: con la pantalla apagada nadie mantiene un `MulticastLock` |
| Redmi dormido, NSD con `MulticastLock` del receptor | 1/3 | 788 ms | Tampoco es fiable con el lock (descubrimiento en 1,5 s cuando funcionó) |

**Muerte del proceso** (`am crash`, HONOR): el sistema reprograma el servicio en 1 s y en 2–2,4 s hay un proceso
nuevo con el motor, el servicio (`intent == null`) y el receptor en estado conservador. Muerte a mitad de sesión: los
202 paquetes que quedaban de esa sesión llegaron al proceso nuevo y se ignoraron (no se reanuda audio); la sesión
siguiente funcionó (513 ms). **Dos caídas en 15 s:** el sistema aplazó el reinicio del servicio **30 minutos**
(penalización por caídas repetidas); una muerte por falta de memoria no cuenta como caída.

**Desglose en el receptor:** pedir el foco 5–23 ms; abrir la salida AAudio de baja latencia 190–454 ms (lo que más
pesa); respuesta → primer audio 94–420 ms.

**Conclusiones:**

1. **La opción 2 se confirma** en el dispositivo de referencia y en un fabricante con ahorro agresivo: con la app
   fuera de recientes, la pantalla bloqueada (30 min) y Doze, el receptor reproduce en ≤ 1 s en 18 de 19 sesiones aceptadas; la
   que no (1127 ms) fue un despertar del Redmi que necesitó 5 solicitudes.
2. **Descubrimiento de un par dormido:** en API 31 (Redmi) no se puede contar con NSD; el unicast a la última IP
   conocida sí lo despierta. El producto debe guardar la última dirección de cada contacto, intentar primero el
   unicast y usar NSD para refrescarla (ADR-0007, F1.5).
3. Para bajar el tiempo: responder antes de abrir la salida de audio (en paralelo), y repetir la solicitud con
   intervalos más cortos durante el primer segundo para cubrir el despertar.
4. Las caídas repetidas se castigan con 30 min sin servicio: el núcleo no puede caer en bucle, y la app debe detectar
   y mostrar el estado degradado al abrirse (spec §12).

**Noche en `AVAILABLE` (2026-10-07 → 09):** receptores en los dos teléfonos, deslizados a mano fuera de recientes,
bloqueados y con batería. Motivos de salida según `dumpsys activity exit-info`:

| Dispositivo | Qué pasó |
|---|---|
| Redmi / MIUI | A los ~19 min, `OTHER KILLS BY SYSTEM` con descripción `OneKeyClean` (limpiador de MIUI) mató el proceso con el servicio en primer plano activo, tras **deslizarla fuera de recientes** (sin "limpiar todo"); el sistema **no** lo reinició. Esa misma tarde, el mismo gesto no la había matado: MIUI no es consistente |
| HONOR / MagicOS | El deslizamiento manual no lo mató. A las 6 h 25 min `iAwareR[LowMem](fg-service)` lo mató; `START_STICKY` lo reinició, volvió a morir al minuto y a reiniciarse, vivió 21,7 h más y murió por tercera vez sin volver |

- **Supervivencia:** en los dos fabricantes, el servicio en primer plano no basta para pasar la noche sin exenciones
  del usuario. Un motor nativo (opción 1) no lo arreglaría: estos mecanismos matan el proceso entero.
- **Energía atribuida a la app** (HONOR, 28,6 h de servicio en primer plano, sin sesiones): 4,39 mAh, casi todo Wi-Fi
  y 33 s de CPU en total → ~1,2 mAh por 8 h (0,02 % de 6506 mAh). Estimaciones del perfil de energía del fabricante.
- **Base del dispositivo:** el Redmi, ya sin la app, gastó un 8 % en 12,3 h con la pantalla apagada (~5,3 % por 8 h),
  así que el presupuesto debe medir lo atribuible a la app, no la caída total de la batería
  (`docs/performance-budget.md` §5).

**Conclusión de la validación:** la opción 2 se mantiene. Lo que falla es la supervivencia frente a los mecanismos de
ahorro de cada fabricante, y se trata como degradación segura (spec §12) en F1.8: detectar al abrir la app que el
sistema la detuvo (`ApplicationExitInfo` en API 30+; en API 29, la última hora de vida que el servicio anotó),
decírselo al usuario con la hora, guiarle a las exenciones de su fabricante (inicio automático, ahorro de batería sin
restricciones y, en MIUI, bloquear la app en recientes, porque deslizarla puede matarla) y validar esa guía con una noche completa por fabricante. Android 14+ (tipos de
servicio en primer plano, R-003) sigue sin dispositivo en el laboratorio.

## Spike

`spikes/background/` se eliminó al cerrar esta validación (`RULES.md` §10); se recupera con
`git checkout 885361d -- spikes/background`.

## Actualización 2026-10-06 — DP-008 aprobado (abstracción de transporte)

Aclaración de la decisión existente, sin cambiar su alcance:

- Sesión y política dependen solo de `Transport` (`lib/core/transport/transport.dart`, interfaz abstracta).
- Implementaciones: `LocalTransport` (Wi-Fi LAN y hotspot, F1.5; Wi-Fi Direct/Aware en F3 como implementaciones o
  estrategias adicionales) y un transporte en memoria para tests. Dos implementaciones reales desde F1 justifican la
  interfaz (`RULES.md` §4).
- `RelayTransport` llega en F3. Hasta entonces no existe código, configuración ni UI de relay.

```text
Transport
 ├─ LocalTransport      // F1.5
 ├─ InMemoryTransport   // tests
 └─ RelayTransport      // futuro, F3
```
