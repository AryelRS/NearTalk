# Contribuir a NearTalk

Gracias por tu interés. NearTalk prioriza el control del receptor, el audio efímero y el funcionamiento sin
Internet. Antes de proponer una función, compruébala contra la regla de decisión de la spec §20.

## 1. Preparar el entorno

Requisitos: Flutter **3.44.8** (stable) o superior compatible, Android SDK con `compileSdk` 36 y NDK, Git, y un
compilador de C con `make` en el equipo: el paquete `sodium` compila libsodium desde su código fuente la primera vez
que se ejecutan los tests o se compila la app. Si la ruta del repositorio tiene espacios, exporta
`TMPDIR="$HOME/.cache/neartalk-tmp"` antes de `flutter test`, `run` o `build` (`tool/check.sh` lo hace solo; R-018).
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
7. Commits con [Conventional Commits](https://www.conventionalcommits.org/es/v1.0.0/) en inglés y firmados
   con DCO (`git commit -s`, §6): `feat(policy): reject buzz events while in do-not-disturb`.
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

## 6. Licencia y DCO

- La aplicación se distribuye bajo **GPL-3.0-or-later** (`LICENSE`). Al contribuir aceptas que tu aportación se
  publique bajo esa licencia (o bajo **MPL-2.0** si el archivo pertenece a un módulo de biblioteca independiente
  con su propia licencia; ADR-0013).
- Las contribuciones usan el **Developer Certificate of Origin 1.1** (DCO). **No hay CLA.**
- Cada commit DEBE llevar una línea de firma con tu nombre y correo reales:

  ```text
  Signed-off-by: Nombre Apellido <correo@ejemplo.org>
  ```

  Git la añade con `git commit -s` (configura antes `git config user.name` y `git config user.email`).
  Para firmar commits ya creados en tu rama: `git rebase --signoff main` (solo en ramas no publicadas).
- Con la firma certificas el texto siguiente (se reproduce literalmente, en inglés, porque es un texto legal):

```text
Developer Certificate of Origin
Version 1.1

Copyright (C) 2004, 2006 The Linux Foundation and its contributors.

Everyone is permitted to copy and distribute verbatim copies of this
license document, but changing it is not allowed.


Developer's Certificate of Origin 1.1

By making a contribution to this project, I certify that:

(a) The contribution was created in whole or in part by me and I
    have the right to submit it under the open source license
    indicated in the file; or

(b) The contribution is based upon previous work that, to the best
    of my knowledge, is covered under an appropriate open source
    license and I have the right under that license to submit that
    work with modifications, whether created in whole or in part
    by me, under the same open source license (unless I am
    permitted to submit under a different license), as indicated
    in the file; or

(c) The contribution was provided directly to me by some other
    person who certified (a), (b) or (c) and I have not modified
    it.

(d) I understand and agree that this project and the contribution
    are public and that a record of the contribution (including all
    personal information I submit with it, including my sign-off) is
    maintained indefinitely and may be redistributed consistent with
    this project or the open source license(s) involved.
```

- Commits preparados con ayuda de herramientas o agentes de IA: los firma la persona que los revisa y asume la
  responsabilidad de la contribución; los agentes pueden añadir además un trailer `Co-Authored-By:`.
- Todo archivo fuente nuevo empieza con su identificador SPDX (`// SPDX-License-Identifier: GPL-3.0-or-later`).
- Los dos primeros commits del repositorio (`67bfb7a`, `8d5e633`) son anteriores a la adopción del DCO.

## 7. Seguridad

No abras issues públicos para vulnerabilidades: sigue `SECURITY.md`.
