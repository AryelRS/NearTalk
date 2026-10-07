# Changelog

Todos los cambios relevantes de NearTalk se documentan aquí.

Formato basado en [Keep a Changelog 1.1.0](https://keepachangelog.com/es-ES/1.1.0/) y versionado
[SemVer 2.0.0](https://semver.org/lang/es/). Grupos adicionales: `Protocol` (wire format) y `Data` (esquema local).
Los cambios incompatibles llevan el prefijo **BREAKING:**. Proceso completo en `docs/release.md`.

## [Unreleased]

### Added

- Base del repositorio (F0.0): análisis de la especificación y registros de supuestos, preguntas abiertas,
  decisiones pendientes y riesgos (`docs/requirements.md`).
- Arquitectura (`architecture.md`) y ADR-0001…0009.
- Diseño técnico y visual con Material 3 + Design System minimalista (`design.md`).
- Reglas del proyecto, seguridad, modelo de amenazas, estrategia de pruebas, presupuesto de rendimiento, versionado.
- Roadmap por fases y protocolo de continuidad entre sesiones (`ROADMAP.md`, `PROJECT_STATUS.md`, `AGENTS.md`).
- Agentes especializados y skill `handoff` para Claude Code (`.claude/`), incluido `commit-manager` para
  mantener un historial de commits pequeño, coherente y en Conventional Commits.
- Proyecto Flutter (Android) con tema M3 (`lib/app/theme/`), localización en español y pantalla inicial temporal.
- `tool/check.sh`: validación única con guardrails de efectos GPU, límites de módulos, persistencia de audio y secretos.
- CI, plantilla de PR y Dependabot preparados para cuando exista un remoto.

### Security

- Copias de seguridad y transferencia entre dispositivos desactivadas en Android (`allowBackup=false`,
  `data_extraction_rules.xml`).
