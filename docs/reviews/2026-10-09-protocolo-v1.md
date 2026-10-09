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
  tasa constante). La verificación de la revisión 2 dejó hallazgos medios y bajos, integrados en la revisión 3
  (sección final).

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

## Verificación de la revisión 2

Ambos revisores verificaron la revisión 2 (commits `c66332a`…`21e5cd8`):

- `architect`: A1–A4 y M1–M13 resueltos; los vectores coinciden byte a byte con el texto. Aprobable tras N1–N5.
- `security-reviewer`: H-01, H-02 y H-03 cerrados; ningún hallazgo alto. Aprobable tras N-1 y, a ser posible,
  N-2 a N-4.

Todo se integró en la revisión 3 de `docs/protocol/v1.md`:

| Hallazgo | Problema | Resolución |
|---|---|---|
| N1, N-1 | Los descartes de media sin autenticar contaban para cortar la transmisión: DoS desde la LAN con el `rx_index` en claro | Solo los fallos tras el AEAD son violaciones; 150/s solo para autenticados; 2000/s por `rx_index` sin autenticar solo descarta (§6.3, §11); T-28; `counts_as_violation` en `frames.json` |
| N2, N-6, N8 | Las cuotas de `TX_REQUEST` cortaban una conversación normal; orden cuotas/política distinto de `architecture.md` §10 | Cuentan solo `AskReceiver` y `NotifyOnly`, 10/min y 60/10 min (AS-020); cuotas tras `decideVoice`, como en §10 (§8.2) |
| N3 | `PAIR_COMMIT` repetido a un contacto ya `paired` sin `ack_h` entraba en bucle | El registro `paired` conserva `h`; §9.2 admite `PAIR_COMMIT`/`ACK` con ese `h` (§4.5); `architecture.md` §8 |
| N4, N-5 | `STATUS` revelaba la pantalla bloqueada y no tenía precedencia | Lista ordenada igual que `decideVoice`; pantalla bloqueada, ocupación y cuotas solo con `TX_REJECT` (§9.1) |
| N5, N-3 | 1 handshake por contacto cada 10 s anulaba el reintento de `Connecting` | 3 canales cada 10 s (§7.2, §11) |
| N-2 | La memoria de `e` admitía basura y una repetición gastaba el turno | Solo se recuerdan `e` que coinciden con un contacto o verifican `psk`; el turno se cuenta en el primer `CONTROL` (§4.3, §7.2); T-22 |
| N-4 | `UNPAIR` faltaba en las reglas de secuencia | Añadido para el iniciador y durante una transmisión (§9.2) |
| N6, N-8 | Calendario de NSD y del QR con varias direcciones sin definir; instancias falsas desplazaban a la real | NSD 4 a la vez, primero las asociadas al contacto y luego al azar (§7.1); QR a 0/300/700/1000 ms (§4.3) |
| N7 | "Completar más tarde" sin disparador; más de 8 `pending` sin definir | En el siguiente canal con el contacto, tras el primer `STATUS`, nunca en segundo plano; con 8, falla antes de persistir (§4.5) |
| N9 | Referencias al antiguo rechazo con código de error | `architecture.md` §9 y §19, `docs/testing.md`, `docs/release.md` §5; AS-021 |
| L1 | `device_id` "no se usa" pero se compara | Solo para rechazar colisiones (§4.1) |
| L2 | `PAIR_ABORT` ante un bloqueado era distinguible | Sin respuesta; vence el plazo del SAS (§4.5) |
| L3, N-7 | Cancelar el QR y el emparejamiento en curso; aviso silencioso | Cancelar el QR no aborta un emparejamiento tras `PAIR_HELLO`; aviso también al callar un mensaje 1 verificado o al agotar los 5 (§4.3) |
| L4, L5, L7 | Valor inicial de `frame_seq`; inicio de `RX_REPORT`; cuerpo de `VERSIONS` | 0; desde `TX_ACCEPT`; reservado (§6.3, §8, §9.1) |
| L6 | Vectores | Mensajes 1 rechazados (`psk` equivocada, extraño), `rx_index` desconocido, duplicado, nota de Opus no decodificable |
| N-9 | Residuales y redacción | Residual de T-23 (≥ 20 IP agotan el presupuesto con QR activo); contador 2^48 − 1 reservado a `CLOSE` en control (§5.3); `rx_index` único entre canales vivos (§6.3) |

## Pendiente

- ~~Aprobación del propietario y versión `0.0.2` (F0.6)~~: aprobado el 2026-10-09 (revisión 3).
- F1.6: calibrar los presupuestos de §11 midiendo con 50 contactos (C2); reproducir todos los vectores.
- Antes de F1.5: medir el despertar por TCP (R-020).
- F1.7: calidad y batería con CBR (DP-016).
