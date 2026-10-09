# ADR-0016: Almacén local de documentos cifrados con el Android Keystore

- **Estado:** Proposed (pendiente de la validación en dispositivo y de la revisión de `security-reviewer`, F1.2)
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
- **Código:** `KeystoreChannel.kt` (cifrado en una cola de tareas en segundo plano), `lib/core/platform/keystore.dart`
  (puerto con una implementación en memoria para los tests), `lib/core/storage/secure_store.dart` e
  `lib/core/identity/identity.dart`. En memoria, la privada vive en `sodium_malloc` (ADR-0006 M-06).

## Consecuencias

- Sin dependencias nuevas. Cada lectura o escritura cuesta una llamada al Keystore (milisegundos), aceptable para
  documentos que cambian pocas veces.
- Reescribir un documento entero en cada cambio es O(tamaño); con decenas de contactos es despreciable. Si la escala
  crece (F2–F3), se revisa con este ADR.
- **Riesgo residual (T-20):** el texto en claro pasa brevemente por el heap de Kotlin y de Dart; se borra en cuanto se
  usa, sin garantía frente a copias del recolector.
- Si el fabricante invalida la clave del Keystore (cambios del bloqueo de pantalla en algunos dispositivos), la
  identidad y los contactos quedan ilegibles: la app debe ofrecer empezar de cero (F1.3).

## Validación

- [x] Tests unitarios con el Keystore en memoria: ida y vuelta, archivos cambiados de nombre o manipulados, Keystore
  roto, nombres que salen del directorio, identidad creada una vez y recargada, primera escritura fallida.
- [ ] Prueba de integración en dispositivo (`integration_test/identity_test.dart`) con el Keystore real.
- [ ] `bmgr` confirma que la app no participa en copias de seguridad.
- [ ] Revisión de `security-reviewer`.
