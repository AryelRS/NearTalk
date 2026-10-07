# Estado del proyecto

> Se actualiza al cerrar cada sesión significativa (protocolo en `AGENTS.md` §4, skill `/handoff`).
> La entrada más reciente del registro va arriba.

## Estado actual

| Campo | Valor |
|---|---|
| Última actualización | 2026-10-07 |
| Fase activa | **F0.2 / F0.5** (implementadas; faltan mediciones en dispositivos y revisión de seguridad) · F1.1 🟡 y núcleo de F1.4 hechos |
| Versión | 0.0.1+1 (no distribuible; `applicationId` provisional, DP-002) |
| Salud | `tool/check.sh` ✅ (49 tests) · `flutter build apk --debug` ✅ · spikes: `spikes/lan` 3/3, `spikes/crypto` 13/13 |
| Siguiente tarea recomendada | 1) Vincular los dispositivos con esta máquina (`adb pair`, `docs/testing.md` §7.2), registrar modelos y ejecutar `spikes/lan/run.sh` → resultados en ADR-0007. 2) Revisión `security-reviewer` de `spikes/crypto` + medición en el dispositivo de referencia → aceptar ADR-0006 y desbloquear F1.2. 3) Revisión visual de F1.1 en teléfono pequeño, tablet y TalkBack. 4) F0.3 (audio) tras F0.2. |
| Bloqueos | Los dispositivos se anuncian por mDNS pero `adb connect` falla: falta `adb pair` con esta máquina (acción de la persona usuaria). |

## Resumen por fase

| Fase | Estado |
|---|---|
| F0.0 Base del repositorio | ✅ Completada (2026-10-06) |
| F0.1 Decisiones de producto | ✅ Completada (2026-10-06): DP-001…DP-013 aprobadas; ADR-0010…0015 |
| F0.2 Spike LAN | 🟡 Spike listo y verificado en host; faltan ejecuciones en el laboratorio |
| F0.3 Spike audio | ⬜ Pendiente (necesita dispositivos) |
| F0.4 Spike segundo plano | ⬜ Pendiente (depende de F0.3) |
| F0.5 Spike cripto | 🟡 Evaluación y prototipo verificados en host (5/5 vectores Noise); faltan medición en dispositivo y revisión de seguridad |
| F0.6 Protocolo v1 | ⬜ Pendiente (depende de F0.2–F0.5) |
| F1.x MVP P0 | 🟡 F1.1 implementada (falta revisión en dispositivos); F1.4: `decideVoice` hecho; F1.2/F1.3 esperan ADR-0006 |
| F2.x P1 / F3.x | ⬜ Pendiente |

## Decisiones

- **Tomadas:** ADR-0001…0005, ADR-0010…0015 (Accepted); actualizaciones aprobadas de ADR-0002 (DP-008) y ADR-0006
  (DP-006); DP-001…DP-013 aprobadas por el propietario (2026-10-06).
- **Pendientes:** ADR-0006 (cripto; recomendación lista), ADR-0007 (LAN; spike listo), ADR-0008/0009 (audio, F0.3);
  OQ-001…OQ-013 salvo OQ-007 (resuelta). Detalle en `docs/requirements.md`.

## Bugs conocidos

Ninguno en el producto. Herramientas: R-018 (build hook de `sodium` con espacios en la ruta; solución con `TMPDIR`).

## Deuda técnica

| ID | Descripción | Introducida | Resolver en |
|---|---|---|---|
| TD-001 | Release sin clave propia se firma con la clave debug. Mecanismo de firma externa ya implementado (ADR-0012); falta crear y custodiar la clave. | F0.0 | F1.9 |
| TD-002 | `applicationId` `org.neartalk.neartalk` provisional (DP-002); Gradle bloquea releases publicables. | F0.0 | F1.9 (bloqueo) |
| TD-003 | Acciones de GitHub en CI/Dependabot sin fijar por SHA ni verificadas contra un remoto real. | F0.0 | Al crear remoto |
| TD-004 | ~~Falta archivo `LICENSE`~~ — **resuelta** el 2026-10-06 (GPL-3.0-or-later). | F0.0 | ✅ |
| TD-005 | Icono de la app y splash son los de Flutter por defecto. | F0.0 | F1.9 |

## Riesgos activos principales

R-001 (recepción en segundo plano), R-002 (latencia Dart↔nativo), R-003 (servicios foreground Android 14+),
R-017 (`ACCESS_LOCAL_NETWORK` en Android 17), R-006 (protocolo propio sobre primitivas; mitigado con vectores
oficiales, pendiente revisión). Registro completo en `docs/requirements.md` §8.

## Cambios recientes

Ver `CHANGELOG.md` `[Unreleased]`.

---

## Registro de sesiones

### 2026-10-07 — F1.1 (shell) y núcleo de F1.4 (política)

- **Objetivo:** avanzar las fases no bloqueadas por dispositivos mientras se vinculan con `adb`.
- **Trabajo completado:**
  - F1.1: `Result`/`Failure`, `Log` sanitizado con ganchos globales de errores, `UiState` + `StateView`/`StateMessage`,
    `motionDuration`, `WindowSize`, onboarding (modelo de privacidad) → home vacía con rutas tipadas.
  - F1.4 (núcleo): `decideVoice` puro con valores por defecto de la spec; `notify_only` por defecto en pantalla
    bloqueada; motivos de rechazo solo en el receptor.
  - Documentación sincronizada (design §6–7, architecture §7, §10–12, roadmap, registros OQ-003/OQ-011, changelog).
- **Archivos modificados:** `lib/core/result.dart`, `lib/core/logging/log.dart`, `lib/core/policy/policy.dart`,
  `lib/main.dart`, `lib/app/{app,routes}.dart`, `lib/app/theme/{motion,tokens}.dart`, `lib/shared/**`,
  `lib/features/{onboarding,home}/**`, `lib/l10n/**`, `test/**`, `design.md`, `architecture.md`, `ROADMAP.md`,
  `docs/requirements.md`, `CHANGELOG.md`, `PROJECT_STATUS.md`.
- **Decisiones tomadas:** `UiState` usa `Failed` (no `Failure`) para no chocar con `core/result.dart`;
  `AppDependencies` se crea con la primera dependencia real (F1.2); el selector de estado de recepción no se muestra
  hasta que algo pueda recibir (honestidad, design §2); OQ-003 y OQ-011 con recomendación adoptada provisionalmente.
- **Problemas encontrados:** ninguno bloqueante. El historial se dividió en commits que compilan y pasan por sí
  solos (F1.1 en dos commits, preparados apartando temporalmente archivos).
- **Deuda técnica introducida:** ninguna nueva (el onboarding en cada arranque está marcado con `ponytail:` hasta F1.2).
- **Pruebas ejecutadas:** `tool/check.sh`; `flutter build apk --debug`; tests de `StateView` (todos los estados,
  acciones, movimiento reducido), shell (navegación, 4 tamaños × texto 1x/2x, guías de accesibilidad claro/oscuro),
  política (1152 combinaciones) y 4 mutantes de política; spikes `lan` y `crypto`.
- **Estado de las pruebas:** ✅ producto 49/49, análisis 0 issues; ✅ spikes 3/3 y 13/13; 4/4 mutantes detectados.
  Sin ejecuciones en dispositivos reales.
- **Siguiente tarea recomendada:** ver "Estado actual".
- **Bloqueos:** vinculación `adb`; revisión de seguridad de ADR-0006 (el agente `security-reviewer` estará disponible
  al abrir una sesión nueva de Claude Code, igual que `commit-manager`).

### 2026-10-06 — F0.1 decisiones, F0.2 y F0.5 (spikes)

- **Objetivo:** integrar las decisiones aprobadas por el propietario (DP-001…DP-013, `flutter_zxing`, licencia, DCO,
  idioma), añadir el agente de commits y avanzar las siguientes fases del roadmap.
- **Trabajo completado:**
  - Agente `commit-manager` (`.claude/agents/`); DCO obligatorio (`CONTRIBUTING.md` §6, CI verifica `Signed-off-by`).
  - `LICENSE` GPL-3.0-or-later (texto canónico verificado por SHA-256); cabeceras SPDX + guardrail.
  - Android: `minSdk` 29; `applicationId` centralizado en `android/gradle.properties` con guardia que impide releases
    publicables mientras sea provisional; firma de release desde `key.properties`/variables `NEARTALK_*`;
    `dependenciesInfo` desactivado para F-Droid. Verificados los 3 casos (sin clave / provisional+clave bloquea /
    definitivo+clave firma).
  - ADR-0010…0015 (API 29, `flutter_zxing`, distribución y firma, licencias y DCO, `notify_only`, sesión 1:1 y 60 s);
    ADR-0002 (abstracción `Transport`) y ADR-0006 (máquina de estados de emparejamiento mutuo, límite de los dos
    generales documentado). Registros, arquitectura, diseño, roadmap y modelo de amenazas sincronizados.
  - Laboratorio de dispositivos documentado (`docs/testing.md` §7); CI compila el APK debug.
  - F0.2: `spikes/lan/` (NSD vs baliza UDP, TCP control, UDP media) + `run.sh` multi-dispositivo; verificado en host.
  - F0.5: `spikes/crypto/` (Noise sobre libsodium vía `sodium` 4.0.4): 5/5 vectores oficiales, propiedades de
    NearTalk, coste en host; compilación de libsodium para Android verificada en una app mínima.
- **Archivos modificados:** `.claude/agents/commit-manager.md`, `.claude/skills/handoff/SKILL.md`, `AGENTS.md`,
  `CLAUDE.md`, `RULES.md`, `CONTRIBUTING.md`, `README.md`, `LICENSE`, `CHANGELOG.md`, `PROJECT_STATUS.md`,
  `ROADMAP.md`, `architecture.md`, `design.md`, `docs/adr/0002,0006,0007,0010–0015`, `docs/adr/README.md`,
  `docs/requirements.md`, `docs/threat-model.md`, `docs/testing.md`, `docs/release.md`, `.github/**`,
  `analysis_options.yaml`, `android/app/build.gradle.kts`, `android/gradle.properties`, `lib/**`, `test/**`
  (SPDX), `tool/check.sh`, `spikes/lan/**`, `spikes/crypto/**`.
- **Decisiones tomadas:** DP-001…DP-013 (propietario); OQ-007 resuelta; recomendaciones de ADR-0006 (cripto) y
  ADR-0007 (OQ-004) pendientes de aceptación; spikes viven en `spikes/` en `main` mientras su ADR esté *Proposed*.
- **Problemas encontrados:** (1) `adb connect` falla: los dispositivos no están vinculados a esta máquina.
  (2) La API de alto nivel de `sodium` no ofrece ChaCha20-Poly1305 IETF → se usan sus bindings crudos.
  (3) R-018: el build hook de `sodium` falla con espacios en la ruta (solución: `TMPDIR`). (4) R-017: Android 17
  exigirá `ACCESS_LOCAL_NETWORK`. (5) El emparejamiento perfectamente simétrico es imposible con pérdida de mensajes
  (dos generales): documentado en ADR-0006 con la garantía alcanzable.
- **Deuda técnica introducida:** ninguna nueva; TD-004 resuelta; TD-001 parcialmente (mecanismo listo).
- **Pruebas ejecutadas:** `tool/check.sh` (completo); `flutter build apk --debug` y `--release` (3 escenarios de
  firma); `aapt2 dump badging`; guardrail SPDX con violación plantada; detección DCO sobre el historial;
  `spikes/lan`: `flutter analyze`, `flutter test`, `flutter build apk --profile`, `run.sh` sin dispositivos y
  parser de resultados; `spikes/crypto`: `dart analyze`, `dart test`, `dart run bin/bench.dart`; app mínima
  Android con `sodium` 4.0.4.
- **Estado de las pruebas:** ✅ producto 8/8, análisis 0 issues; ✅ `spikes/lan` 3/3; ✅ `spikes/crypto` 13/13.
  Sin ejecuciones en dispositivos reales.
- **Siguiente tarea recomendada:** vincular los dispositivos (`adb pair`) y ejecutar `spikes/lan/run.sh`; después
  medir `spikes/crypto` en el dispositivo de referencia. En paralelo, F1.1.
- **Bloqueos:** vinculación `adb` de los dispositivos con esta máquina.

### 2026-10-06 — F0.0 Base del repositorio

- **Objetivo:** preparar la base técnica, arquitectónica y operativa a partir de `NearTalk_Project_Spec.md`, sin
  desarrollar funcionalidades de producto.
- **Trabajo completado:**
  - Análisis completo de la spec: objetivos, alcance, actores, flujos, trazabilidad FR/NFR, 13 inconsistencias,
    16 supuestos, 12 preguntas abiertas, 13 decisiones pendientes, 16 riesgos (`docs/requirements.md`).
  - Arquitectura (`architecture.md`) y ADR-0001…0009.
  - Diseño técnico y visual, Design System M3 minimalista y regla GPU (`design.md`).
  - Reglas (`RULES.md`), seguridad (`SECURITY.md`, `docs/threat-model.md`), pruebas (`docs/testing.md`),
    presupuesto de rendimiento (`docs/performance-budget.md`), versionado y releases (`docs/release.md`).
  - Roadmap por fases pequeñas (`ROADMAP.md`); protocolo de continuidad (`AGENTS.md`, `CLAUDE.md`, este archivo).
  - 6 agentes en `.claude/agents/` y skill de proyecto `handoff`; skills instaladas revisadas (`AGENTS.md` §6).
  - Scaffold Flutter (solo Android), l10n (`es`), tema M3 (`lib/app/theme/`), pantalla placeholder.
  - `tool/check.sh` con guardrails (efectos GPU, límites de módulos, persistencia en módulos efímeros, secretos).
  - Android: `allowBackup=false` + `data_extraction_rules.xml`, etiqueta `NearTalk`.
  - CI de GitHub Actions, plantilla de PR y Dependabot preparados (inactivos sin remoto).
  - Git local inicializado con commit inicial. Sin remoto.
- **Archivos modificados:** todos nuevos. Principales: `README.md`, `AGENTS.md`, `CLAUDE.md`, `PROJECT_STATUS.md`,
  `ROADMAP.md`, `RULES.md`, `architecture.md`, `design.md`, `CHANGELOG.md`, `CONTRIBUTING.md`, `SECURITY.md`,
  `docs/**`, `.claude/**`, `.github/**`, `tool/**`, `lib/**`, `test/**`, `l10n.yaml`, `analysis_options.yaml`,
  `pubspec.yaml`, `.gitignore`, `android/app/src/main/AndroidManifest.xml`, `android/app/src/main/res/xml/data_extraction_rules.xml`.
- **Decisiones tomadas:** ADR-0001…0005 aceptados; ADR-0006…0009 propuestos; AS-001…AS-016.
- **Problemas encontrados:** la spec asume Jetpack Compose (INC-001) y contiene otras 12 ambigüedades registradas.
- **Deuda técnica introducida:** TD-001…TD-005.
- **Pruebas ejecutadas:** `tool/check.sh` (guardrails, `dart format`, `flutter analyze`, `flutter test`);
  verificación de guardrails con 5 violaciones plantadas (todas detectadas, falsos positivos descartados);
  `flutter build apk --debug`.
- **Estado de las pruebas:** ✅ 8/8 tests, 0 issues de análisis, guardrails OK, APK debug compila.
- **Siguiente tarea recomendada:** F0.1 — revisar DP prioritarias con el propietario.
- **Bloqueos:** decisiones del propietario; dispositivos físicos para spikes.

---

### Plantilla de entrada (copiar arriba del registro)

```markdown
### AAAA-MM-DD — <ID de fase> <título corto>

- **Objetivo:**
- **Trabajo completado:**
- **Archivos modificados:**
- **Decisiones tomadas:** (IDs: ADR, AS, OQ, DP)
- **Problemas encontrados:**
- **Deuda técnica introducida:** (TD-xxx o "ninguna")
- **Pruebas ejecutadas:** (comandos)
- **Estado de las pruebas:** (resultado real)
- **Siguiente tarea recomendada:**
- **Bloqueos:**
```
