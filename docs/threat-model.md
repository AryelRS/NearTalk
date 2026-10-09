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
| T-07 | Suplantación en emparejamiento (QR fotografiado, MITM) | S | `pairing_nonce` de un solo uso como PSK de IKpsk1, expiración obligatoria, SAS ≥ 48 bits comparado entre pantallas (ADR-0006 C3–C4). Quien fotografía el QR tiene lo mismo que el invitado legítimo: la comparación humana del SAS es la última defensa (T-21) | Diseño |
| T-08 | Fuga de audio o claves por logs, crash dumps, cachés, backups | I | ADR-0005, logging sanitizado, `allowBackup=false`, sin SDKs de crash | Parcial (F0.0) |
| T-09 | Otra app invoca componentes de NearTalk (intents, servicio, acciones de notificación) | E | Componentes `exported=false` salvo launcher; `PendingIntent.FLAG_IMMUTABLE`; acciones de notificación sin parámetros controlables desde fuera | Diseño |
| T-10 | Parser de red o QR explotado con entradas malformadas | T, DoS | Parsers estrictos con límites; tests con entradas aleatorias; código nativo mínimo | Diseño |
| T-11 | Suplantación de nombre visible (homógrafos, overrides bidi) | S | Alias local; saneado de `display_name` (OQ-010); huella visible | Abierto |
| T-12 | Escucha maliciosa en canal público | I | Advertencia obligatoria, banda persistente, sin promesa de confidencialidad (INV-009) | Diseño |
| T-13 | Saturación o suplantación en canal público | DoS, S | Límite de duración, backoff, sin identidad atribuida (OQ-005/006) | Abierto |
| T-14 | Relay curioso (F3) | I | E2E; relay solo ve metadatos mínimos | Futuro |
| T-15 | Consumo de datos móviles sin permiso | — | Consentimiento independiente, desactivado por defecto (DP-011) | Diseño |
| T-16 | Dependencia comprometida (supply chain) | T | Política de dependencias, `pubspec.lock` versionado, revisión de cambios, Dependabot. `sodium` 4.0.4 y `ffi` 2.2.0 a versión exacta; SHA-256 del código fuente de libsodium verificado por `tool/check.sh` (firma minisign comprobada el 2026-10-09); sin avisos OSV para las versiones fijadas (2026-10-09) | Mitigado en F1.2; falta aplicar la verificación en el job de release (F1.9) |
| T-17 | Interrupción en situación sensible (sonar en mal momento) | — | DND sin bypass, respeto a DND del sistema y llamadas, control de pantalla bloqueada | Diseño |
| T-18 | Notificación en pantalla bloqueada revela con quién hablas | I | `VISIBILITY_PRIVATE` + versión pública genérica (OQ-009) | Abierto |
| T-19 | Inundación o repetición del mensaje 1 del handshake (CPU, batería, acciones repetibles) | DoS, T | Límite de tasa por origen y global antes de cualquier DH; carga del mensaje 1 no confiable; ninguna acción visible hasta el primer paquete de transporte válido (ADR-0006 C2); los límites no deben convertirse en DoS: presupuestos separados para IP conocidas y desconocidas (T-23) | Diseño |
| T-20 | Material de claves residual en el heap de Dart tras la sesión | I | Riesgo residual aceptado ante un sistema comprometido (spec §7); `SecretKey` en `sodium_malloc` para la identidad y los secretos de handshake y de sesión (`lib/core/crypto/sodium.dart`, F1.2); `test/core/crypto/heap_test.dart` comprueba en Linux que ninguna clave de sesión queda en el heap de Dart. Quedan copias que no se pueden borrar con garantía: el texto en claro del almacén local en el códec del canal de plataforma (Kotlin y Dart) y la copia temporal al crear la identidad (ADR-0016) | Aceptado |
| T-21 | Atacante con la foto del QR que intenta igualar el SAS en un ataque de intermediario | S | SAS ≥ 48 bits derivado con HKDF, QR de un solo uso con expiración corta, comparación obligatoria entre pantallas físicas (ADR-0006 C4) | Diseño |
| T-22 | Mensaje 1 de KK capturado y repetido: corta canales, envenena la dirección cacheada o revela si alguien sigue siendo contacto (extiende T-19) | T, DoS | Efectos solo tras el primer `CONTROL` válido del iniciador; memoria de las últimas 256 `e` que coincidieron con un contacto; el límite de canales por contacto se cuenta en el primer `CONTROL`, así que una repetición no gasta el turno (`docs/protocol/v1.md` §7.2) | Diseño |
| T-23 | Agotar los presupuestos de handshake o las conexiones a medio abrir desde la LAN (DoS de recepción y emparejamiento) | DoS | Presupuestos separados para IP conocidas y desconocidas; 2 conexiones a medio abrir por IP con expulsión; solo cuentan los mensajes 1 de emparejamiento que verifican la PSK (§4.3, §11). Residual: con un QR activo, un atacante con ≥ 20 IP en la LAN agota el presupuesto de IP desconocidas e impide el emparejamiento (se genera otro QR); un contacto que cambió de IP compite en ese presupuesto | Aceptado en parte |
| T-24 | Respuesta de versión sin autenticar usada para bloquear contactos o empujar a instalar un APK falso | DoS, S | No existe: versión desconocida → silencio; la incompatibilidad solo se comunica por canal autenticado o por el QR (§13) | Diseño |
| T-25 | Inferir el bloqueo o la política del receptor por el comportamiento del protocolo (OQ-003) | I | DP-015: el bloqueado completa el handshake y siempre ve `unavailable`; residual: la espera de `ask` frente a un rechazo inmediato | Diseño |
| T-26 | Tamaño y cadencia de la voz cifrada revelan idioma o frases (VBR, DTX) | I | DP-016: CBR con relleno a tamaño fijo, sin huecos ni DTX en 1:1 (§6.3) | Diseño |
| T-27 | Contacto abusivo mediante solicitudes de transmisión o Zumbidos en bucle (extiende T-04) | DoS, acoso | Cuotas por identidad en el receptor, evaluadas en cada mensaje: solicitudes que reclaman atención (`AskReceiver`, `NotifyOnly`; AS-020) y Zumbidos (spec §8) (§8.2, §11) | Diseño |
| T-28 | Entrada hostil de un contacto autenticado (paquetes Opus manipulados, `frame_seq` absurdos, inundación UDP) o de un tercero que inyecta datagramas con el `rx_index` que ve en claro para cortar la transmisión | T, DoS | Validación antes de decodificar, tamaño fijo, 150 datagramas/s autenticados; solo los datagramas autenticados cuentan como violaciones y pueden cortar la transmisión; los no autenticados se descartan sin contar (≤ 2000/s por `rx_index`); socket UDP solo durante una transmisión aceptada (§6.3) | Diseño |
| T-29 | QR manipulado o dirección cacheada que dirige conexiones fuera de la red local | T | Solo IP privadas o de enlace local en el QR; solo se conecta a subredes de interfaces propias (§4.2, §7.1) | Diseño |
| T-30 | Sondas de presencia: revelan a cada contacto que la app está abierta y a un observador el conjunto de contactos en línea; instancia NSD hostil en el barrido (extiende T-05) | I | Solo contactos visibles, escalonadas, 1 cada 30 s; 3 canales por contacto cada 10 s en el respondedor; barrido ≤ 16 instancias, 4 a la vez, primero las ya asociadas al contacto. Riesgo residual declarado | Aceptado en parte |
| T-31 | Foto del QR: adelantarse al invitado, bloquear o consumir el QR; `device_id` y nombre no ligados al SAS (extiende T-07, T-11, T-21) | S | Un canal por QR con detección y aviso; contactos indexados por clave pública; plazos por paso; comparar los 15 dígitos del SAS (§4) | Diseño |
| T-32 | Código con el UID de la app, o root con el dispositivo ya desbloqueado una vez, descifra el almacén local: la clave del Keystore no exige autenticación ni `setUnlockedDeviceRequired`, porque la app recibe con la pantalla bloqueada (extiende T-06) | I | La clave no es extraíble del Keystore, aunque sí utilizable; protegen el cifrado de archivos del sistema y el bloqueo de pantalla (ADR-0016) | Aceptado |
| T-33 | Restaurar una versión anterior válida de un documento local (p. ej., deshacer un bloqueo) | T | Ninguna: el dato asociado es el nombre, sin contador; requiere escribir en el almacenamiento privado de la app (fuera del modelo, spec §7). Revisar en F1.4 si el bloqueo necesita integridad propia | Aceptado |
| T-34 | Clave del Keystore perdida, invalidada por el fabricante o confundida con un fallo transitorio: identidad y contactos ilegibles, o la persona destruye su identidad por un fallo pasajero | DoS | `StorageFailure` sin regeneración; `unwrap` nunca crea la clave (F1.2); F1.3 distingue fallo permanente de transitorio antes de ofrecer empezar de cero, con confirmación | Abierto (F1.3) |
| T-35 | Otra app captura la voz reproducida con `AudioPlaybackCapture` (grabación de pantalla con el consentimiento de la persona), que Android permite por defecto desde la API 29 | I | `android:allowAudioPlaybackCapture="false"` en el manifest (encontrado en la validación de F1.2 con `dumpsys package`); en F1.7, comprobar que la ruta de media lo respeta | Mitigado (F1.2) |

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

OQ-005/006 (canal público), OQ-009 (notificaciones), OQ-010 (nombres), medición del coste de los handshakes con 50
contactos y calibración de los presupuestos (F1.6, C2), reproducción de `control.json`, `qr.json` y `prologue.json`
(F1.3/F1.6, con funciones de prólogo propias), distinción de fallos del Keystore (T-34, F1.3), despertar por TCP
(R-020) y revisión externa del protocolo antes de v1.0.
