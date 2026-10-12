# ADR-0016: Almacén local de documentos cifrados con el Android Keystore

- **Estado:** Accepted (2026-10-09), tras la revisión de `security-reviewer`
  ([informe](../reviews/2026-10-09-seguridad-f1.2.md)) y la validación en el Redmi Note 9S
- **Fecha:** 2026-10-09
- **Decisores:** arquitectura (F1.2)
- **Relacionado:** spec §11, §14, AS-005, AS-016, INC-007, ADR-0005, ADR-0006, `architecture.md` §8, T-20

## Contexto

F1.2 debe guardar la identidad (clave privada X25519 y `device_id`) y preparar el almacén de contactos y ajustes con
`schemaVersion` y escritura atómica. El Android Keystore no admite X25519 en todas las versiones (INC-007), así que la
privada se guarda envuelta por una clave no exportable del Keystore (AS-005). La escala es pequeña: decenas de
contactos (AS-016). Nada de esto puede aparecer en copias de seguridad (ADR-0005).

## Opciones

| Opción | Pros | Contras |
|---|---|---|
| **Un archivo por documento, envuelto con AES-256-GCM por el Keystore** | Sin dependencias; una sola clave del Keystore para todo; reescritura atómica trivial; documentos pequeños | Cada lectura y escritura cruza el canal de plataforma; se reescribe el documento entero |
| Clave de datos aleatoria envuelta por el Keystore y cifrado en Dart con libsodium | Una sola llamada al Keystore por arranque | Más código y una clave de datos viva en memoria todo el proceso |
| `sqflite`/`drift` con SQLCipher | Consultas y escrituras parciales | Biblioteca nativa grande y gestión de la clave igualmente propia; sobra para decenas de filas |
| `EncryptedSharedPreferences` (androidx `security-crypto`) | Cifrado incluido | Biblioteca obsoleta; valores como texto en Kotlin |
| `shared_preferences` o archivos en claro | Simple | Sin cifrado: prohibido por spec §14 |

## Decisión

- **Un documento = un archivo** `<nombre>.bin` en `getNoBackupFilesDir()`, que Android excluye de las copias además
  de `allowBackup="false"` y `data_extraction_rules.xml`.
- **Contenido:** `iv (12) || AES-256-GCM(documento) || etiqueta (16)` con una clave AES-256 **no exportable** del
  Android Keystore (`neartalk_store_v1`). El **nombre del documento es el dato asociado**: un archivo copiado sobre
  otro documento no se descifra.
- **Clave del Keystore:** sin autenticación de usuario ni `setUnlockedDeviceRequired`, porque NearTalk recibe con la
  pantalla bloqueada; no exige StrongBox (no todos los dispositivos lo tienen).
- **Escritura atómica:** se escribe `<nombre>.bin.tmp` con `flush` y se renombra; tras un cierre abrupto queda la
  versión anterior o la nueva, nunca una mezcla.
- **Formato:** cada documento empieza por su `schemaVersion`. La identidad es binaria
  (`schemaVersion u8 || privada [32] || device_id [16]`), para que la clave privada no pase por cadenas inmutables de
  Dart; los documentos de contactos y ajustes (F1.3 en adelante) serán JSON con `schemaVersion`.
- **Fallos:** un documento que no se descifra (clave del Keystore perdida, archivo dañado o cambiado) se devuelve
  como `StorageFailure`, nunca se sustituye en silencio. Una identidad ilegible no se regenera sola: los contactos
  confían en su clave.
- **Fallos permanentes y transitorios (F1.3, T-34):** el canal responde `key_lost` (clave ausente o invalidada),
  `tampered` (el documento no autentica) o `unavailable`. `StorageFailure.permanent` es verdadero solo para los dos
  primeros y para documentos con formato o esquema inesperado; solo entonces la pantalla de recuperación ofrece
  «Empezar de cero», con confirmación. `Keystore.reset` borra la clave y `SecureStore.clear` los documentos
  (`AppDependencies.startOver`). Un fallo transitorio solo ofrece reintentar.
- **Puente escrito a mano:** `KeystoreChannel.kt` es un `MethodChannel` con cuatro métodos (`storageDir`, `wrap`,
  `unwrap`, `reset`), no un puente de Pigeon (ADR-0002). Para cuatro métodos con bytes y cadenas, Pigeon añadiría una
  dependencia y código generado sin ganar nada; se migra si el puente crece.
- **Código:** `KeystoreChannel.kt` (cifrado en una cola de tareas en segundo plano), `lib/core/platform/keystore.dart`
  (puerto con una implementación en memoria para los tests), `lib/core/storage/secure_store.dart` e
  `lib/core/identity/identity.dart`. En memoria, la privada vive en `sodium_malloc` (ADR-0006 M-06).

## Consecuencias

- Sin dependencias nuevas. Cada lectura o escritura cuesta una llamada al Keystore (milisegundos), aceptable para
  documentos que cambian pocas veces.
- Reescribir un documento entero en cada cambio es O(tamaño); con decenas de contactos es despreciable. Si la escala
  crece (F2–F3), se revisa con este ADR.
- **Riesgo residual (T-20):** el texto en claro pasa por el heap de Kotlin y de Dart. Las copias propias se borran en
  cuanto se usan, pero el códec del canal de plataforma guarda las suyas (`ByteBuffer` nativo y vista inmodificable en
  Dart) hasta que el recolector las libera, y no se pueden borrar. Por eso el puerto Dart copia la respuesta: el
  llamador recibe un búfer propio que sí puede borrar (lo encontró la prueba en dispositivo).
- **Una lectura nunca crea la clave del Keystore** (revisión de seguridad F12-M2): si falta, la lectura falla. Solo
  una escritura la genera, y solo si el alias no existe, para que un fallo transitorio no la sustituya (T-34).
- **Las escrituras de un mismo documento se serializan** en `SecureStore` (F12-M3), así que nunca comparten el
  archivo temporal.
- **Otros riesgos aceptados:** código con el UID de la app puede usar la clave (T-32) y restaurar una versión antigua
  de un documento (T-33).
- Si el fabricante invalida la clave del Keystore (cambios del bloqueo de pantalla en algunos dispositivos), la
  identidad y los contactos quedan ilegibles: la app ofrece empezar de cero, con confirmación (F1.3). Residuos
  registrados en TD-011.

## Validación

- [x] Tests unitarios con el Keystore en memoria: ida y vuelta, archivos cambiados de nombre o manipulados, Keystore
  roto, nombres que salen del directorio, identidad creada una vez y recargada, primera escritura fallida.
- [x] Prueba de integración en el Redmi Note 9S (Android 12, MIUI) con el Keystore real
  (`integration_test/identity_test.dart`).
  - La primera ejecución encontró que el canal devuelve una vista inmodificable, que no se podía borrar; corregido.
  - Reinicio real del proceso (`force-stop` y reinstalación conservando los datos): la identidad es la misma.
  - El documento ocupa 77 bytes (12 de IV, 49 de identidad, 16 de etiqueta), con modo `-rw-------`.
  - Sin texto legible en el documento y sin archivos en `files/`, `cache/` ni `shared_prefs/`.
- [x] `bmgr backupnow` responde "Backup is not allowed"; `dumpsys package` no muestra `ALLOW_BACKUP`.
- [x] Revisión de `security-reviewer`: sin críticos ni altos; medios y bajos corregidos (F12-M1…M3, B1…B7).
