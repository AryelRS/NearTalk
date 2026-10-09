# ADR-0006: Criptografía, identidad y emparejamiento

- **Estado:** Accepted (2026-10-07) — revisión de seguridad sin hallazgos críticos ni altos
  ([informe](../reviews/2026-10-07-seguridad-adr-0006.md)); sus condiciones C1–C6 forman parte de la decisión. El
  código del spike no se promueve tal cual (ver "Puertas antes de promover").
- **Fecha:** 2026-10-06 (propuesta) · 2026-10-07 (aceptación)
- **Decisores:** arquitectura + revisión de seguridad + propietario (pidió la revisión)
- **Relacionado:** spec §11, §14, INV-005, INV-007, AS-005, DP-006 (aprobado), OQ-004, OQ-005, OQ-013, R-006, R-018

## Contexto

Necesitamos identidad por instalación, emparejamiento QR con confirmación mutua, sesiones autenticadas con
claves frescas, AEAD con anti-replay para control y voz sobre transporte no fiable, y que un relay futuro no lea
contenido. Prohibido implementar primitivas propias.

## Opciones a evaluar

| Opción | Pros | Contras |
|---|---|---|
| **libsodium vía FFI** (`sodium`/`sodium_libs` u otro binding) | Biblioteca auditada y muy usada: X25519, Ed25519, XChaCha20-Poly1305, `crypto_kx`, BLAKE2b | Binarios nativos (revisar procedencia y build reproducible para F-Droid); el binding Dart no está auditado |
| **`cryptography` (Dart) + `cryptography_flutter`** | API Dart cómoda; usa crypto de plataforma cuando existe | Implementación no auditada formalmente; riesgo de mantenimiento |
| **Primitivas nativas (Kotlin: Tink / JCA)** | Tink es auditada y sin GMS | Lleva cripto al lado nativo, contra ADR-0002 |
| **Patrón Noise (IK/KK/XX) sobre primitivas auditadas** | Construcción estándar con análisis formal; sin PKI | Implementación Dart a escribir o adoptar; requiere vectores oficiales |

## Propuesta inicial (a confirmar en F0.5)

- Primitivas: libsodium vía FFI.
- Handshake: patrón Noise estándar para pares que ya conocen la clave estática del otro tras el emparejamiento
  (candidatos: `KK` o `IK`), implementación verificada con vectores de prueba públicos; o `crypto_kx` + firma si
  Noise resulta inviable.
- Transporte: AEAD por mensaje con nonce derivado de contador explícito; ventana deslizante anti-replay para UDP.
- Claves de sesión nuevas por sesión PTT; nunca reutilizar nonces; borrar claves al cerrar sesión.
- Identidad: par de claves por instalación; la privada cifrada con clave no exportable del Android Keystore (AS-005).
- Emparejamiento: QR con `pairing_payload` (spec §11) + canal de retorno autenticado con `pairing_nonce`
  + huella/SAS mostrada en ambos dispositivos + confirmación mutua obligatoria (DP-006, sección siguiente).
- Canal público: sin confidencialidad; clave efímera por participante (OQ-005).

## Evaluación del spike F0.5 (2026-10-06)

El spike `spikes/crypto/` (Noise sobre libsodium, vectores oficiales, propiedades de NearTalk, runner en dispositivo)
se eliminó tras aceptar este ADR (`RULES.md` §10); se recupera con `git checkout e75395f -- spikes/crypto` como punto
de partida de F1.2, que debe superar las puertas de "Puertas antes de promover".

| Opción | Hallazgo | Resultado |
|---|---|---|
| `sodium` 4.0.4 (bindings FFI de libsodium) | BSD-3/ISC; trae el **código fuente** de libsodium 1.0.21 con firma minisign y lo compila en un build hook (host y Android, todas las ABI, ~0,3 MB por ABI; sin binarios descargados: apto para F-Droid). La API de alto nivel solo ofrece ChaCha20-Poly1305 *original*, no la variante IETF que exige Noise → se usan los bindings crudos (`package:sodium/sodium.ffi.dart`), que exponen todas las funciones. 4.1.x exige Dart 3.13; `sodium_libs` está discontinuado | **Elegida** |
| `cryptography` 2.9.0 | Apache-2.0, muy usada, sin auditoría formal; última versión 2025-11; X25519 en Dart puro sin garantía de tiempo constante verificada | Descartada |
| `pinenacl` 0.6.0 | MIT, port de TweetNaCl; sin publicaciones desde 2024-05 | Descartada |
| `noise_protocol_framework` 1.2.0 | MIT, ~77 descargas/mes, sobre pointycastle/elliptic, sin auditoría | Descartada |
| Tink / JCA (Kotlin) | Llevaría la criptografía al lado nativo, contra ADR-0002 | Descartada |

## Decisión

- **Primitivas:** libsodium vía `sodium` 4.0.4 (versión exacta), con sus bindings crudos encapsulados en un único
  archivo (`primitives.dart` en el spike; `lib/core/crypto/` en producto). Ninguna primitiva propia.
- **Suite Noise:** `25519_ChaChaPoly_SHA256`. Con SHA-256 todas las claves HKDF miden 32 bytes y el HMAC sale de
  libsodium (`crypto_auth_hmacsha256`); BLAKE2b obligaría a escribir un HMAC a mano.
- **Emparejamiento: `Noise_IKpsk1`** (cambiado desde IKpsk2 por la revisión, M-03). El invitado (iniciador) conoce la
  clave estática del invitador por el QR; el secreto de un solo uso del QR (`pairing_nonce`, 32 bytes) es la PSK y
  entra en el **mensaje 1**, así que el invitador verifica la posesión del QR **antes de responder** y calla si falla.
- **Sesiones entre emparejados: `Noise_KK`** (recomendación de la revisión y de OQ-004): ninguna clave estática viaja,
  hay silencio criptográfico ante bloqueados, borrados y extraños (apoya el bloqueo silencioso de spec §5), y el
  coste de probar contactos candidatos se limita con C2.
- **Transporte UDP:** nonce explícito en claro + ventana anti-replay; reglas obligatorias en C1.

### Reglas obligatorias (condiciones de la revisión de seguridad)

**C1 — Invariantes de transporte (M-01, B-05).**
1. El contador de nonce vive en el emisor (`seal(ad, pt) → (n, ct)`), sin parámetro de nonce público; se incrementa
   antes de cifrar; cada retransmisión vuelve a llamar a `seal`.
2. Un solo contador por clave de dirección para todo el tráfico, o claves distintas por tipo derivadas con HKDF y
   etiqueta de dominio. El modo de contador implícito no existe en transporte.
3. Tipos separados para handshake, emisor y receptor; el emisor no se copia entre isolates (se mueve).
4. Tope de nonce 2^48: al alcanzarlo, nueva sesión. Clave y contador nunca se persisten; reiniciar implica handshake.
5. El AD incluye la cabecera completa en claro (versión, tipo de mensaje, índice de sesión).
6. `open(n, ct)` encapsula ventana, descifrado y marcado de forma atómica. Ventana de 64–256 paquetes para voz;
   mensajes de control con contador estrictamente creciente.

**C2 — Mensaje 1 no confiable y límites de tasa (M-02).** La carga del mensaje 1 va vacía o se trata como no
confiable; ninguna acción visible (notificación, sonido, cuota de Zumbido, cambio de estado) ocurre hasta el primer
paquete de transporte válido del iniciador. Un objeto `Handshake` nuevo por datagrama y por origen; límite de tasa
por IP de origen y global **antes** de cualquier operación DH; medir el coste con 50 contactos en el dispositivo de
referencia (F1.6).

**C3 — Emparejamiento (M-03).** La PSK de 32 bytes vive solo en el QR: nunca en mDNS, nombres de servicio, logs ni
almacenamiento (para descubrimiento se usa un valor derivado con HKDF y etiqueta de dominio). `expiration` es
**obligatoria** (no opcional como en spec §11) y se mide con el reloj monótono del invitador. Un solo emparejamiento
completado por QR; mensajes 1 concurrentes atendidos con límite. La PSK se borra al completar, expirar o cancelar.
Longitudes validadas en el parser del QR. `FLAG_SECURE` en la pantalla del QR.

**C4 — SAS (M-07).** SAS de **≥ 48 bits** derivado con HKDF del hash del handshake con etiqueta
`"NearTalk SAS v1"` (nunca truncando `h` directamente). La UI exige comparar con la otra pantalla física; ambas
fallan si el otro lado nunca completó. Formato: 15 dígitos en cinco grupos de tres (`docs/protocol/v1.md` §4.4).

**C5 — Prologue y contexto (B-03).** El prologue incluye una etiqueta de contexto (`pairing`/`session`), la versión
del protocolo y, en emparejamiento, el hash del `pairing_payload`.

**C6 — Precisiones de texto (B-01, B-06).** Recogidas en la sección de emparejamiento mutuo y en la nota de cadena
de suministro de abajo.

### Cadena de suministro (B-06)

El build hook de `sodium` 4.0.4 compila el tarball incluido en el paquete pero **no** verifica su firma minisign (eso
lo hace la herramienta de los mantenedores). La revisión comprobó que el tarball es idéntico al de
`download.libsodium.org` y que la firma verifica con la clave publicada por libsodium; la confianza en cada build es
pub.dev + `pubspec.lock`. Al integrar en F1.2: fijar `sodium` y `ffi` a versión exacta, verificar el SHA-256 del
tarball en `tool/check.sh`, exigir `sodiumInit()` antes de usar primitivas y planificar la actualización a 4.1.x
cuando el SDK lo permita.

### Resultados

- Host: 6/6 vectores oficiales (cacophony) byte a byte, incluido IKpsk1; handshake KK 0,73 ms; frame de 80 bytes
  3,4 µs.
- **Dispositivos (2026-10-07, `spikes/crypto/device`)**, libsodium compilada desde fuente con el NDK:

  | Dispositivo | Vectores | Handshake KK (ambos lados) | Frame 80 B cifrar + descifrar |
  |---|---|---|---|
  | Xiaomi Redmi Note 9S (Snapdragon 720G, Android 12) | 6/6 | 1,97 ms | 0,0046 ms |
  | HONOR ELN-W09 (Snapdragon 680, Android 13, referencia) | 6/6 | 1,89 ms | 0,0060 ms |

  Criterios cumplidos con margen: handshake < 50 ms (×26) y frame < 0,5 ms (×83).

- **Producto (F1.2, 2026-10-09, Redmi Note 9S, profile):** handshake KK por los dos lados con derivación de claves,
  13–15 ms en caliente (38 ms en frío). Sigue dentro del criterio, pero es unas 7 veces el del spike: cada clave
  transitoria del handshake vive en su propio `sodium_malloc` (M-06). Antes de que F1.6 pruebe candidatos (C2), las
  claves transitorias pasan a una zona protegida por handshake (TD-006).

### Puertas antes de promover código a `lib/core/crypto`

M-04 (`acceptAndMark` atómico; el tope de nonce ya está corregido en el spike), M-05 (validar longitudes exactas en
primitivas y parsers), M-06 (`Handshake.finish()` que borre efímera, `ck` y `h`; `CipherState.destroy()` que lance en
uso posterior, nunca que degrade a texto en claro; `SecureKey`/`sodium_malloc` para claves de larga vida), B-02
(estado `failed`, excepción única, descarte silencioso, tamaño máximo), B-04 (sin efímera fija ni NN fuera de tests),
B-05 y los tests de B-07.

## Emparejamiento mutuo (DP-006, aprobado)

Requisito del propietario: el emparejamiento es siempre **mutuo y visible en ambos peers**; no debe existir un
estado en el que A considere a B emparejado y B no a A. Se diseña como máquina de estados explícita, idéntica en
ambos lados (el que muestra el QR es *invitador*, el que lo escanea *invitado*):

```text
Idle ──mostrar QR──► Inviting ─┐                 Idle ──escanear QR válido──► Joining ─┐
                               └── handshake autenticado con pairing_nonce ◄───────────┘
                                                 │ (el invitador obtiene la clave del invitado)
                                                 ▼
                                             Verifying        ambos muestran la misma huella/SAS
                                                 │ la persona pulsa «Confirmar» → enviar Confirm(transcript)
                                                 ▼
                                             AwaitingPeer     confirmación local hecha, falta la remota
                                                 │ llega Confirm del par con el mismo transcript
                                                 ▼
                                             Committing       persistir contacto `pending` → enviar Commit
                                                 │ llega Commit del par
                                                 ▼
                                             Paired           promover a `paired` → enviar CommitAck (idempotente)

Cualquier estado ──cancelar · expiración · huella distinta · rechazo · error──► Failed → Idle
                    (no se persiste nada; un `pending` propio se elimina)
```

Reglas:

- Solo `paired` aparece como contacto; `pending` se muestra como "Emparejamiento sin completar" con reintento.
- Ningún estado permite voz ni Zumbidos salvo `paired`, y además cada sesión exige un handshake KK en el que
  **ambos** demuestran conocer la clave estática del otro: un peer que borró al otro no puede completar sesiones.
- `Confirm` y `Commit` van ligados al transcript (`h`) del emparejamiento, que se guarda en el registro `pending`.
- El receptor acepta handshakes de contactos `pending` **solo** para la lista blanca {`Commit`, `CommitAck`}; nada
  más se procesa para ellos.
- `pending` tiene TTL: se completa en el siguiente contacto autenticado (el par `paired` reenvía `Commit`) o expira.

**Límite técnico demostrable (documentado, no ocultado):** sobre una red que puede perder mensajes, dos partes
no pueden alcanzar a la vez y con certeza un acuerdo final (problema de los dos generales). Si se pierde el último
`Commit`, puede existir una ventana en la que A esté en `paired` y B en `pending`. Lo que este diseño garantiza
(precisado por la revisión, B-01):

1. A en `paired` implica que B persistió `pending` **y** que su persona confirmó el SAS (B solo envía `Commit` tras
   su propio `Confirm` y el del otro).
2. Normalmente la asimetría es transitoria y se resuelve en el siguiente contacto. **No siempre:** si el `pending` de
   B expira sin contacto, A queda `paired` y B sin registro; A lo detecta por fallos de sesión y muestra el contacto
   como "requiere re-emparejar" (OQ-013, con aviso autenticado de abandono a definir en F1.4).
3. La política del **receptor** nunca acepta voz ni eventos de un contacto que no esté `paired` en su lado. Un lado
   `pending` con cliente modificado podría iniciar una sesión hacia A, que está `paired`; es aceptable porque esa
   persona ya confirmó el emparejamiento.

## Erratas y cambios posteriores (2026-10-09, protocolo v1)

- **Borrado de `pending`:** el diagrama dice "un `pending` propio se elimina" en `Failed`. Precisión: solo se borra
  si llega `PAIR_ABORT`, un `h` distinto, la persona cancela o el fallo ocurre antes de persistirlo; si se pierde el
  canal o vence un plazo con el `pending` ya persistido, se conserva para completarse en el siguiente contacto. Sin
  esto, la asimetría `paired`/nada sería permanente (`docs/protocol/v1.md` §4.5).
- **Bloqueados (DP-015):** "silencio criptográfico ante bloqueados" ya no se aplica. Un contacto bloqueado completa
  el handshake KK y siempre ve `unavailable`; el silencio queda para extraños y contactos borrados, para que el
  bloqueo no se distinga de "no disponible" (`docs/protocol/v1.md` §7.2).
- **SAS:** 15 dígitos en cinco grupos (`docs/protocol/v1.md` §4.4).

## Criterios de salida de F0.5 (cumplidos el 2026-10-07)

- [x] Elección documentada con licencia, estado de auditoría, mantenimiento y tamaño añadido.
- [x] Handshake + AEAD con vectores oficiales en host y en dos dispositivos ARM64 (6/6).
- [x] Coste en el dispositivo de referencia: handshake 1,89 ms (< 50 ms), frame 0,006 ms (< 0,5 ms).
- [x] Revisión `security-reviewer` sin hallazgos altos (condiciones C1–C6 incorporadas).
