# Contribuir a NearTalk

Gracias por tu interés. NearTalk prioriza el control del receptor, el audio efímero y el funcionamiento sin
Internet. Antes de proponer una función, compruébala contra la regla de decisión de la spec §20.

## 1. Preparar el entorno

Requisitos: Flutter **3.44.8** (stable) o superior compatible, Android SDK con `compileSdk` 36, Git.
Para casi todo lo relacionado con red y audio necesitarás **dos dispositivos Android físicos**.

```bash
flutter pub get
tool/check.sh            # debe terminar con "All checks passed."
flutter run              # dispositivo o emulador
```

## 2. Flujo de trabajo

1. Lee `AGENTS.md` (orden de lectura y protocolo de sesión) y `RULES.md`.
2. Elige una tarea de la fase activa en `ROADMAP.md` (ver `PROJECT_STATUS.md`).
3. Crea una rama corta desde `main`: `feat/f1.4-policy-engine`, `fix/<tema>`, `docs/<tema>`… (`RULES.md` §10).
4. Implementa con tests. Mantén el cambio pequeño.
5. Ejecuta `tool/check.sh`.
6. Actualiza la documentación que corresponda (`RULES.md` §13) y `CHANGELOG.md` `[Unreleased]`.
7. Commits con [Conventional Commits](https://www.conventionalcommits.org/es/v1.0.0/) en inglés:
   `feat(policy): reject buzz events while in do-not-disturb`.
8. Abre un PR con la plantilla (cuando exista remoto) o fusiona localmente tras la revisión de agentes.

## 3. Criterios de Pull Request

Resumen de `RULES.md` §11–12:

- Referencia a la fase y a los IDs afectados (FR, INV, ADR, OQ/DP).
- `tool/check.sh` en verde; tests de lo nuevo y regresión de lo corregido.
- Sin efectos GPU prohibidos, sin cadenas literales, sin colores/espaciados literales fuera del tema.
- Accesibilidad verificada en UI; impacto de rendimiento explicado si toca rutas críticas.
- Revisión de seguridad si toca cripto, protocolo, política, manifest, permisos o dependencias.
- Documentación y `CHANGELOG.md` actualizados.

## 4. Dependencias

Antes de añadir cualquier paquete, responde la evaluación de `RULES.md` §6 en el PR (necesidad, mantenimiento,
licencia, tamaño, seguridad, servicios propietarios, sustitución). Paquetes que dependan de Google Play Services,
Firebase, analítica o publicidad no se aceptan.

## 5. Decisiones y documentación

- Decisión arquitectónica → ADR en `docs/adr/` (plantilla `0000-template.md`).
- Supuesto, pregunta o decisión de producto → `docs/requirements.md`.
- Nunca dejes información crítica solo en un chat o en la descripción de un PR: debe quedar en el repositorio.

## 6. Licencia y firma de commits

La licencia definitiva está pendiente (DP-003; dirección: app GPL-3.0-or-later, bibliotecas reutilizables
MPL-2.0). Si se adopta DCO, cada commit deberá llevar `Signed-off-by` (`git commit -s`).

## 7. Seguridad

No abras issues públicos para vulnerabilidades: sigue `SECURITY.md`.
