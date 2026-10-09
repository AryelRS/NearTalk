# Versionado y releases

## 1. Estrategia de versionado

[Semantic Versioning 2.0.0](https://semver.org/lang/es/) para la app.

| Rango | Significado |
|---|---|
| `0.0.x` | Fase 0: base y spikes. No distribuible. |
| `0.1.x` | MVP local P0 (cierre de F1, criterios P0 de spec §17). |
| `0.2.x` | Control social seguro P1 (cierre de F2). |
| `0.y.z` | Antes de 1.0, un MINOR puede romper compatibilidad (documentado como BREAKING). |
| `1.0.0` | Protocolo v1 estable + revisión externa de seguridad. |

- PATCH: correcciones compatibles. MINOR: hito de fase o funcionalidad. MAJOR (≥ 1.0): cambio incompatible.

## 2. Números de versión independientes

| Número | Dónde | Regla |
|---|---|---|
| Versión de app | `pubspec.yaml` `version: X.Y.Z+N` | SemVer + `N` = `versionCode` Android, entero que **siempre** crece |
| Versión de protocolo | Constante en `core/protocol` | Entero; sube en cambios incompatibles del wire format |
| Versión de esquema local | `schemaVersion` en datos persistidos | Entero; sube con cada migración |
| Versión de la spec | Front matter de `NearTalk_Project_Spec.md` | La gestiona el propietario del producto |

## 3. CHANGELOG

Formato [Keep a Changelog 1.1.0](https://keepachangelog.com/es-ES/1.1.0/), en español:

- Sección `[Unreleased]` siempre arriba; cada PR añade su línea.
- Grupos: `Added`, `Changed`, `Deprecated`, `Removed`, `Fixed`, `Security`, y además `Protocol` y `Data` para
  cambios de wire format y esquema local.
- Cambios incompatibles con prefijo **`BREAKING:`** y descripción de impacto y migración.
- Al publicar: `[Unreleased]` → `[X.Y.Z] - AAAA-MM-DD`.

## 4. Proceso de release

1. Rama `release/vX.Y.Z` desde `main` (o directamente en `main` mientras no haya remoto).
2. Checklist de validación:
   - [ ] `tool/check.sh` verde.
   - [ ] Criterios de aceptación de la fase cumplidos (`ROADMAP.md`).
   - [ ] Procedimiento de dos dispositivos completo (`docs/testing.md` §7).
   - [ ] Inspección de persistencia y logcat sin datos de audio (ADR-0005).
   - [ ] Presupuesto de rendimiento medido (`docs/performance-budget.md`).
   - [ ] Revisión del agente `security-reviewer` sin hallazgos altos abiertos.
   - [ ] Manifest fusionado revisado (permisos, componentes exportados).
   - [ ] `CHANGELOG.md` y `PROJECT_STATUS.md` actualizados; versión incrementada en `pubspec.yaml`.
   - [ ] `applicationId` definitivo y `neartalk.applicationIdProvisional=false` (DP-002; obligatorio para publicar).
3. Build: `flutter build apk --release --split-per-abi` (GitHub Releases/F-Droid) y `flutter build appbundle --release` (Google Play), ADR-0012.
4. Firma con clave de release **fuera del repo** (ADR-0012): `android/key.properties` (`storeFile`,
   `storePassword`, `keyAlias`, `keyPassword`; ignorado por git) o variables `NEARTALK_KEYSTORE_PATH`,
   `NEARTALK_KEYSTORE_PASSWORD`, `NEARTALK_KEY_ALIAS`, `NEARTALK_KEY_PASSWORD`. Copia de seguridad cifrada del
   keystore fuera de la máquina. Sin clave, `release` se firma con la clave debug y **no es publicable**.
   Gradle rechaza un release con clave mientras `neartalk.applicationIdProvisional=true` (DP-002).
5. Tag anotado `vX.Y.Z` (firmado con GPG/SSH si está configurado) sobre el commit de release.
6. Publicar artefactos por canal (ADR-0012: GitHub Releases → F-Droid → Google Play) con sumas SHA-256.
7. Push de rama/tag **solo con autorización explícita del propietario**.

## 5. Compatibilidad y cambios incompatibles

- **Protocolo:** cada mensaje lleva versión (NFR-004). Antes de 1.0 solo se garantiza la versión actual; los pares
  con versión distinta ven un error explícito ("Actualiza NearTalk en ambos teléfonos") al escanear el QR o, entre
  contactos, por `VERSIONS` dentro del canal autenticado; nunca por una respuesta sin autenticar (NFR-006, AS-021). Desde 1.0: la
  app acepta su versión mayor y la anterior durante al menos un MINOR.
- **Datos locales:** migraciones hacia delante, siempre (§6).
- **UI/ajustes:** cambiar el significado de un ajuste es BREAKING y requiere migración del valor.

## 6. Migraciones

- Funciones puras `vN → vN+1` con test por versión; se ejecutan en orden al arrancar.
- Escritura atómica; si la migración falla, no se sobrescriben los datos originales y se muestra un error recuperable.
- Nunca se migra ni se crea contenido de audio (no existe).

## 7. Rollback

- Android no permite instalar un `versionCode` menor sobre uno mayor sin desinstalar (perdería identidad y contactos).
- Rollback = publicar un PATCH nuevo (versionCode mayor) que revierte el cambio.
- Por eso las migraciones de datos de un MINOR deben ser legibles por el código del MINOR anterior cuando sea
  razonable, o el release lo documenta como BREAKING con instrucción de re-emparejar.
- Rollback de código: `git revert` del merge; nunca reescribir historia publicada.

## 8. Tags y ramas

Tags `vX.Y.Z` anotados. Estrategia de ramas en `RULES.md` §10.
