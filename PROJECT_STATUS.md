# Estado del proyecto

> Se actualiza al cerrar cada sesión significativa (protocolo en `AGENTS.md` §4, skill `/handoff`).
> La entrada más reciente del registro va arriba.

## Estado actual

| Campo | Valor |
|---|---|
| Última actualización | 2026-10-06 |
| Fase activa | **F0.1 — Cierre de decisiones de producto** (F0.0 completada) |
| Versión | 0.0.1+1 (no distribuible) |
| Salud | `tool/check.sh` ✅ · `flutter build apk --debug` ✅ |
| Siguiente tarea recomendada | Revisar con el propietario DP-002 (package ID), DP-003 (licencia), DP-006, DP-007, DP-009, DP-013 (`docs/requirements.md` §7). En paralelo, si hay 2 dispositivos: F0.2 (spike LAN) y F0.5 (spike cripto). |
| Bloqueos | Decisiones del propietario (DP-xxx). Se necesitan ≥ 2 dispositivos Android físicos para F0.2–F0.4 (R-016). |

## Resumen por fase

| Fase | Estado |
|---|---|
| F0.0 Base del repositorio | ✅ Completada (2026-10-06) |
| F0.1 Decisiones de producto | ⏳ Activa — esperando al propietario |
| F0.2–F0.6 Spikes y protocolo | ⬜ Pendiente |
| F1.x MVP P0 | ⬜ Pendiente |
| F2.x P1 | ⬜ Pendiente |
| F3.x P2/P3 | ⬜ Pendiente |

## Decisiones

- **Tomadas:** ADR-0001 (Flutter), ADR-0002 (núcleo Dart + bordes nativos; validación en F0.4), ADR-0003 (M3 +
  minimalismo + regla GPU), ADR-0004 (MVVM, DI manual, Navigator), ADR-0005 (persistencia cero). Supuestos AS-001…AS-016.
- **Pendientes:** ADR-0006…0009 (*Proposed*, se cierran con spikes); DP-001…DP-013; OQ-001…OQ-012.
  Detalle en `docs/requirements.md`.

## Bugs conocidos

Ninguno.

## Deuda técnica

| ID | Descripción | Introducida | Resolver en |
|---|---|---|---|
| TD-001 | El build release se firma con la clave debug (valor por defecto de Flutter en `android/app/build.gradle.kts`). | F0.0 | F1.9 |
| TD-002 | `applicationId`/namespace `org.neartalk.neartalk` es un placeholder (DP-002). | F0.0 | F0.1 |
| TD-003 | Acciones de GitHub en CI/Dependabot sin fijar por SHA ni verificadas contra un remoto real. | F0.0 | Al crear remoto |
| TD-004 | Falta archivo `LICENSE` (DP-003). | F0.0 | F0.1 |
| TD-005 | Icono de la app y splash son los de Flutter por defecto. | F0.0 | F1.9 |

## Riesgos activos principales

R-001 (recepción en segundo plano), R-002 (latencia Dart↔nativo), R-003 (servicios foreground Android 14+),
R-006 (cripto sin implementación Dart auditada), R-016 (dispositivos de prueba). Registro completo en
`docs/requirements.md` §8.

## Cambios recientes

Ver `CHANGELOG.md` `[Unreleased]`.

---

## Registro de sesiones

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
