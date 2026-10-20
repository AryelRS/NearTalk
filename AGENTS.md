# Guía para agentes y nuevas sesiones

> Punto de entrada para cualquier agente de IA o persona que retome NearTalk. Diseñado para leerse en < 5 minutos.
> La memoria del proyecto es el repositorio, no el historial del chat.

## 1. Orden de lectura

1. **Este archivo.**
2. [`PROJECT_STATUS.md`](PROJECT_STATUS.md) — fase activa, última sesión, siguiente tarea, bloqueos.
3. [`ROADMAP.md`](ROADMAP.md) — solo la sección de la fase activa.
4. [`RULES.md`](RULES.md) — normas obligatorias.
5. Según la tarea: [`architecture.md`](architecture.md), [`design.md`](design.md), [`docs/adr/`](docs/adr/README.md),
   [`docs/requirements.md`](docs/requirements.md), [`docs/threat-model.md`](docs/threat-model.md),
   [`docs/testing.md`](docs/testing.md), [`docs/performance-budget.md`](docs/performance-budget.md).
6. La especificación [`NearTalk_Project_Spec.md`](NearTalk_Project_Spec.md) es la fuente de verdad del producto.

## 2. Reglas duras (resumen; texto completo en `RULES.md`)

- Invariantes de spec §3 por encima de todo: audio efímero, receptor soberano, sin servidor obligatorio, LAN hostil.
- No inventar requisitos: registrar `Assumption` / `Open Question` / `Decision Pending` en `docs/requirements.md`.
- Material 3 + minimalismo; **efectos GPU costosos prohibidos** salvo excepción con ADR.
- Arquitectura: núcleo Dart puro en `lib/core`, UI en `lib/features` + `lib/shared`, nativo solo como borde.
- Sin abstracciones especulativas ni dependencias evitables.
- `tool/check.sh` verde antes de dar algo por terminado.
- **Git solo local. Prohibido crear remotos, publicar o hacer push sin autorización explícita del propietario.**
- No modificar `NearTalk_Project_Spec.md` (la gestiona el propietario).

## 3. Protocolo de inicio de sesión

1. `git status` y `git log --oneline -10`: ¿hay trabajo sin commit o una rama a medias?
2. Leer `PROJECT_STATUS.md` → "Siguiente tarea recomendada" y "Bloqueos".
3. `tool/check.sh` para confirmar que la base está verde. Si no lo está, arreglar eso primero.
4. Confirmar la tarea con la persona usuaria si la siguiente tarea depende de una `DP-xxx` abierta.
5. Crear rama según `RULES.md` §10 si la tarea no es trivial.

## 4. Protocolo de cierre de sesión (handoff)

Antes de terminar una sesión significativa (con cambios de código, decisiones o hallazgos), el agente DEBE:

1. Ejecutar `tool/check.sh` y anotar el resultado real (no suponerlo).
2. Añadir una entrada **al principio** del "Registro de sesiones" de `PROJECT_STATUS.md` con la plantilla
   de ese archivo: fecha, fase, objetivo, trabajo completado, archivos modificados, decisiones, problemas,
   deuda técnica introducida, pruebas ejecutadas y su estado, siguiente tarea recomendada, bloqueos.
3. Actualizar el bloque "Estado actual" de `PROJECT_STATUS.md` (fase activa, salud, siguiente tarea).
4. Marcar casillas completadas en `ROADMAP.md`.
5. Añadir líneas a `CHANGELOG.md` `[Unreleased]` si hubo cambios visibles.
6. Registrar en `docs/requirements.md` cualquier supuesto/pregunta/decisión/riesgo nuevo o resuelto, y crear ADRs
   para decisiones arquitectónicas.
7. Registrar los cambios con el agente `commit-manager` (o siguiendo sus reglas): commits pequeños y coherentes,
   Conventional Commits en inglés. Los documentos de handoff pueden ir en el commit del trabajo que describen.

En Claude Code, la skill de proyecto `/handoff` ejecuta este protocolo. Los subagentes no hacen handoff: devuelven
su informe al agente principal, que lo integra.

## 5. Agentes especializados

Definidos en `.claude/agents/`. Pocos y con límites claros; el agente principal orquesta y hace el handoff.

**Modelo por agente** (frontmatter `model`/`effort`; criterio: coste del error frente a coste del modelo):

| Modelo | Agentes | Motivo |
|---|---|---|
| Opus 5.5 · `high` | `architect`, `security-reviewer` | Decisiones difíciles de revertir; fallos sutiles de cripto/protocolo/invariantes |
| Sonnet 5.5 · `high` | `flutter-engineer`, `code-reviewer` | Implementación y revisión de corrección diaria |
| Sonnet 5.5 · `medium` | `design-system`, `qa` | Trabajo acotado por `design.md` / `docs/testing.md` |
| Haiku 5.5 | `commit-manager` | Mecánico; si la agrupación es ambigua, devuelve propuesta en vez de adivinar |

Sesión principal: Opus para orquestar fases, decidir o depurar; Sonnet basta para tareas acotadas de una sola
área. Al delegar en `flutter-engineer` cambios de `core/crypto`, `core/protocol` o `core/policy`, pasar
`model: opus` en la llamada. Para búsquedas amplias de solo lectura, el agente integrado `Explore`.

| Agente | Ámbito | Puede modificar | Solo lectura / no debe tocar | Usar cuando |
|---|---|---|---|---|
| `architect` | Arquitectura, protocolo, ADRs, spikes, registros | `architecture.md`, `docs/adr/**`, `docs/protocol/**`, `docs/requirements.md`, `ROADMAP.md`, `spikes/**` | `lib/**` (lee), `design.md` | Decidir estructura, cerrar OQ/DP técnicas, diseñar protocolo |
| `flutter-engineer` | Implementación de núcleo, features y nativo | `lib/**` (salvo `lib/app/theme/**`), `test/**`, `integration_test/**`, `android/**`, `pubspec.yaml`, `lib/l10n/*.arb` | ADRs *Accepted*, `RULES.md`, tokens del tema | Implementar tareas de una fase |
| `design-system` | Material 3, tokens, componentes compartidos, accesibilidad visual | `design.md`, `lib/app/theme/**`, `lib/shared/widgets/**`, sus tests, `tool/gpu_allowlist.txt` (con ADR) | `lib/core/**`, lógica de features | Tema, componentes, revisión visual/a11y, excepciones GPU |
| `qa` | Estrategia y suites de prueba, validación | `test/**`, `integration_test/**`, `docs/testing.md`, `tool/**` | Código de producción (informa en vez de cambiarlo) | Escribir/ampliar pruebas, preparar validación de fase o release |
| `security-reviewer` | Seguridad, privacidad, invariantes | `docs/threat-model.md`, `SECURITY.md` | Todo lo demás (informa hallazgos) | Cambios en crypto/protocol/policy/manifest/permisos/dependencias |
| `code-reviewer` | Calidad, reglas, rendimiento, accesibilidad, sobreingeniería | Nada (solo informe) | Todo | Antes de cerrar cualquier tarea o PR |
| `commit-manager` | Historial de Git: commits pequeños y coherentes, Conventional Commits en inglés | Índice y commits de Git (no edita archivos) | Remotos, push, historia publicada | Cuando hay cambios listos para registrar y al cerrar sesión |

Futuro (no creado aún, YAGNI): `release-engineer` (CI, firma, publicación) al llegar a F1.9.

Cada agente, antes de terminar, devuelve: qué hizo, archivos tocados, decisiones, problemas, pruebas ejecutadas
con resultado, y qué debe registrarse en `PROJECT_STATUS.md`.

## 6. Skills

**Instaladas y relevantes** (inspeccionadas en F0.0; pueden no estar en otras máquinas):

| Skill | Uso en NearTalk |
|---|---|
| `ui-ux-pro-max` | Revisión UX/a11y; tiene datos específicos de Flutter (`search.py "<tema>" --stack flutter`) |
| `design-system` | Referencia del modelo de tokens en tres capas (`design.md` §3) |
| `security-audit` / `security-review` | Revisiones de seguridad; referencia móvil `DESKTOP-MOBILE-AND-LOCAL-IPC.md` |
| `code-review` / `simplify` | Revisión de diffs y limpieza |
| `archify` | Diagramas de arquitectura/secuencia/estado cuando un texto no baste |
| `skill-creator` | Crear o ajustar skills de proyecto |

No aplicables (orientadas a web): `frontend-design`, `ui-styling` (shadcn/Tailwind), `webapp-testing` (Playwright), `impeccable`.

**De proyecto** (`.claude/skills/`): `handoff` — protocolo de cierre de sesión (§4).

**Propuestas** (crear cuando haga falta): `two-device-test` (procedimiento guiado de `docs/testing.md` §7, en F0.2);
`perf-profile` (perfilado de una pantalla contra el presupuesto, en F1.7).

## 7. Comandos

```bash
flutter pub get                 # dependencias
tool/check.sh                   # validación completa (guardrails, formato, análisis, tests)
tool/check.sh guardrails        # solo reglas del proyecto (rápido)
flutter test                    # tests
flutter run                     # ejecutar en dispositivo/emulador (debug)
flutter run --profile           # medir rendimiento
flutter build apk --debug       # comprobar compilación Android
flutter gen-l10n                # regenerar localizaciones (también ocurre en pub get/run)
```

Si la ruta tiene espacios, `flutter test`, `run` y `build` necesitan `TMPDIR="$HOME/.cache/neartalk-tmp"` (R-018;
`tool/check.sh` lo pone solo). Pruebas en dispositivo: `docs/testing.md` §7.4.

Entorno verificado: Flutter 3.44.8 (stable), Dart 3.12.2, Android `compileSdk`/`targetSdk` 36, `minSdk` 29 (ADR-0010).
