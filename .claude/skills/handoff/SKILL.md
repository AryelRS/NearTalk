---
name: handoff
description: Protocolo de cierre de sesión de NearTalk. Usar al terminar una sesión significativa (código, decisiones o hallazgos) o cuando la persona pida "handoff", "cerrar sesión" o "dejar el estado listo para la próxima sesión".
effort: medium
allowed-tools: Bash(tool/check.sh*) Bash(git status*) Bash(git diff*) Bash(git log*) Read Grep Glob
---

# Handoff de sesión — NearTalk

Objetivo: que otra sesión, agente o persona continúe sin el historial de este chat. Sigue `AGENTS.md` §4.

## Pasos

1. **Recoger hechos reales**
   - `git status --short` y `git diff --stat` (y `git log --oneline -10` si hubo commits en la sesión).
   - Ejecutar `tool/check.sh` y guardar el resultado real (pasa/falla y qué falla). No suponerlo.

2. **`PROJECT_STATUS.md`**
   - Actualizar el bloque "Estado actual": fecha, fase activa, salud (`tool/check.sh`), siguiente tarea, bloqueos.
   - Insertar una entrada nueva **al principio** de "Registro de sesiones" copiando la plantilla del final del archivo
     (leer solo líneas 1–100 y la plantilla final con `offset`; no cargar el registro completo):
     fecha, fase, objetivo, trabajo completado, archivos modificados, decisiones tomadas, problemas encontrados,
     deuda técnica introducida, pruebas ejecutadas, estado de las pruebas, siguiente tarea recomendada, bloqueos.
   - Actualizar tablas de bugs conocidos, deuda técnica (TD-xxx) y riesgos activos si cambiaron.

3. **Resto de documentación** (solo lo que aplique)
   - `ROADMAP.md`: marcar casillas completadas.
   - `CHANGELOG.md`: líneas en `[Unreleased]`.
   - `docs/requirements.md`: AS/OQ/DP/R nuevos o resueltos.
   - `docs/adr/`: ADR nuevo o actualizado + índice.

4. **Commit**
   - Delegar en el agente `commit-manager` o seguir sus reglas: commits pequeños y coherentes, Conventional
     Commits en inglés (`RULES.md` §10). Puede ser el mismo commit del trabajo o `docs(status): session handoff`.
   - **Nunca** push ni remotos sin autorización explícita.

5. **Resumen final a la persona**: 3–6 líneas con lo hecho, estado de pruebas y siguiente tarea.

## Reglas
- Fechas absolutas (AAAA-MM-DD), nunca "hoy" o "ayer".
- Rutas de archivo exactas; IDs (FR, ADR, OQ, DP, TD) en lugar de descripciones vagas.
- Si algo quedó a medias, decirlo explícitamente y dónde retomarlo (archivo y paso).
