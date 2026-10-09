# Revisión de seguridad de F1.2 (identidad, almacén cifrado y núcleo criptográfico)

- **Fecha:** 2026-10-09
- **Revisor:** agente `security-reviewer` (`.claude/agents/`), a petición del propietario
- **Alcance:** rama `feat/f1.2-identity-crypto`, commits `892e2ad..1fd7491`. Abarca `lib/core/crypto`, el almacén
  (`lib/core/platform/keystore.dart`, `lib/core/storage`, `lib/core/identity`, `KeystoreChannel.kt`), la cadena de
  suministro de libsodium, los tests y la propuesta ADR-0016.
- **Veredicto:** sin hallazgos críticos ni altos; 3 medios y 7 bajos.
  - F1.2 se puede cerrar con F12-M1 corregido, la prueba en dispositivo superada y los textos de F12-B4 corregidos.
  - ADR-0016 se puede aceptar tras esa prueba, con F12-M2 corregido.

## Comprobaciones del revisor

- `tool/check.sh` en verde (84 tests); el generador de vectores es determinista.
- Firma minisign del código fuente de libsodium verificada de forma independiente; el SHA-256 coincide con el fijado.
- Sin avisos OSV para `sodium` 4.0.4, `ffi` 2.2.0 ni sus dependencias (2026-10-09). Licencias BSD-3 o MIT.
- Pruebas de concepto propias: escaneo de la memoria del proceso tras un handshake, envío de claves a otro isolate
  (lo impide `Finalizable`) y las 14 codificaciones de bajo orden (libsodium las rechaza todas).

## Puertas de ADR-0006

| Puerta | Estado tras las correcciones |
|---|---|
| M-04 `acceptAndMark` atómico | Cumplida |
| M-05 longitudes exactas | Cumplida |
| M-06 ciclo de vida de secretos | Cumplida tras F12-M1, con regresión en `test/core/crypto/heap_test.dart` |
| B-02 estado `failed` y excepción única | Cumplida tras F12-B2 |
| B-04 sin efímera fija ni NN fuera de tests | Cumplida; guardrail 7 de `tool/check.sh` |
| B-05 bordes numéricos | Cumplida |
| B-07 tests | Cumplida en esta capa; huecos de la revisión añadidos |

## Trazabilidad

| Hallazgo | Problema | Resolución |
|---|---|---|
| F12-M1 | `SecretKey.sub` copiaba cada salida de HKDF al heap de Dart; quedaban `k_i2r` y `k_r2i` tras destruir las claves | Copia de memoria nativa a nativa; `heap_test.dart` escanea el heap en Linux (0 copias; 2 por clave con el defecto) |
| F12-M2 | `unwrap` podía generar una clave del Keystore nueva y sustituir la existente | Las lecturas nunca crean la clave; la escritura la genera solo si el alias no existe, sincronizada; T-34 para distinguir fallos en F1.3 |
| F12-M3 | Dos escrituras del mismo documento compartían el archivo temporal | Cola por documento en `SecureStore`; test de 5 escrituras concurrentes |
| F12-B1 | Restos de la privada al crear la identidad | Documento en un `Uint8List` de tamaño fijo y copia de la clave borrada |
| F12-B2 | Lectura fuera de turno con `StateError`; otros errores no limpiaban el estado; estática de longitud errónea | Toda lectura fuera de orden o tras el final lanza `CryptoFailure`; cualquier error abandona el handshake; longitud de la estática comprobada |
| F12-B3 | Excepciones de Kotlin con traza en logcat; borrado fuera de `finally`; `MissingPluginException`; fallo cacheado | `catch (Exception)` sin mensaje; borrado en `finally`; `MissingPluginException` como fallo; la carga no cachea errores; `write` borra en `finally` |
| F12-B4 | Textos inexactos | Comentario de `channel.dart`, CHANGELOG y ADR-0016 (copias del códec) corregidos |
| F12-B5 | Retornos de libsodium sin comprobar | `expand`, `extract` y `scalarmult_base` comprobados |
| F12-B6 | Primitivas con contador explícito usables desde otros módulos | Guardrail 7: `aeadSeal`, `aeadOpen` y `hkdf` solo en `lib/core/crypto`; ganchos de test nunca en `lib/` |
| F12-B7 | Huecos de pruebas | `ControlOpener` (repetición, falsificación, orden), contadores ≥ 2^48 y con el bit alto, openers destruidos, envío a otro isolate, mensaje 2 manipulado (KK e IKpsk1), prólogo distinto, `abandon` tras completar, 14 bajos órdenes, identidad de longitud o versión erróneas, escrituras concurrentes, temporal sobrante, Keystore roto; vector de sesión en el dispositivo (`integration_test/crypto_test.dart`) |
| Prueba en dispositivo | La primera ejecución encontró que el códec del canal devuelve una vista inmodificable que no se podía borrar | El puerto Dart copia la respuesta (ADR-0016) |

## Pendiente

- F1.3: distinguir fallos permanentes y transitorios del Keystore antes de ofrecer empezar de cero (T-34), un único
  dueño de la `psk` que la ponga a cero (C3), funciones de prólogo con `prologue.json` (C5) y el parser del QR con
  `qr.json`.
- F1.6: `control.json`; `Handshake.kk` con la pública precalculada para abaratar la prueba de candidatos (C2, T-19).
- F1.9: verificación del SHA-256 de libsodium en el job de release (T-16); revisar los extras de intent que acepta
  `FlutterActivity`.
