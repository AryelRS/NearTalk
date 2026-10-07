## Qué y por qué

<!-- Resumen. Fase (p. ej. F1.4) e IDs afectados: FR, INV, ADR, OQ/DP, TD. -->

## Cómo se verificó

- [ ] `tool/check.sh` pasa
- [ ] Tests nuevos / de regresión: <!-- cuáles -->
- [ ] Probado en dispositivo real (si toca nativo, red o audio): <!-- modelo + Android -->

## Checklist (RULES.md §11–12)

- [ ] Invariantes de spec §3 intactos (audio efímero, receptor soberano, sin servidor, LAN hostil)
- [ ] Sin efectos GPU prohibidos (`design.md` §8); sin colores/espaciados/cadenas literales
- [ ] Accesibilidad: semántica, contraste, 48 dp, texto 200 %, movimiento reducido (si hay UI)
- [ ] Rendimiento: dentro de `docs/performance-budget.md` (si toca rutas críticas)
- [ ] Seguridad: revisión `security-reviewer` (si toca crypto/protocol/policy/manifest/permisos/dependencias)
- [ ] Dependencias nuevas evaluadas según `RULES.md` §6 (o ninguna)
- [ ] Commits en Conventional Commits (inglés) y firmados con DCO (`Signed-off-by`, `git commit -s`)
- [ ] Documentación: `CHANGELOG.md`, `PROJECT_STATUS.md`, ADR/registros si aplica

## Capturas (si hay UI)

<!-- Claro / oscuro / texto 200 % -->
