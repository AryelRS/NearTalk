# Reglas del proyecto NearTalk

> Normativo para personas y agentes. "DEBE"/"NO DEBE" son obligatorios; "DEBERÍA" admite excepción justificada en el PR.
> Cambiar una regla requiere PR que actualice este archivo y, si es arquitectónica, un ADR.

## 1. Reglas de producto (no negociables)

1. Los invariantes INV-001…INV-010 de la spec §3 prevalecen sobre cualquier otra consideración.
2. Toda propuesta pasa la regla de decisión de spec §20 (AS-002). Un "no" exige rediseño.
3. Ante conflicto con la plataforma, se degrada la capacidad, nunca la privacidad ni el control del receptor (spec §0).
4. NO DEBE existir UI, código ni almacenamiento que permita reproducir, guardar, descargar o reenviar voz.
5. Nada se marca como requisito sin estar en la spec o registrado como `Assumption`/`Open Question`/`Decision Pending` en `docs/requirements.md`.

## 2. Código Dart

- `flutter analyze` con 0 issues y `dart format` aplicado (configuración en `analysis_options.yaml`).
- Imports con `package:neartalk/...` (lint `always_use_package_imports`).
- Null safety estricta; prohibido `dynamic` salvo en fronteras JSON, convertido de inmediato a tipos.
- Prohibido `print`; usar `Log` (`architecture.md` §12).
- Modelos inmutables (`final`, `const`, `sealed`/`final class`); `switch` exhaustivo sobre tipos sellados.
- Errores esperados como `Result<T>`; excepciones solo para errores de programación (`architecture.md` §11).
- Todo `Future` se espera o se marca con `unawaited(...)` y un comentario; streams y controladores se cierran.
- Funciones cortas y nombres explícitos. Comentarios explican *por qué*, no *qué*.
- Simplificaciones deliberadas con techo conocido se marcan `// ponytail: <límite>, <cuándo mejorar>`.
- Código, identificadores, comentarios y commits en inglés; documentación en español (AS-015).

## 3. Flutter

- Widgets como clases (no métodos `_buildX`), `const` siempre que se pueda.
- `build()` sin efectos secundarios, E/S ni trabajo costoso.
- `StatelessWidget` por defecto; `StatefulWidget` solo para estado efímero de UI; `dispose()` de todo controlador.
- `BuildContext` no se usa tras un `await` sin comprobar `mounted`.
- Back con `PopScope` (nunca `WillPopScope`).
- Toda cadena visible en ARB (`lib/l10n/`); nunca texto literal en widgets.
- Ningún color, espaciado o radio literal fuera de `lib/app/theme/` (`design.md` §3).

## 4. Arquitectura y límites de módulos

- Capas y responsabilidades de `architecture.md` §3; estructura y reglas de dependencia de `architecture.md` §5
  (verificadas por `tool/check.sh`).
- La política del receptor se decide solo en `core/policy`, en el receptor.
- Solo `main.dart` construye dependencias de ámbito de aplicación; solo `core/platform` habla con nativo.
- Sin abstracciones especulativas: ninguna interfaz con una sola implementación (salvo fronteras de plataforma
  con doble de prueba), ninguna fábrica para un solo producto, ninguna configuración para un valor que no cambia,
  ningún andamiaje "para después".
- Las carpetas se crean con su primer archivo real.
- Código de `spikes/` es desechable y NO DEBE importarse desde `lib/` (ciclo de vida en §10).

## 5. UI

> **Material 3 es la base visual del proyecto.**
>
> **La interfaz utiliza un lenguaje minimalista personalizado.**
>
> **Los efectos GPU costosos están prohibidos por defecto.**
>
> **Cualquier excepción debe justificarse, medirse y documentarse.**

- Componentes M3 antes que propios; propios solo para reglas de producto (`design.md` §5).
- Estados de UI con `UiState` y `switch` exhaustivo (`design.md` §6).
- Lenguaje de spec §13: `No molestar`, `Desconectado`; nada de gamificación, "último visto" ni indicadores de lectura.
- Toda pantalla nueva: estados vacío/error/offline/permiso diseñados, no solo el caso feliz.

## 6. Dependencias

Antes de añadir una dependencia (pub, Gradle, nativa), el PR DEBE responder:

| Criterio | Pregunta |
|---|---|
| Necesidad | ¿Flutter/Dart/Android o el código existente lo resuelven en pocas líneas? Si sí, no se añade. |
| Mantenimiento | ¿Publicación reciente, issues atendidos, más de un mantenedor o respaldo organizacional? |
| Comunidad | ¿Uso amplio, puntuación pub, *verified publisher*? |
| Licencia | ¿Compatible con GPL-3.0-or-later (MIT, BSD, Apache-2.0, MPL-2.0, LGPL…)? |
| Estabilidad | ¿Versión ≥ 1.0 o API estable? |
| Tamaño | Impacto medido en APK (`--analyze-size`). |
| Seguridad | ¿Permisos, red, código nativo, telemetría? ¿Avisos en OSV/GitHub Advisories? |
| Servicios propietarios | ¿Arrastra Google Play Services, Firebase, ML Kit u otro servicio cerrado? → **prohibido** (NFR-005) |
| Compatibilidad | ¿Soporta nuestra versión de Flutter y `minSdk` 29 (ADR-0010)? |
| Sustitución | ¿Puede aislarse detrás de un archivo/módulo para reemplazarla? |

- Prohibidas: analítica, publicidad, crash reporting de terceros, `google_fonts`, cualquier SDK que haga red sin
  acción del usuario.
- `pubspec.lock` versionado. Restricciones con `^` (caret). Actualizaciones según `docs/threat-model.md` §7.

## 7. Rendimiento

- Cumplir `docs/performance-budget.md`. Una regresión medida bloquea el merge salvo justificación aceptada.
- Reglas de `design.md` §8–9: efectos GPU prohibidos por defecto, rebuilds acotados, listas lazy, nada pesado en
  `build()`, trabajo > 8 ms fuera del isolate de UI.
- Toda UI compleja nueva se perfila en modo profile en dispositivo real antes de cerrar su fase.
- Optimizaciones no triviales citan la medición que las motiva.

## 8. Accesibilidad

- Contraste ≥ 4,5:1 texto y ≥ 3:1 elementos gráficos; objetivos táctiles ≥ 48 dp.
- Texto escalable a 200 % sin recortes; nunca fijar `textScaler`.
- Semántica en todo control propio; orden de lectura y foco lógicos; foco visible.
- Información nunca solo por color; movimiento reducido respetado.
- Widget tests con las guías de accesibilidad de `flutter_test` en cada pantalla (`docs/testing.md` §5).

## 9. Seguridad y secretos

- NO DEBE haber en el código ni en el historial de git: tokens, claves, contraseñas, keystores, certificados,
  `key.properties`, `.env`. `.gitignore` los excluye; `tool/check.sh` busca patrones obvios.
- Si un secreto llega a un commit: se considera comprometido, se rota y se limpia el historial antes de cualquier push.
- Todo archivo fuente (`.dart`, `.kt`, `.sh`) empieza con `SPDX-License-Identifier: GPL-3.0-or-later`
  (o `MPL-2.0` dentro de un módulo de biblioteca independiente, ADR-0013); `tool/check.sh` lo verifica.
- Ninguna primitiva criptográfica propia; solo la biblioteca y patrón de ADR-0006.
- Validación estricta de toda entrada externa (`design.md` §14).
- Logs sin audio, claves, nonces, payloads, QR, nombres ni IPs en release.
- Componentes Android no exportados salvo el launcher; `PendingIntent` inmutables.
- Cada permiso nuevo con su fila en `docs/threat-model.md` §5.
- Cambios en `core/crypto`, `core/protocol`, `core/policy`, manifest o permisos requieren revisión del agente
  `security-reviewer` (o persona equivalente).

## 10. Git: commits y ramas

- **Repositorio local** hasta autorización explícita: NO DEBE crearse remoto, publicarse código ni hacer push sin
  permiso del propietario.
- **Trunk-based:** `main` siempre verde (`tool/check.sh`). Ramas cortas desde `main`:
  `feat/<fase>-<tema>`, `fix/<tema>`, `docs/<tema>`, `chore/<tema>`, `spike/<fase>-<tema>`, `release/vX.Y.Z`.
  Ejemplo: `feat/f1.4-policy-engine`.
- **Spikes:** viven en `spikes/<nombre>/` en `main` mientras su ADR esté *Proposed*, para poder repetir las
  mediciones en otras sesiones o máquinas; se eliminan en el commit que acepta el ADR, que cita el hash desde el que
  pueden recuperarse. Son proyectos independientes, nunca importados desde `lib/` ni sujetos a `tool/check.sh`.
- **Conventional Commits** en inglés: `<tipo>(<ámbito>): <resumen imperativo ≤ 72>`.
  Tipos: `feat`, `fix`, `docs`, `test`, `refactor`, `perf`, `build`, `ci`, `chore`, `revert`.
  Ámbitos: `policy`, `session`, `protocol`, `crypto`, `identity`, `storage`, `transport`, `audio`, `ui`, `theme`, `l10n`, `android`, `adr`, `deps`, `tooling`.
  Cambio incompatible: `!` tras el ámbito y pie `BREAKING CHANGE: …`.
- Commits pequeños y coherentes; cada commit compila y pasa `tool/check.sh guardrails`. Un commit = un objetivo:
  no mezclar cambios no relacionados; solo se registra un conjunto lógico y funcional terminado.
- El agente `commit-manager` (`.claude/agents/commit-manager.md`) gestiona los commits y aplica estas reglas.
- **DCO obligatorio:** todo commit lleva `Signed-off-by: Nombre <correo>` (`git commit -s`; `CONTRIBUTING.md` §6). Sin CLA.

## 11. Pull Requests

Un PR (o una rama fusionada localmente mientras no haya remoto) DEBE:

- Referenciar la fase (`F1.4`) y los IDs afectados (FR, INV, ADR, OQ/DP).
- Ser pequeño (orientativo ≤ 400 líneas de código cambiadas, sin contar generados).
- Pasar `tool/check.sh`.
- Incluir tests de lo nuevo y de regresión de lo corregido.
- Actualizar documentación (§13) y `CHANGELOG.md` `[Unreleased]`.
- Explicar impacto en rendimiento, accesibilidad y seguridad (plantilla `.github/pull_request_template.md`).
- Para UI: capturas en claro/oscuro y texto 200 %.
- Recibir revisión: `code-reviewer` siempre; `security-reviewer` según §9; `design-system` si toca tema/componentes.

## 12. Definición de Done

Una tarea está *Done* cuando:

- [ ] Cumple los criterios de aceptación de su tarea/fase en `ROADMAP.md`.
- [ ] `tool/check.sh` pasa (guardrails, formato, análisis, tests).
- [ ] Tiene tests proporcionales al riesgo (invariantes siempre).
- [ ] UI: accesibilidad verificada, estados completos, sin efectos prohibidos, probada en claro/oscuro y texto 200 %.
- [ ] Código nativo o de plataforma: probado en dispositivo real.
- [ ] Rendimiento dentro de presupuesto si toca rutas críticas.
- [ ] Revisión de seguridad hecha si aplica (§9).
- [ ] Documentación actualizada (§13), incluido `PROJECT_STATUS.md`.
- [ ] Sin deuda nueva sin registrar (TD-xxx en `PROJECT_STATUS.md`).

## 13. Documentación obligatoria

| Cuando… | Actualizar |
|---|---|
| Termina una sesión significativa | `PROJECT_STATUS.md` (protocolo de `AGENTS.md` §4) |
| Cualquier cambio visible o de comportamiento | `CHANGELOG.md` `[Unreleased]` |
| Se toma/cambia una decisión arquitectónica | ADR nuevo + `docs/adr/README.md` |
| Se resuelve o surge un supuesto/pregunta/decisión/riesgo | `docs/requirements.md` |
| Cambia estructura, capas o flujo | `architecture.md` |
| Cambia tema, tokens, componentes, patrones de UI | `design.md` |
| Se completa una tarea o cambia el plan | `ROADMAP.md` |
| Se añade un permiso | `docs/threat-model.md` §5 |
| Cambia el proceso de validación | `docs/testing.md`, `tool/check.sh` |
| Cambia cómo se trabaja | `RULES.md`, `CONTRIBUTING.md`, `AGENTS.md` |

La documentación vive en el repositorio; nada crítico puede existir solo en el historial de un chat.
