# ADR-0006: Criptografía, identidad y emparejamiento

- **Estado:** Proposed — recomendación validada en host y en dispositivos (`spikes/crypto/`); falta la revisión de
  seguridad. Debe aceptarse antes de enviar audio real (spec §11)
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura + revisión de seguridad
- **Relacionado:** spec §11, §14, INV-005, AS-005, DP-006 (aprobado), OQ-004, OQ-005, OQ-013, R-006, R-018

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

| Opción | Hallazgo | Resultado |
|---|---|---|
| `sodium` 4.0.4 (bindings FFI de libsodium) | BSD-3/ISC; trae el **código fuente** de libsodium 1.0.21 con firma minisign y lo compila en un build hook (host y Android, todas las ABI, ~0,3 MB por ABI; sin binarios descargados: apto para F-Droid). La API de alto nivel solo ofrece ChaCha20-Poly1305 *original*, no la variante IETF que exige Noise → se usan los bindings crudos (`package:sodium/sodium.ffi.dart`), que exponen todas las funciones. 4.1.x exige Dart 3.13; `sodium_libs` está discontinuado | **Elegida** |
| `cryptography` 2.9.0 | Apache-2.0, muy usada, sin auditoría formal; última versión 2025-11; X25519 en Dart puro sin garantía de tiempo constante verificada | Descartada |
| `pinenacl` 0.6.0 | MIT, port de TweetNaCl; sin publicaciones desde 2024-05 | Descartada |
| `noise_protocol_framework` 1.2.0 | MIT, ~77 descargas/mes, sobre pointycastle/elliptic, sin auditoría | Descartada |
| Tink / JCA (Kotlin) | Llevaría la criptografía al lado nativo, contra ADR-0002 | Descartada |

**Recomendación (a aceptar con los criterios pendientes):**

- Primitivas: libsodium vía `sodium` 4.0.4, bindings crudos encapsulados en un único archivo (`primitives.dart` en el
  spike; `lib/core/crypto/` en producto). Ninguna primitiva propia.
- Suite Noise: `25519_ChaChaPoly_SHA256`. Con SHA-256, todas las claves HKDF miden 32 bytes y el HMAC sale de
  libsodium (`crypto_auth_hmacsha256`); BLAKE2b obligaría a escribir un HMAC a mano, así que se evita.
- **Emparejamiento: `Noise_IKpsk2`.** El invitado (iniciador) conoce la clave estática del invitador por el QR; el
  secreto de un solo uso del QR (`pairing_nonce`, 32 bytes) es la PSK. Sin el QR no se completa. El invitador aprende la
  clave del invitado en el primer mensaje. La huella/SAS se deriva del hash del handshake (formato en F0.6).
- **Sesiones entre emparejados: `Noise_IK` o `Noise_KK`** (ambas verificadas con vectores). IK: el respondedor sabe quién
  llama tras el primer mensaje (patrón de WireGuard). KK: ninguna clave estática viaja, pero el respondedor debe
  probar con cada contacto (coste despreciable a la escala de AS-016). Se decide en F0.6 junto con OQ-004.
- **Transporte UDP:** nonce explícito de 64 bits enviado en claro + ventana anti-replay (≥ 1024); un nonce solo se
  marca tras autenticar el paquete.
- Resultados en host: 5/5 vectores oficiales (cacophony) byte a byte; handshake KK 0,73 ms; frame de 80 bytes 3,4 µs.
- **Resultados en dispositivos (2026-10-07, `spikes/crypto/device`)**, libsodium compilada desde fuente con el NDK:

  | Dispositivo | Vectores | Handshake KK (ambos lados) | Frame 80 B cifrar + descifrar |
  |---|---|---|---|
  | Xiaomi Redmi Note 9S (Snapdragon 720G, Android 12) | 5/5 | 1,94 ms | 0,0050 ms |
  | HONOR ELN-W09 (Snapdragon 680, Android 13, referencia) | 5/5 | 1,92 ms | 0,0060 ms |

  Criterios cumplidos con margen: handshake < 50 ms (×26) y frame < 0,5 ms (×83).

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
- Ningún estado permite voz ni Zumbidos salvo `paired`, y además cada sesión exige un handshake en el que **ambos**
  demuestran conocer la clave estática del otro: un peer que borró al otro no puede completar sesiones.
- `pending` se completa sola en el siguiente contacto autenticado (el par `paired` reenvía `Commit`) o expira.

**Límite técnico demostrable (documentado, no ocultado):** sobre una red que puede perder mensajes, dos partes
no pueden alcanzar a la vez y con certeza un acuerdo final (problema de los dos generales). Si se pierde el último
`Commit`, puede existir una ventana en la que A esté en `paired` y B en `pending`. La garantía alcanzable, que este
diseño ofrece, es: (1) la asimetría es transitoria, visible como "sin completar" en el lado retrasado y se resuelve
en el siguiente contacto; (2) **nunca** fluye voz ni otro evento mientras un lado no esté `paired`: la política
del receptor solo acepta sesiones de contactos `paired`, y un `pending` solo se promueve al recibir un mensaje
autenticado del par, que únicamente envía quien ya está `paired` (y por tanto recibió el `Commit` del otro).
La simetría de la eliminación de contactos se trata en OQ-013.

## Criterios de salida de F0.5

- Elección documentada con licencia, estado de auditoría, mantenimiento y tamaño añadido.
- Prototipo de handshake + AEAD entre dos dispositivos con vectores de prueba pasando.
- Coste medido: handshake < 50 ms y cifrado por frame < 0,5 ms en el dispositivo de referencia.
- Revisión por el agente `security-reviewer` sin hallazgos altos abiertos.
