# ADR-0002: Núcleo en Dart, bordes nativos y un engine de ámbito de aplicación

- **Estado:** Accepted (validación pendiente en spike F0.4)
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
