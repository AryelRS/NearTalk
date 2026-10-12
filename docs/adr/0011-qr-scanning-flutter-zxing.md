# ADR-0011: Escaneo y generación de QR con `flutter_zxing`

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto
- **Relacionado:** FR-001, NFR-005, OQ-007 (resuelta), R-010, ADR-0012, F1.3

## Contexto

El emparejamiento (FR-001) usa un QR. Los escáneres más comunes en Flutter dependen de Google ML Kit / Play
Services, lo que viola NFR-005 y bloquea F-Droid (ADR-0012).

## Evaluación (`RULES.md` §6), datos de pub.dev del 2026-10-06

| Criterio | `flutter_zxing` 3.1.0 |
|---|---|
| Necesidad | Decodificar QR desde la cámara en tiempo real no es razonable de implementar a mano |
| Mantenimiento | Versión 3.1.0 publicada el 2026-09-25; repositorio `github.com/khoren93/flutter_zxing` |
| Comunidad | 160/160 pub points, 151 likes, ~38 000 descargas en 30 días |
| Licencia | MIT; usa zxing-cpp (Apache-2.0) vía FFI. Ambas compatibles con GPL-3.0-or-later |
| Estabilidad | Serie 3.x, API estable |
| Tamaño | Biblioteca nativa zxing-cpp por ABI: medir con `--analyze-size` en F1.3 |
| Seguridad | Decodifica imágenes no confiables en C++ (riesgo de memoria): mantener actualizado; el contenido decodificado se valida en Dart (`design.md` §14) |
| Servicios propietarios | **Ninguno**: no usa ML Kit ni Play Services. Dependencias: `camera` (CameraX de AndroidX), `ffi`, `image`, `image_picker` (transitiva) |
| Compatibilidad | Requiere Flutter ≥ 3.41 y Dart ≥ 3.11 (tenemos 3.44.8 / 3.12.2) |
| Sustitución | Aislado en un único archivo de la feature `pairing` (ver Decisión) |

## Decisión

- `flutter_zxing` para **escanear y generar** QR (una sola dependencia para ambos lados del emparejamiento).
- Prohibido Google ML Kit, directa o transitivamente, para el QR (y en general, `RULES.md` §6).
- Encapsulación: solo `lib/features/pairing/ui/widgets/qr_scanner_view.dart` (escaneo) y
  `lib/features/pairing/ui/widgets/qr_code_view.dart` (generación) importan `package:flutter_zxing`. Exponen
  `String`/`Uint8List` y nunca tipos del paquete. El parseo y la validación del `pairing_payload` viven en
  `lib/core` y no conocen el paquete. Sin interfaz abstracta: hay una sola implementación (`RULES.md` §4).
- `tool/check.sh` añadirá en F1.3 un guardrail que falle si otro archivo importa `flutter_zxing`.
- No se usa la importación desde galería (`image_picker`): el QR solo se escanea en vivo.

## Consecuencias

- Compatible con F-Droid y sin servicios propietarios.
- Al añadir la dependencia (F1.3) hay que revisar el manifest fusionado: solo `CAMERA` es aceptable; cualquier
  permiso de `image_picker` o de almacenamiento se elimina con `tools:node="remove"` o se justifica.
- La compilación incluye código nativo (CMake/NDK); se verifica en CI con `flutter build apk`.

## Validación (F1.3)

Escaneo en los 3 teléfonos y la tablet del laboratorio (`docs/testing.md` §7) con luz normal y baja: < 1 s en el
caso típico; QR inválidos rechazados sin excepciones; tamaño añadido medido y anotado.

### Resultados de F1.3 (2026-10-12)

- [x] Escaneo en vivo entre el Redmi Note 9S y el HONOR ELN-W09, en ambos sentidos: el QR se leyó y los dos
  teléfonos quedaron emparejados (a mano y con `tool/two_device_pairing.sh`). El tiempo de lectura no se midió con
  cronómetro; los 3 teléfonos y la tablet del laboratorio siguen pendientes.
- [x] QR inválidos, de otra versión y de un contacto bloqueado: rechazados sin excepciones (`qr.json`, pruebas del
  ViewModel).
- [x] **Manifest fusionado:** solo `INTERNET` y `CAMERA`. `camera`, `camera_android_camerax` y `media3` traen
  `RECORD_AUDIO`, `READ/WRITE_EXTERNAL_STORAGE` y `ACCESS_NETWORK_STATE`, e `image_picker` un `FileProvider` y un
  servicio de Play services: se eliminan con `tools:node="remove"`; la cámara es opcional (`required="false"`).
  Sin referencias a GMS, Firebase ni ML Kit en el APK.
- [x] **Guardrail 8** de `tool/check.sh`: solo los dos widgets importan `flutter_zxing` o `camera`; el paquete queda
  fijado a la 3.1.0 (T-16).
- [x] **El overlay propio del paquete usa `saveLayer`** (prohibido por `design.md` §8): se desactiva
  (`showScannerOverlay: false`) y un borde plano lo sustituye; tampoco se usan su galería, su selector de cámara ni su
  linterna (sin etiqueta para TalkBack).
- [x] **Tamaño** (`flutter build apk --release --split-per-abi --target-platform android-arm64`, firmado con la clave
  de depuración): **22,3 MB** (APK de arm64-v8a). Desglose sin comprimir en el APK: `libflutter.so` 11,6 MB,
  `libapp.so` 5,7 MB, `libflutter_zxing.so` 2,6 MB, `classes.dex` 1,8 MB, `libsodium.so` 0,3 MB. `flutter_zxing` y
  `camera` suman unos 2,6 MB, y el resultado supera el límite inicial de 20 MB (`docs/performance-budget.md` §7,
  R-021).
