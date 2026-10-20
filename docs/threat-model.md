# Modelo de amenazas y controles de seguridad

> Base: spec §11, §14 e invariantes INV-001…INV-010. Política de divulgación en [`SECURITY.md`](../SECURITY.md).
> Revisar este documento al cerrar cada fase y al aceptar ADR-0006/0007.

## 1. Activos

| Activo | Por qué importa |
|---|---|
| Contenido de voz | Privacidad; jamás debe persistir ni filtrarse (INV-001) |
| Clave privada de identidad | Suplantación total del usuario |
| Claves de sesión y nonces | Descifrado/repetición de sesiones |
| Lista de contactos y políticas | Grafo social; revela relaciones |
| Presencia y disponibilidad | Rastreo físico y patrones de vida |
| Control del receptor (DND, bloqueo, cuotas) | Protección contra acoso (INV-003, INV-007) |
| Consentimiento de datos móviles | Costos inesperados |

## 2. Fronteras de confianza

```text
[Usuario] ⇄ [UI Flutter] ⇄ [Núcleo Dart] ⇄ [Puentes] ⇄ [Android nativo] ⇄ [SO / otras apps]
                                         ⇅
                              [Red local hostil] ⇄ [Pares (pueden ser maliciosos)]
                                         ⇅ (F3)
                                  [Relay no confiable]
```

Todo lo que cruza la red se trata como hostil hasta autenticarlo. Un par emparejado autenticado sigue siendo
no confiable respecto a cuotas y política (cliente modificado).

## 3. Amenazas y mitigaciones

STRIDE aplicado + tabla de spec §14.

| ID | Amenaza | Categoría | Mitigación | Estado |
|---|---|---|---|---|
| T-01 | Persona no autorizada en la misma Wi-Fi escucha o inyecta audio | I, T, S | Handshake autenticado mutuo + AEAD antes de cualquier audio (ADR-0006) | Diseño |
| T-02 | Repetición de paquetes de control/voz capturados | T | Contadores + ventana anti-replay; claves por sesión; AD = cabecera completa y contador del emisor; contador estricto en TCP y ventana de 128 en UDP (`docs/protocol/v1.md` §5) | Diseño |
| T-03 | Cliente modificado ignora DND o cuotas | E | Política y cuotas evaluadas solo en el receptor (INV-007) | Diseño |
| T-04 | Contacto abusivo (spam de voz o Zumbidos) | DoS, acoso | Bloquear/silenciar desde pantalla y notificación; cuotas; DND sin bypass | Diseño |
| T-05 | Rastreo de presencia por terceros en LAN | I | Nombre de servicio aleatorio por arranque, sin TXT; reconocimiento por handshake autenticado (OQ-004, ADR-0007). Siguen visibles la IP y la MAC aleatorizada por red: riesgo residual; las sondas de presencia y el barrido NSD también son tráfico observable (T-30) | Diseño (verificado en F0.2) |
| T-06 | Dispositivo extraviado | I | Clave envuelta por Keystore; sin backups; revocación y re-emparejamiento | Diseño |
| T-07 | Suplantación en emparejamiento (QR fotografiado, MITM) | S | `pairing_nonce` de un solo uso como PSK de IKpsk1, expiración obligatoria, SAS ≥ 48 bits comparado entre pantallas (ADR-0006 C3–C4). Quien fotografía el QR tiene lo mismo que el invitado legítimo: la comparación humana del SAS es la última defensa (T-21) | Implementado en F1.3 (parser y flujo de `lib/core/protocol/qr.dart` y `lib/core/pairing`) |
| T-08 | Fuga de audio o claves por logs, crash dumps, cachés, backups | I | ADR-0005, logging sanitizado, `allowBackup=false`, sin SDKs de crash | Parcial (F0.0) |
| T-09 | Otra app invoca componentes de NearTalk (intents, servicio, acciones de notificación) | E | Componentes `exported=false` salvo launcher; `PendingIntent.FLAG_IMMUTABLE`; acciones de notificación sin parámetros controlables desde fuera | Diseño |
| T-10 | Parser de red o QR explotado con entradas malformadas | T, DoS | Parsers estrictos con límites; tests con entradas aleatorias; código nativo mínimo | Diseño |
| T-11 | Suplantación de nombre visible (homógrafos, overrides bidi) | S | Alias local editable (OQ-010, F1.3); el nombre recibido pasa por el tipo `name` estricto y `sanitizeName`; alias propio también saneado. Pendiente: aviso de nombre repetido, huella visible y los caracteres invisibles que la lista del protocolo no cubre (U+00AD, U+2061–2064, U+180E, U+115F/1160/3164, U+FFFC, U+FFF9–FFFB, etiquetas U+E0000–E007F): errata del protocolo y de la UI | Parcial (F1.3) |
| T-12 | Escucha maliciosa en canal público | I | Advertencia obligatoria, banda persistente, sin promesa de confidencialidad (INV-009) | Diseño |
| T-13 | Saturación o suplantación en canal público | DoS, S | Límite de duración, backoff, sin identidad atribuida (OQ-005/006) | Abierto |
| T-14 | Relay curioso (F3) | I | E2E; relay solo ve metadatos mínimos | Futuro |
| T-15 | Consumo de datos móviles sin permiso | — | Consentimiento independiente, desactivado por defecto (DP-011) | Diseño |
| T-16 | Dependencia comprometida (supply chain) | T | Política de dependencias, `pubspec.lock` versionado, revisión de cambios, Dependabot. `sodium` 4.0.4, `ffi` 2.2.0 y `flutter_zxing` 3.1.0 a versión exacta; SHA-256 del código fuente de libsodium verificado por `tool/check.sh` (firma minisign comprobada el 2026-10-09); sin avisos OSV para las versiones fijadas (2026-10-09 y 2026-10-12). `flutter_zxing` (MIT) lleva zxing-cpp (Apache-2.0) en C++, que OSV cubre mal; el manifest fusionado solo conserva `INTERNET` y `CAMERA` (ADR-0011) | Mitigado en F1.2/F1.3; falta aplicar la verificación en el job de release (F1.9) |
| T-17 | Interrupción en situación sensible (sonar en mal momento) | — | DND sin bypass, respeto a DND del sistema y llamadas, control de pantalla bloqueada. **2026-10-19 (TD-025):** `isInCall` (`AudioManager.mode != MODE_NORMAL`, sin permisos; desconocido o error de plataforma = llamada) rellena `inPhoneCall`; `decideVoice` rechaza y la regla 4 de `STATUS` responde `unavailable` sin motivo (los bloqueados ya reciben siempre `unavailable`); cada `RX_REPORT` (1/s) relee el dispositivo y corta si empieza una llamada o el DND del sistema. NearTalk no llama a `setMode`, así que su propio AAudio `VOICE_COMMUNICATION` no cambia el modo. Mientras dura la llamada o el DND del sistema y hay canales confirmados, el dispositivo se relee cada 5 s, así que el final de la llamada llega a los contactos sin sonda nueva. **Verificado el 2026-10-19 en el Redmi (llamada VoIP, `MODE_IN_COMMUNICATION`):** la recepción se corta, el HONOR deja de ver «En red local» y lo recupera a los pocos segundos de colgar; 7 s de recepción sin llamada siguieron en `MODE_NORMAL`. Residuales: hasta ~1-1,5 s de audio sobre una llamada que empieza durante la recepción (sondeo, no evento); `acceptIncoming` tras la pregunta no relee el dispositivo; falsos negativos con VoIP que no fija `MODE_IN_COMMUNICATION` o que suena solo con notificación; una app que deja el modo atascado bloquea la recepción y muestra `unavailable` a los contactos hasta que su proceso muere, sin que la UI explique el motivo; un contacto emparejado puede inferir la duración de llamadas por las transiciones de `STATUS` (aceptado por la regla 4 de §9.1) | Mitigado en parte |
| T-18 | Notificación en pantalla bloqueada revela con quién hablas | I | La notificación de voz entrante (TD-020) lleva `VISIBILITY_PRIVATE` y una versión pública genérica («Un contacto quiere hablar»). **Insuficiente (revisión de seguridad del 2026-10-15):** Android solo muestra la versión pública si la persona eligió ocultar el contenido sensible en la pantalla de bloqueo; con el ajuste por defecto de AOSP (mostrar todo) se ve «<nombre> está hablando». El `lockscreenVisibility` del canal no lo corrige: Android lo restablece cuando la app crea el canal. **Corregido el 2026-10-15 (`e7f319c`):** con el keyguard puesto la notificación misma va sin nombre («NearTalk · Un contacto quiere hablar»), se vuelve a redactar al apagarse la pantalla (`ACTION_SCREEN_OFF`), recupera el nombre al desbloquear (`ACTION_USER_PRESENT`) y es `setLocalOnly` (no llega al reloj). Verificado en el HONOR (Android 13, ajuste por defecto) con `dumpsys notification --noredact`. Residuales: con la pantalla bloqueada **con deslizar** también se redacta, pero cualquiera puede desbloquear; apps con acceso a las notificaciones (I2) | Mitigado |
| T-19 | Inundación o repetición del mensaje 1 del handshake (CPU, batería, acciones repetibles) | DoS, T | Límite de tasa por origen y global antes de cualquier DH; carga del mensaje 1 no confiable; ninguna acción visible hasta el primer paquete de transporte válido (ADR-0006 C2); los límites no deben convertirse en DoS: presupuestos separados para IP conocidas y desconocidas (T-23). **Implementado el 2026-10-19 (TD-023):** `HandshakeBudget` antes de cualquier DH (IP conocida 30 cada 10 s; desconocidas 5 por IP y 100 en total), memoria de `e` y cierre silencioso a 250 ± 50 ms desde la última trama. Residual: cada mensaje 1 cuesta un `Handshake.kk` completo por contacto (tres X25519 y varios `sodium_malloc`, TD-006/TD-010), sin medir con 50 contactos; si el bucle supera 300 ms, el cierre llega al terminar el trabajo y su hora revela cuántos contactos hay. Una IP pasa a «conocida» solo con el primer `CONTROL` válido, así que un mensaje 1 repetido no la saca del tope global (corregido tras la revisión del 2026-10-19) | Mitigado en parte |
| T-20 | Material de claves residual en el heap de Dart tras la sesión | I | Riesgo residual aceptado ante un sistema comprometido (spec §7); `SecretKey` en `sodium_malloc` para la identidad y los secretos de handshake y de sesión (`lib/core/crypto/sodium.dart`, F1.2); `test/core/crypto/heap_test.dart` comprueba en Linux que ninguna clave de sesión queda en el heap de Dart. Quedan copias que no se pueden borrar con garantía: el texto en claro del almacén local en el códec del canal de plataforma (Kotlin y Dart), la copia temporal al crear la identidad (ADR-0016) y, en el emparejamiento, el texto del QR con la `psk`, los módulos que dibuja `QrCodeView` y los búferes de zxing, que viven hasta el recolector; `parseInvite` borra el payload y deja una sola copia de la `psk` en `SecretKey` | Aceptado |
| T-21 | Atacante con la foto del QR que intenta igualar el SAS en un ataque de intermediario | S | SAS ≥ 48 bits derivado con HKDF, QR de un solo uso con expiración corta, comparación obligatoria entre pantallas físicas (ADR-0006 C4) | Implementado en F1.3: SAS de 15 dígitos leído por grupos; la comparación depende de la persona |
| T-22 | Mensaje 1 de KK capturado y repetido: corta canales, envenena la dirección cacheada o revela si alguien sigue siendo contacto (extiende T-19) | T, DoS | Efectos solo tras el primer `CONTROL` válido del iniciador; memoria de las últimas 256 `e` que coincidieron con un contacto; el límite de canales por contacto se cuenta en el primer `CONTROL`, así que una repetición no gasta el turno (`docs/protocol/v1.md` §7.2) | Diseño |
| T-23 | Agotar los presupuestos de handshake o las conexiones a medio abrir desde la LAN (DoS de recepción y emparejamiento) | DoS | Presupuestos separados para IP conocidas y desconocidas; 2 conexiones a medio abrir por IP y 8 en total, con expulsión de la más antigua de la IP con más (`HalfOpenLimits`, F1.3); el anfitrión rechaza orígenes fuera de sus redes; solo cuentan los mensajes 1 de emparejamiento que verifican la PSK (§4.3, §11). **Listener de sesión, 2026-10-19 (TD-023):** filtro de origen por subredes propias, `HalfOpenLimits` (2 por IP, 8 en total) y `HandshakeBudget` (5 por IP desconocida y 100 en total cada 10 s; 30 por IP conocida). Pendiente: calibración con 50 contactos (≤ 5 % de un núcleo, T-19). Residual: un atacante con 20 IP agota las 100 desconocidas y calla a todo contacto que aún no tenga IP conocida (p. ej., recién llegado a otra red); con un QR activo, un atacante con muchas IP en la LAN agota ese presupuesto e impide el emparejamiento (se genera otro QR); un contacto que cambió de IP compite en él | Aceptado en parte |
| T-24 | Respuesta de versión sin autenticar usada para bloquear contactos o empujar a instalar un APK falso | DoS, S | No existe: versión desconocida → silencio; la incompatibilidad solo se comunica por canal autenticado o por el QR (§13) | Diseño |
| T-25 | Inferir el bloqueo o la política del receptor por el comportamiento del protocolo (OQ-003) | I | DP-015: el bloqueado completa el handshake y siempre ve `unavailable`; residual: la espera de `ask` frente a un rechazo inmediato. Desviación abierta (revisión del 2026-10-15): la latencia de `TX_ACCEPT` distingue `notify_only` (pantalla bloqueada) de `AcceptVoice` mientras la salida de audio se abra antes de `TX_ACCEPT` (190–454 ms, TD-017), contra ADR-0014 punto 6 | Diseño |
| T-26 | Tamaño y cadencia de la voz cifrada revelan idioma o frases (VBR, DTX) | I | DP-016: CBR con relleno a tamaño fijo, sin huecos ni DTX en 1:1 (§6.3) | Diseño |
| T-27 | Contacto abusivo mediante solicitudes de transmisión o Zumbidos en bucle (extiende T-04) | DoS, acoso | Cuotas por identidad en el receptor, evaluadas en cada mensaje: solicitudes que reclaman atención (`AskReceiver`, `NotifyOnly`; AS-020) y Zumbidos (spec §8) (§8.2, §11) | Diseño |
| T-28 | Entrada hostil de un contacto autenticado (paquetes Opus manipulados, `frame_seq` absurdos, inundación UDP) o de un tercero que inyecta datagramas con el `rx_index` que ve en claro para cortar la transmisión | T, DoS | Validación antes de decodificar, tamaño fijo, 150 datagramas/s autenticados; solo los datagramas autenticados cuentan como violaciones y pueden cortar la transmisión; los no autenticados se descartan sin contar (≤ 2000/s por `rx_index`); socket UDP solo durante una transmisión aceptada (§6.3) | Diseño |
| T-29 | QR manipulado o dirección cacheada que dirige conexiones fuera de la red local | T | Solo IP privadas o de enlace local en el QR; solo se conecta a subredes de interfaces propias (§4.2, §7.1) | Implementado en F1.3: el invitado conecta solo a subredes propias y el anfitrión rechaza orígenes fuera de ellas |
| T-30 | Sondas de presencia: revelan a cada contacto que la app está abierta y a un observador el conjunto de contactos en línea; instancia NSD hostil en el barrido (extiende T-05) | I | Solo contactos visibles, escalonadas, 1 cada 30 s; 3 canales por contacto cada 10 s en el respondedor; barrido ≤ 16 instancias, 4 a la vez, primero las ya asociadas al contacto. Riesgo residual declarado. Sondas activas en producción desde el cierre del MVP 1 (TD-015). Desviaciones abiertas (revisión del 2026-10-15): también se sondea en `OFFLINE` (spec §4: no anunciar presencia); la última dirección de un contacto no se filtra por las subredes propias (§7.1), así que en otra red se intentan las IP de la anterior en el puerto de control, una huella que enlaza el dispositivo entre redes pese a la MAC aleatoria; el barrido prueba todas las instancias NSD en orden fijo y sin el límite de 16. **Corregido el 2026-10-15 (`c373939`):** en `OFFLINE` no hay rondas ni sondas, los canales salientes reciben `CLOSE(offline)` y se olvida la presencia; la última dirección solo se llama si está en una subred propia (`PeerDiscovery.isLocalAddress`); como mucho 16 extremos y ningún intento nuevo pasados 3 s. **Corregido el 2026-10-19 (TD-023):** tras la última dirección, ≤ 16 instancias al azar, 4 a la vez; gana la primera que completa KK y la presencia y la dirección solo se aprenden de ella. Corregido tras la revisión del 2026-10-19: el barrido NSD empieza a los 700 ms aunque la última dirección siga pendiente, y solo el ganador envía `STATUS_ACK`. Desviación abierta: sin los reintentos de despertar a 0/300 ms (R-020) y sin acotar cada intento al plazo restante, así que un fallo puede tardar hasta ~5 s en mostrarse. Residual declarado: muchas instancias falsas que retienen la conexión reducen la probabilidad de llegar a la real por NSD | Aceptado en parte |
| T-31 | Foto del QR: adelantarse al invitado, bloquear o consumir el QR; `device_id` y nombre no ligados al SAS (extiende T-07, T-11, T-21) | S | Un canal por QR con detección y aviso; contactos indexados por clave pública; plazos por paso; comparar los 15 dígitos del SAS (§4). Implementado en F1.3 (`PairingHost`: 5 mensajes 1 verificados por QR, aviso y aborto si otro dispositivo usa el código tras `PAIR_HELLO`; `hide()` cancela el QR al ocultar la app). Residual: quien no compara los 15 dígitos | Implementado en F1.3 |
| T-32 | Código con el UID de la app, o root con el dispositivo ya desbloqueado una vez, descifra el almacén local: la clave del Keystore no exige autenticación ni `setUnlockedDeviceRequired`, porque la app recibe con la pantalla bloqueada (extiende T-06) | I | La clave no es extraíble del Keystore, aunque sí utilizable; protegen el cifrado de archivos del sistema y el bloqueo de pantalla (ADR-0016) | Aceptado |
| T-33 | Restaurar una versión anterior válida de un documento local (p. ej., deshacer un bloqueo) | T | Ninguna: el dato asociado es el nombre, sin contador; requiere escribir en el almacenamiento privado de la app (fuera del modelo, spec §7). Revisar en F1.4 si el bloqueo necesita integridad propia | Aceptado |
| T-34 | Clave del Keystore perdida, invalidada por el fabricante o confundida con un fallo transitorio: identidad y contactos ilegibles, o la persona destruye su identidad por un fallo pasajero | DoS | `StorageFailure.permanent` solo para `key_lost` (clave ausente o invalidada), `tampered` (el documento no autentica) y documentos con esquema o formato inesperado; el resto es transitorio y solo ofrece reintentar. «Empezar de cero» exige la confirmación y borra los documentos y la clave (F1.3). Residuos: un esquema más nuevo (tras volver a una versión anterior) se trata como permanente con el texto de clave perdida; `getKey == null` y `UnrecoverableKeyException` se clasifican sin reintentos; `startOver` borra todo aunque falle un solo documento | Mitigado en F1.3, con residuos |
| T-35 | Otra app captura la voz reproducida con `AudioPlaybackCapture` (grabación de pantalla con el consentimiento de la persona), que Android permite por defecto desde la API 29 | I | `android:allowAudioPlaybackCapture="false"` en el manifest (encontrado en la validación de F1.2 con `dumpsys package`); en F1.7, comprobar que la ruta de media lo respeta | Mitigado (F1.2) |
| T-36 | Inundación de tramas pequeñas antes de autenticar que agota la memoria del emparejamiento o del listener (11 MiB en la red costaban unos 250 MiB) | DoS | La cola de `FrameConnection` admite 8 tramas, cierra al superarla y descarta lo que llega al cerrar (F1.3); es la misma clase que usarán el listener y los canales de sesión (F1.5/F1.6) | Mitigado en F1.3 |
| T-37 | Semiabiertas y CPU del anfitrión de emparejamiento: unas pocas IP ocupan los cupos o gastan DH con mensajes 1 falsos (extiende T-23) | DoS | `HalfOpenLimits` con expulsión y filtro de origen (F1.3); presupuesto por IP desconocida en F1.6 | Mitigado en parte |
| T-38 | El estado en memoria difiere del disco: se muestra un contacto que un reinicio perdería, o un bloqueo que parece aplicado y no se guardó (extiende T-33; puerta de F1.4) | T | Contactos y ajustes se publican solo tras persistir y los cambios se aplican en orden; `rename` y `update` parten del valor vigente (F1.3). Residual identificado el 2026-10-15: si falla guardar un `UNPAIR`, se ignora el error y otros canales pueden conservar autorización (TD-024, R-022). **Corregido el 2026-10-19 (TD-024):** `markUnpaired` falla cerrado: aplica la revocación en memoria aunque no se guarde (cierra canales, no autoriza nada) y devuelve el error; la siguiente escritura correcta la persiste. Residuales: si no hay otra escritura antes de reiniciar, la revocación se pierde (la sesión ignora el error y no reintenta); al cancelarse un re-emparejamiento de un contacto ya `paired`, `_Conversation._end` restaura con `save(before)` la copia anterior y deshace un bloqueo o un `UNPAIR` recibidos mientras tanto (`lib/core/pairing/pairing.dart`, revisión del 2026-10-19). **Corregido en parte el 2026-10-19 (TD-026):** `ContactsRepository.put` construye desde el valor vigente; `_commit` conserva la política actual (un bloqueo durante el emparejamiento se mantiene); `_end` restaura el emparejamiento anterior con la política actual y no toca un contacto borrado o `unpaired`; una revocación no guardada se reintenta a los 2 s, 10 s, 1 min y 5 min. Tras la revisión de seguridad: `_commit` aborta si encuentra un `unpaired` recibido durante el re-emparejamiento, `_markPaired` solo cambia el registro de esta conversación (mismo `pairingHash`, nunca un `unpaired` ni un borrado) y `_end` solo deshace ese mismo registro. Residuales: agotados los reintentos (~6 min) la revocación sigue solo en memoria; al cancelar un emparejamiento nuevo, `remove` descarta un bloqueo aplicado al `pending` mientras tanto | Mitigado en parte |
| T-39 | Oráculos del emparejamiento: la colisión de `device_id` y el cierre del anfitrión que bloqueó al par se distinguen de un fallo ordinario (extiende T-25) | I | Nunca se envía nada a un par bloqueado, ni el aborto; la colisión de `device_id` se anuncia como abortar. Residual: quien tiene el QR puede preguntar «¿tienes un contacto con este `device_id`?» viendo `peerCancelled` en lugar del SAS | Aceptado en parte |
| T-40 | El decodificador nativo de QR procesa imágenes no confiables dentro del proceso | T | Solo `Format.qrCode`; el contenido se valida en Dart con el parser estricto; `flutter_zxing` encapsulado en dos archivos (guardrail 8) y fijado a una versión; sin galería (ADR-0011) | Mitigado en parte |
| T-41 | Un tercero repite un mensaje 1 de KK capturado (pasados 10 min, o antes si 256 handshakes más recientes vacían la memoria de `e`, lo que las sondas aceleran): el canal, sin primer `CONTROL`, recibe cada cambio de `STATUS` y el `CLOSE(offline)` y no caduca, porque el respondedor no cierra por inactividad ni por vida (TD-017) (extiende T-22) | I, DoS | El contenido va cifrado: el tercero ve cuándo cambia el estado del receptor para ese contacto y puede acumular canales (sockets y claves). **Mitigado en parte el 2026-10-15 (`c373939`):** el respondedor cierra a los 40 s sin mensajes (`CLOSE(idle)`) y a los 10 min (`CLOSE(lifetime)`), nunca bajo su transmisión; un canal repetido vive como mucho 40 s. **Mitigado el 2026-10-19 (TD-023, protocolo v1 rev. 4):** `STATUS_ACK` y canales «confirmados»: solo estos reciben cambios de `STATUS` (§7.3); `STATUS_ACK` no reinicia la inactividad; máximo de 32 canales entrantes. Residuales: la repetición revela que el dispositivo está en línea y conserva ese contacto, y recibe el primer `STATUS` (cifrado, tamaño fijo) y el `CLOSE(offline)`; con 32 canales, cada handshake completado, también uno repetido, expulsa el canal sin confirmar más antiguo, que puede ser una sonda legítima de un 0.0.2 (sin `STATUS_ACK`) — un efecto anterior al primer `CONTROL` que §11 no prevé; un iniciador 0.0.2 ve una presencia obsoleta hasta reabrir el canal (AS-023) | Mitigado en parte |
| T-42 | Quien tiene el teléfono bloqueado usa los botones de la notificación sin desbloquear: oye en vivo una transmisión (`Escuchar`; también el de una solicitud `ask` si la pantalla se bloqueó durante ella, aunque el contacto tenga `locked_screen_output: block`) o bloquea un contacto en silencio (`Bloquear`: persistente e invisible para ambos por DP-015) | E, T | Spec §5 exige bloquear desde la notificación y ADR-0014 prevé `Escuchar`, pero ninguno fija si hace falta desbloquear. Decisión del propietario: `setAuthenticationRequired(true)` (API 31+) y comprobación de `KeyguardManager` en el receptor (API 29–30), al menos para `Bloquear`. **Aplicado provisionalmente el 2026-10-15 (`e7f319c`, DP-017):** `Bloquear` exige desbloquear (API 31+) y se ignora con el keyguard puesto (API 29–30); `Escuchar` y `No molestar` siguen sin desbloquear, como prevé ADR-0014. **Confirmado por el propietario el 2026-10-19 (DP-017, errata de ADR-0014):** `Bloquear` exige desbloquear, `No molestar` no. `Escuchar` sin desbloquear queda como coste aceptado (AS-024) | Mitigado |
| T-43 | Desbloquear el teléfono por cualquier motivo reproduce en vivo una transmisión `notify_only` de un contacto con `live_voice: ask_or_block` (la política por defecto, «Te pregunta antes de que suene»), también con la app en segundo plano, y el aviso con sus botones desaparece (extiende T-17) | — | ADR-0014 punto 4 lo prescribe sin distinguir `live_voice`. Decisión del propietario: al desbloquear, unirse solo con `live_voice: allow` y, con `ask_or_block`, mostrar la solicitud; mientras suena con la app oculta, conservar un aviso con `No molestar` y `Bloquear` (spec §5). **Aplicado provisionalmente el 2026-10-15 (`e7f319c`, DP-018):** al desbloquear solo se une con `live_voice: allow`; con `ask_or_block` hace falta `Escuchar`; mientras suena con la app oculta queda el aviso «Escuchando a…» con `No molestar` y `Bloquear`. Verificado en el HONOR con un contacto `allow`. **Confirmado por el propietario el 2026-10-19 (DP-018, errata de ADR-0014).** Escuchar siempre a un contacto, también con la pantalla bloqueada, exige su consentimiento explícito al emparejar o desde Ajustes (F2.1) | Mitigado |

## 4. Controles por área

- **Criptografía:** solo bibliotecas auditadas; ninguna primitiva propia; patrones estándar; vectores de prueba
  oficiales; nonces nunca reutilizados; claves de sesión efímeras (ADR-0006). Las primitivas con contador explícito
  (`aeadSeal`, `aeadOpen`, `hkdf`) y los ganchos de test solo se usan dentro de `lib/core/crypto` (guardrail 7 de
  `tool/check.sh`); claves y contadores nunca se escriben a disco (guardrail 3).
- **Almacenamiento:** clasificación de `architecture.md` §8; documentos en `noBackupFilesDir` envueltos con AES-256-GCM del
  Keystore y el nombre del documento como dato asociado; escritura atómica (ADR-0016).
- **Comunicaciones:** E2E sobre cualquier transporte; en LAN no se usa TLS (AS-010); hacia Internet (F3) TLS 1.3
  además de E2E; nunca HTTP en claro (`usesCleartextTraffic="false"` cuando exista código HTTP; los sockets locales no dependen
  de ese ajuste y siempre van cifrados por E2E).
- **Plataforma:** `FLAG_SECURE` cubre todo el flujo de emparejamiento y el QR deja de funcionar al ocultar la app
  (F1.3); sin prueba automática de `FLAG_SECURE` (solo manual y la del ViewModel).
- **Versionado:** no hay respuesta de versión sin autenticar; la incompatibilidad solo se comunica por un canal
  autenticado o por el QR (`docs/protocol/v1.md` §13, T-24).
- **Validación de entradas:** `design.md` §14.
- **Autenticación/autorización:** `architecture.md` §10.
- **Logging seguro:** `architecture.md` §12; prohibido registrar audio, claves, nonces, payloads, QR, claves
  públicas completas, nombres de contacto o IPs en release.
- **Plataforma Android:** `allowBackup=false`, reglas de extracción vacías, componentes no exportados,
  `PendingIntent` inmutables, sin `WebView`, sin portapapeles para claves (salvo acción explícita del usuario),
  `FLAG_SECURE` en la pantalla que muestra el QR de emparejamiento (evita capturas y la vista de recientes).

## 5. Permisos del sistema

Cada permiso se añade al manifest **solo** en la fase que lo necesita y con su fila aquí. Se solicita en
contexto, explicando el beneficio (spec §12).

| Permiso | Para qué | Fase | Cuándo se pide |
|---|---|---|---|
| `INTERNET` | Sockets locales (Android lo exige también para LAN); el emparejamiento ya abre TCP | F1.3 | Instalación (normal) |
| `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE` | Detectar red local y transporte | F1.5 | Instalación (normal) |
| `CHANGE_WIFI_MULTICAST_STATE` | `MulticastLock` para mDNS/NSD, solo si F0.4 demuestra que hace falta en API 29–32 (en API ≥ 33 lo toma `NsdService`; ADR-0007) | F1.5, condicional | Instalación (normal) |
| `RECORD_AUDIO` | Hablar | F1.7 | Primer PTT |
| `CAMERA` | Escanear QR con `flutter_zxing` (ADR-0011) | F1.3 | Al abrir el escáner |
| `POST_NOTIFICATIONS` (API 33+) | Notificación persistente y acciones | F1.8 | Al activar `AVAILABLE` en segundo plano |
| `FOREGROUND_SERVICE` + tipo(s) (`MEDIA_PLAYBACK`, `MICROPHONE`) | Recibir con pantalla bloqueada | F1.8 | Instalación; tipos según F0.4 |
| `WAKE_LOCK` | Mantener CPU durante una sesión activa | F1.8 (si F0.4 lo exige) | Instalación |
| `BLUETOOTH_CONNECT` (API 31+) | Ruta de audio Bluetooth | F2.2 | Al elegir salida BT |
| `NEARBY_WIFI_DEVICES` (API 33+) / ubicación (API < 33) | Wi-Fi Direct / Aware | F3 | Al activar ese transporte |
| `ACCESS_LOCAL_NETWORK` (Android 17, `targetSdk` 37+) | Todo tráfico LAN (TCP/UDP, mDNS); NearTalk necesita conexiones entrantes, por lo que el selector del sistema no basta (R-017) | Al subir `targetSdk` a 37 | Al pasar a `AVAILABLE` o al emparejar por primera vez |

Prohibidos: contactos del teléfono, ubicación para LAN, almacenamiento externo, `READ_PHONE_STATE` (el estado de
llamada se obtiene vía foco de audio), cualquier permiso de publicidad.

Permisos que traen `camera`, `camera_android_camerax`, `media3` e `image_picker` y que el manifest elimina con
`tools:node="remove"` (F1.3): `RECORD_AUDIO` (hasta F1.7), `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE`,
`ACCESS_NETWORK_STATE`, el `FileProvider` y el servicio de Play services de `image_picker`. `android.hardware.camera.any`
queda como no obligatoria (`required="false"`). El manifest fusionado de F1.3 solo declara `INTERNET`, `CAMERA` y el
permiso interno de AndroidX; sus únicos componentes exportados son `MainActivity` y el `ProfileInstallReceiver` de
AndroidX, protegido por `android.permission.DUMP`.

## 6. OWASP Mobile Top 10 (2024) / MASVS

| Riesgo OWASP | Aplicación en NearTalk | Control |
|---|---|---|
| M1 Uso inadecuado de credenciales | No hay credenciales de servicio; claves de identidad | Keystore, sin secretos en código (`SECURITY.md`) |
| M2 Supply chain | Paquetes pub, Gradle, binarios nativos | `RULES.md` §6, lockfile, revisión, Dependabot |
| M3 Autenticación/autorización inseguras | Emparejamiento y política | ADR-0006, `architecture.md` §10 |
| M4 Validación de entrada/salida | Wire format, QR, nombres | `design.md` §14, tests con entradas malformadas |
| M5 Comunicación insegura | LAN hostil | E2E obligatorio antes de audio |
| M6 Controles de privacidad | Voz, presencia, grafo social | INV-001/002, OQ-004, sin telemetría |
| M7 Protección binaria | App FOSS: la ofuscación no es control de seguridad | No se depende del secreto del código |
| M8 Configuración insegura | Manifest, backups, componentes exportados | §4 (plataforma), revisión del manifest fusionado |
| M9 Almacenamiento inseguro | Claves y contactos | ADR-0005, almacenamiento cifrado |
| M10 Criptografía insuficiente | Protocolo propio sobre primitivas | ADR-0006, revisión externa antes de v1.0 |

Categorías MASVS v2 cubiertas: STORAGE, CRYPTO, AUTH, NETWORK, PLATFORM, CODE, PRIVACY. RESILIENCE no es objetivo (app FOSS).

## 7. Revisión y actualización de dependencias

- Antes de añadir: checklist de `RULES.md` §6 (incluye licencia y si arrastra servicios de Google).
- Semanal (Dependabot cuando exista remoto) o al inicio de cada fase: `flutter pub outdated`; actualizar
  parches enseguida, menores por fase, mayores con PR propio y pruebas completas.
- Avisos de seguridad (GitHub Advisories, OSV) se atienden en ≤ 7 días si afectan a código alcanzable.

## 8. Pendientes de seguridad

OQ-005/006 (canal público), OQ-009 (notificaciones), medición del coste de los handshakes con 50 contactos y
calibración de los presupuestos, incluido el de mensajes 1 por IP desconocida (F1.6, C2, T-23, T-37), reproducción de
`control.json` (hecha en F1.3 para los mensajes; falta el uso en canales de sesión, F1.6), aviso de nombre repetido y
errata de caracteres invisibles (T-11), mensajes de `StorageFailure` para un esquema más nuevo y reintentos del
Keystore (T-34), despertar por TCP (R-020), una prueba automática de los permisos del manifest fusionado y revisión
externa del protocolo antes de v1.0. De la revisión del 2026-10-15 (rama de cierre del MVP 1): el nombre en la
notificación con la pantalla bloqueada y el ajuste por defecto (T-18), canales sin primer `CONTROL` que reciben
`STATUS` y no caducan (T-41, mitigado el 2026-10-19), botones de la notificación con la pantalla bloqueada y desbloqueo con
`ask_or_block` (T-42, T-43, confirmados el 2026-10-19), desviaciones de las sondas (T-30, en parte corregidas el 2026-10-19) y latencia de `TX_ACCEPT`
en `notify_only` (T-25). De la revisión del 2026-10-19 (TD-023/TD-024): medir el coste del bucle KK (T-19, TD-006); acotar cada intento a los 3 s
(T-30). De la revisión de TD-025/TD-026 (2026-10-19): releer el dispositivo en `acceptIncoming` y valorar un
aviso de «llamada en curso» en la UI (T-17).
