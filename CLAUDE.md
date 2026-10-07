@AGENTS.md

## Claude Code

- Agentes del proyecto en `.claude/agents/` (tabla en `AGENTS.md` §5). Delegar solo cuando la tarea encaje en su ámbito.
- Al cerrar una sesión significativa: `/handoff` (`.claude/skills/handoff/SKILL.md`).
- Validar siempre con `tool/check.sh` antes de afirmar que algo funciona.
- Commits: delegar en el agente `commit-manager` o seguir exactamente sus reglas.
- Nunca `git push`, `gh repo create` ni añadir remotos sin autorización explícita del propietario.
