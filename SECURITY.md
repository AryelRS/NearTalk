# Política de seguridad

## Estado

NearTalk está en **Fase 0** (sin versiones publicadas). Ninguna versión está soportada todavía para uso real.

| Versión | Soporte |
|---|---|
| 0.0.x | No distribuible; sin soporte |

## Reportar una vulnerabilidad

- **No** abras un issue público.
- Cuando exista repositorio público, usa *GitHub Private Vulnerability Reporting* del repositorio. Hasta entonces,
  contacta en privado con el mantenedor del proyecto.
- Incluye: versión/commit, dispositivo y Android, pasos para reproducir, impacto y, si es posible, prueba de concepto.
- Objetivos de respuesta: acuse en ≤ 7 días; evaluación en ≤ 14 días; corrección o mitigación coordinada antes de
  divulgar. Se reconocerá a quien reporte salvo que prefiera anonimato.

## Modelo de seguridad (resumen)

- **Audio efímero:** NearTalk no almacena ni reexpone audio recibido o emitido (spec §7). No puede impedir que
  un sistema comprometido o un dispositivo externo grabe el sonido.
- **Red local no confiable:** voz y control van cifrados y autenticados extremo a extremo con bibliotecas auditadas.
  Quien observa la red local sí ve metadatos: qué IP se comunican, cuándo, durante cuánto tiempo y a qué tasa nominal
  (la voz va a tamaño constante para no revelar su contenido; `docs/protocol/v1.md` §14).
- **Receptor soberano:** DND, bloqueos y cuotas se aplican en el dispositivo receptor; un emisor modificado no puede anularlos.
- **Sin cuentas ni servidores obligatorios;** sin telemetría, analítica ni crash reporting de terceros.
- **Modo público de emergencia:** canal abierto **sin confidencialidad**; cualquiera en el canal puede oír.

Detalle completo: [`docs/threat-model.md`](docs/threat-model.md).

## Secretos

NearTalk no usa API keys ni credenciales de servicio. Nunca deben añadirse al repositorio tokens, claves,
contraseñas, keystores, certificados, `key.properties` ni archivos `.env` (`.gitignore` los excluye y
`tool/check.sh` busca patrones obvios). Si un secreto llega a un commit, se considera comprometido: se rota y se
limpia el historial antes de cualquier push.

## Dependencias

Evaluación previa obligatoria (`RULES.md` §6) y revisión periódica (`docs/threat-model.md` §7).
