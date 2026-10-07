# ADR-0013: Licencias GPL-3.0-or-later / MPL-2.0 y contribuciones con DCO

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto (DP-003)
- **Relacionado:** spec (front matter `license_direction`), `LICENSE`, `CONTRIBUTING.md` §6, `RULES.md` §6 y §9–10

## Contexto

La spec propone una aplicación copyleft, bibliotecas reutilizables con copyleft débil y un protocolo público.
Había que fijar la licencia, cómo se declara por archivo y el modelo de contribución.

## Decisión

- **Aplicación principal:** `GPL-3.0-or-later`. Texto canónico en `LICENSE` (raíz).
- **Bibliotecas reutilizables** que se extraigan como módulos independientes (p. ej. `packages/neartalk_protocol/`,
  `architecture.md` §5): `MPL-2.0`, con su propio `LICENSE` (texto MPL-2.0) dentro del módulo y cabeceras SPDX
  `MPL-2.0` en todos sus archivos. Hoy no existe ninguno.
- **Por archivo:** cada archivo fuente empieza con `SPDX-License-Identifier: <id>`; `tool/check.sh` lo exige.
- **Contribuciones:** Developer Certificate of Origin 1.1 con `Signed-off-by` en cada commit (`git commit -s`).
  **Sin CLA.** CI verifica la firma en los PR.
- **Protocolo:** especificación pública versionada (`docs/protocol/`), documentación del repositorio.

## Consecuencias

- MPL-2.0 es compatible con GPL-3.0 (MPL-2.0 §3.3), así que la app GPL puede incluir los módulos MPL.
- Toda dependencia debe tener licencia compatible con GPL-3.0-or-later (`RULES.md` §6); no se aceptan
  dependencias propietarias ni con licencias incompatibles (p. ej. GPL-2.0-only, SSPL, cláusulas "non-commercial").
- Los dos primeros commits (`67bfb7a`, `8d5e633`) son anteriores a la adopción del DCO y no llevan firma.

## Validación

`tool/check.sh` falla sin cabecera SPDX; el paso de CI de DCO detecta exactamente los commits sin firma
(verificado sobre el historial local).
