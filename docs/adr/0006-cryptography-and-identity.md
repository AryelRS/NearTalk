# ADR-0006: Criptografía, identidad y emparejamiento

- **Estado:** Proposed — debe aceptarse antes de enviar audio real (spec §11)
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura + revisión de seguridad
- **Relacionado:** spec §11, §14, INV-005, AS-005, DP-006, OQ-004, OQ-005, R-006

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
  + huella/SAS mostrada en ambos dispositivos + confirmación mutua (DP-006).
- Canal público: sin confidencialidad; clave efímera por participante (OQ-005).

## Criterios de salida de F0.5

- Elección documentada con licencia, estado de auditoría, mantenimiento y tamaño añadido.
- Prototipo de handshake + AEAD entre dos dispositivos con vectores de prueba pasando.
- Coste medido: handshake < 50 ms y cifrado por frame < 0,5 ms en el dispositivo de referencia.
- Revisión por el agente `security-reviewer` sin hallazgos altos abiertos.
