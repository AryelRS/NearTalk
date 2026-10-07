# Spike F0.5 — Noise sobre libsodium

Prototipo **desechable** para cerrar [ADR-0006](../../docs/adr/0006-cryptography-and-identity.md). Paquete Dart puro
(sin Flutter) que se prueba en el host; se elimina o se promueve a `lib/core/crypto` (con revisión de seguridad)
cuando el ADR se acepte (`RULES.md` §10).

## Qué contiene

| Archivo | Qué hace |
|---|---|
| `lib/primitives.dart` | Único archivo que toca libsodium (paquete `sodium` 4.0.4, bindings FFI crudos). X25519, ChaCha20-Poly1305 **IETF**, SHA-256, HMAC-SHA256 y aleatoriedad: todo de libsodium; aquí solo se copian bytes y se borran buffers nativos con `sodium_memzero` |
| `lib/noise.dart` | Noise Protocol Framework rev. 34 con `25519_ChaChaPoly_SHA256` para NN, KK, IK, KKpsk0, IKpsk1 e IKpsk2 |
| `lib/replay_window.dart` | Ventana deslizante anti-replay para nonces explícitos en UDP |
| `test/noise_vectors_test.dart` | Vectores oficiales de [cacophony](https://github.com/haskell-cryptography/cacophony) (dominio público) para los 6 patrones: mensajes, transporte y hash del handshake, byte a byte |
| `test/neartalk_properties_test.dart` | Propiedades de NearTalk: emparejamiento IKpsk1 (el invitador rechaza el mensaje 1 sin el secreto del QR), fallo cerrado sin contacto o con impostor, puntos de bajo orden, reordenación aceptada, replay y manipulación rechazados sin consumir nonces, tope de nonce |
| `bin/bench.dart` | Coste de un handshake KK y de proteger un frame de 80 bytes |

## Ejecutar

```bash
cd spikes/crypto
TMPDIR="$HOME/.cache/neartalk-tmp" dart test        # compila libsodium desde fuente la primera vez
TMPDIR="$HOME/.cache/neartalk-tmp" dart run bin/bench.dart
```

`TMPDIR` es necesario solo si la ruta del repositorio contiene espacios (R-018): el build hook de `sodium` 4.0.4
extrae entonces a un directorio temporal y luego lo mueve con `rename`, que falla si el temporal está en otro
sistema de archivos (por ejemplo `/tmp` en tmpfs). Basta con un `TMPDIR` sin espacios en el mismo sistema de archivos
que el repositorio.

## Resultados (2026-10-06, host x86_64, 12 hilos)

- 13/13 tests: los 5 vectores oficiales coinciden byte a byte.
- Handshake KK completo (ambos lados): **0,73 ms**. Cifrar + descifrar un frame de 80 bytes: **0,0034 ms**.
- Android: una app Flutter mínima con `sodium` 4.0.4 compila libsodium 1.0.21 desde fuente con el NDK
  (`arm64-v8a` 315 KB, `armeabi-v7a` 389 KB, `x86_64` 422 KB). Sin binarios precompilados descargados.
- **Dispositivos (2026-10-07, `device/`):** 5/5 vectores en ARM64; handshake KK 1,94 ms (Redmi Note 9S) y 1,92 ms
  (HONOR ELN-W09); frame 5–6 µs. Ejecutar: compilar `device/` con `TMPDIR` (R-018), instalar el APK de perfil y
  leer la línea `NTCRYPTO` de logcat.
- Con IKpsk1 (2026-10-07): 17/17 tests en host y 6/6 vectores en ambos dispositivos.
- **Revisión de seguridad (2026-10-07):** sin hallazgos altos; ADR-0006 aceptado. El spike **no** se promueve tal
  cual: ver las puertas en ADR-0006 y el informe en `docs/reviews/2026-10-07-seguridad-adr-0006.md`.
