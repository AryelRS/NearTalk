# ADR-0006: Criptografía, identidad y emparejamiento

- **Estado:** Proposed — debe aceptarse antes de enviar audio real (spec §11)
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura + revisión de seguridad
- **Relacionado:** spec §11, §14, INV-005, AS-005, DP-006 (aprobado), OQ-004, OQ-005, OQ-013, R-006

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
