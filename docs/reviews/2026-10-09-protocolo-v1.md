# Revisión del protocolo v1 (F0.6)

- **Fecha:** 2026-10-09
- **Revisores:** agentes `architect` y `security-reviewer` (`.claude/agents/`), a petición del propietario, sobre el
  borrador de `docs/protocol/v1.md` (commit `5269049`) y sus vectores (`2c98e86`)
- **Veredictos:**
  - `architect`: diseño sólido, sin defectos estructurales ni contradicciones con los invariantes; aprobable tras
    aplicar 4 hallazgos altos y 13 medios (cambios de texto, límites y algunos campos).
  - `security-reviewer`: sin hallazgos críticos; 2 altos y 8 medios, todos con regla propuesta; la construcción
    criptográfica (HKDF por canal y dirección, AD = cabecera, contadores, prólogos, SAS) es correcta.
- **Resultado:** todos los hallazgos se integraron en la revisión 2 de `docs/protocol/v1.md` y en los vectores. Dos
  medios eran decisiones de producto: el propietario aprobó **DP-015** (bloqueo indistinguible) y **DP-016** (voz a
  tasa constante).

## Comprobaciones de los revisores

- `tool/protocol_vectors.py` es determinista.
- Recalculadas de forma independiente (HMAC de la biblioteca estándar y ChaCha20-Poly1305): HKDF, SAS, prólogo de
  emparejamiento, descifrado de las tramas `CONTROL` y del datagrama `MEDIA`, longitudes 98/50/50/50. Coinciden byte a
  byte con el texto.
- Sesgo del SAS (`u64 mod 10^15`): como mucho 5,4·10⁻⁵ relativo; pérdida de min-entropía < 10⁻⁴ bit.
- El decodificador base64url de Python acepta QR no canónicos (motivó la regla de recodificar y comparar).

## Trazabilidad

| Hallazgo | Problema | Resolución (sección de v1.md) |
|---|---|---|
| A1 | El emisor no detecta que el receptor desaparece | Vivacidad: 3 s sin `CONTROL` en `Talking` (§8.1, §11) |
| A2, H-16 | `pending` podía borrarse tras enviar `PAIR_COMMIT`; marca de ACK sin definir | Reglas de borrado, `ack_h` persistida, `pending` → `paired` con COMMIT o ACK, lista blanca (§4.5); erratas en ADR-0006 |
| A3, H-03 | Un mensaje 1 de KK repetido reemplazaba el canal vivo y podía envenenar la caché | Efectos solo tras el primer `CONTROL` válido; memoria de 256 `e` (§7.2); T-22 |
| A4 | Carrera `TX_END`/`TX_STOP` cerraba con error | El respondedor ignora `TX_END` de transmisiones que él cerró (§8.2, §9.2) |
| H-01, M5 | `VERSION_UNSUPPORTED` sin autenticar: bloqueo persistente de contactos e ingeniería social | Eliminado: versión desconocida → silencio; negociación futura dentro del canal (`VERSIONS`) o por el QR (§13); T-24 |
| H-02, M8 | Los presupuestos de §11 eran un DoS y no escalaban a decenas de contactos | Presupuestos separados conocidas/desconocidas, 2 semiabiertas por IP con expulsión, 32 canales, solo cuentan mensajes 1 de QR con PSK válida (§4.3, §11); T-23 |
| H-04 | El bloqueo era distinguible por el comportamiento | **DP-015**: el bloqueado completa el handshake y ve `unavailable` (§7.2, §9.1); T-25 |
| H-05 | Solicitudes y Zumbidos sin cuota por identidad | Cuotas por contacto en el receptor, evaluadas en cada mensaje (§8.2, §11); T-27 |
| H-06 | Tamaños de paquete en VBR revelan contenido | **DP-016**: CBR con relleno a tamaño `S`, sin huecos ni DTX (§6.3); T-26; ADR-0008 |
| H-07, M2 | `device_id` y nombre no ligados al SAS; duplicados y re-emparejamiento sin definir | Contactos indexados por `s_pub`; reglas de bloqueado, re-emparejamiento y colisión; comprobación del `device_id` del QR (§4.1, §4.5) |
| H-08, M2 | Foto del QR: adelantarse, bloquear o consumir el QR; plazos | Un QR activo, un canal por QR con detección y aviso, plazos por paso, PSK a cero al salir (§4.2, §4.3, §11); T-31 |
| H-09 | Entradas hostiles de un contacto y UDP sin presupuesto | Validación antes de decodificar, 150 datagramas/s, socket UDP solo durante la transmisión (§6.3); T-28 |
| H-10 | Sondas de presencia | Solo contactos visibles, escalonadas; 1 handshake por contacto cada 10 s; `OFFLINE` sin listener (§9.1, §10); T-30 |
| H-11, M2 | Destinos fuera de la red local | Solo subredes de interfaces propias (§4.3, §7.1); T-29 |
| H-12, M10 | Parser del QR | Canónico, bajo orden, bordes de rango y direcciones con vectores (§4.2, `qr.json`) |
| H-13 | Oráculos de tiempo | Prueba de todos los candidatos y silencio a hora fija 250 ± 50 ms (§7.2) |
| H-14 | Redacción de contadores y claves | Contador del emisor, `Split()` destruido, sin `k_media_r2i` (§5.2, §5.3) |
| H-15, M3, M4, M11 | Reglas de canal, vida, `STATUS`, huecos del codec | Vidas asimétricas, reintento único en `Connecting`, tasa de control, `STATUS` explícito, `CLOSE(done)`, prefijo de longitud, `ref_msg_type` (§6.2, §7.3, §7.4, §9) |
| H-17 | `display_name` saneado solo en la UI | Tipo `name` validado en el parser (§2), con vectores |
| H-18 | `RX_REPORT` podía delatar el modo | Estadísticas de llegada en todos los modos (§8.2) |
| H-19 | Persistencia sin documentar | `architecture.md` §8 y v1.md §14 |
| H-20, M10 | Vectores sin handshake real ni ventana | `noise_reference.json`, `handshake.json` y secuencia de ventana en `frames.json` (§15) |
| M1 | Mensajes permitidos al completar `pending` | Lista blanca y `STATUS` siempre primero (§4.5, §9.2) |
| M6 | Captura antes de `TX_ACCEPT` contradecía spec §6 | AS-017 (§8.1) |
| M7 | Fin de transmisión y orden de apertura | `frame_count`, 250 ms de margen, `TX_ACCEPT` antes de abrir audio, `ask` → `TX_REJECT` (§8.2) |
| M9 | Estrategia de conexión ambigua; despertar por TCP sin medir | Intentos condicionados, NSD desde 700 ms, `TCP_NODELAY` (§6.2, §7.1); R-020 |
| M12 | Claves por canal frente a "clave de sesión" de spec §7 | AS-018 (§3) |
| M13 | Compatibilidad con F2 sin cambiar `version` | `BUZZ` ignorable, bits reservados ignorados, rangos reservados (§6.1, §9) |
| B1 | Campos sin consumidor | `frame_ms` fuera del frame; `jitter_ms` eliminado; `bitrate_kbps` fija `S`; `expires_in` solo pista |
| B2 | Silencio ante bloqueados distinguible | Resuelto por DP-015 |
| B3 | Referencias obsoletas | `ROADMAP.md` (IKpsk1), `architecture.md` §9, T-02 |
| B4 | Deriva de los fixtures | Sin cambio: el generador es determinista; añadir la comprobación a CI requiere `python3-cryptography` (opcional) |

## Pendiente

- Aprobación del propietario y versión `0.0.2` (F0.6).
- F1.6: calibrar los presupuestos de §11 midiendo con 50 contactos (C2); reproducir todos los vectores.
- Antes de F1.5: medir el despertar por TCP (R-020).
- F1.7: calidad y batería con CBR (DP-016).
