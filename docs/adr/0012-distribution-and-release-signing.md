# ADR-0012: Distribución multicanal, identidad de la app y firma de releases

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto (DP-001, DP-002, DP-013)
- **Relacionado:** NFR-005, ADR-0011, ADR-0013, `docs/release.md`, TD-001, TD-002, R-003, R-017

## Contexto

NearTalk se distribuirá por **GitHub Releases → F-Droid → Google Play**, en ese orden de prioridad. Cada canal
impone requisitos de firma, dependencias y políticas. El nombre del producto es definitivo (**NearTalk**), pero el
`applicationId` aún no: no controlamos ningún dominio y un ID publicado es inmutable.

## Decisión

### Identidad

- Nombre visible del producto: **NearTalk** (definitivo, DP-001). Nombre técnico de repositorio/paquete: `neartalk`.
- `applicationId` centralizado en `android/gradle.properties` (`neartalk.applicationId`) junto con la marca
  `neartalk.applicationIdProvisional`. Hoy: `org.neartalk.neartalk`, **provisional, solo para desarrollo** (DP-002).
- No se inventa ni asume un dominio. Cuando exista un namespace verificablemente controlado (dominio propio u
  organización estable de GitHub), se adopta su dominio inverso, se pone la marca a `false` y el ID queda
  **inmutable** desde la primera publicación.
- El `namespace` de Android (paquete del código Kotlin, `org.neartalk.neartalk`) es interno y no forma parte de la
  identidad publicada; Android permite que difiera del `applicationId`, así que no hace falta moverlo.
- **Guardia de publicación:** Gradle falla si se construye un release firmado con la clave de release mientras el ID
  sea provisional. Resolver DP-002 es bloqueo obligatorio de F1.9.

### Firma

- La clave de release **nunca** está en el repositorio. Origen: `android/key.properties` (ignorado por git) o
  variables de entorno `NEARTALK_KEYSTORE_PATH`, `NEARTALK_KEYSTORE_PASSWORD`, `NEARTALK_KEY_ALIAS`,
  `NEARTALK_KEY_PASSWORD` (para CI, desde secretos cifrados del proveedor).
- Sin clave de release, los builds `release` se firman con la clave debug: válidos para perfilar en dispositivos,
  **nunca** publicables.
- La misma clave de release para GitHub Releases y F-Droid (si F-Droid publica nuestra firma vía builds
  reproducibles), para que los usuarios puedan cambiar de canal sin reinstalar. Google Play usa Play App Signing
  con su propia clave de app: las instalaciones de Play no se actualizan desde los otros canales y viceversa. Se
  documentará a los usuarios.

### Canales

| Canal | Requisitos principales | Cuándo |
|---|---|---|
| GitHub Releases | APK por ABI firmados + sumas SHA-256 + notas desde `CHANGELOG.md`; tag `vX.Y.Z` | Primera publicación (v0.1.0) |
| F-Droid | Solo dependencias FOSS (sin GMS/ML Kit/Firebase); compilación desde fuente con Flutter fijado; metadatos en `fastlane/metadata/android/<locale>/`; sin bloque de metadatos de dependencias cifrado por Google (`dependenciesInfo` desactivado); builds reproducibles cuando sea razonable | Tras v0.1.0 |
| Google Play | AAB, Play App Signing, declaraciones de servicio foreground y permisos, formulario Data Safety (NearTalk no recopila datos), requisito de `targetSdk` vigente (implica `ACCESS_LOCAL_NETWORK` en API 37, R-017) | Cuando firma, políticas y proceso estén resueltos |

### Reproducibilidad

Versión de Flutter fijada (CI y `pubspec.yaml`), `pubspec.lock` y wrapper de Gradle versionados, sin marcas de
tiempo ni datos de la máquina en el build, `dependenciesInfo` desactivado. Se verifica comparando dos builds
limpios en F1.9.

## Consecuencias

- `android/app/build.gradle.kts` lee identidad y firma de fuera del código fuente y aplica la guardia.
- TD-001 (release firmado con clave debug) queda resuelto en cuanto exista una clave fuera del repo.
- TD-002 se mantiene hasta resolver DP-002 (bloqueo de F1.9).
- El pipeline de release (workflow de GitHub por tag) se implementa en F1.9 siguiendo este ADR.

## Validación

**Planificación revisada por el propietario, 2026-10-20:** DP-002 (identidad definitiva y firma) se pospone
hasta el final del proyecto. Se permite continuar F2/F3 con builds internos de desarrollo. La guardia de Gradle,
el carácter no distribuible del ID provisional y la obligación de resolver DP-002 antes de publicar permanecen.

- `flutter build apk --release` sin clave: compila (firma debug).
- Con clave de release e ID provisional: el build falla con un mensaje que cita DP-002.
- Con clave de release e ID marcado como definitivo: compila y `apksigner verify --print-certs` muestra la clave de release.
