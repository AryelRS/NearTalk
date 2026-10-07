# NearTalk

**Voz en vivo *push-to-talk*, local-first, efímera y controlada por quien recibe.**

NearTalk es una aplicación FOSS de walkie-talkie para amigos, familia y equipos pequeños. Funciona en la misma
Wi-Fi o en un hotspot **sin Internet ni servidores**. Mantienes pulsado para hablar y sueltas para terminar;
si nadie escucha en ese instante, el audio se pierde: no hay notas de voz, grabaciones ni historial.

**Qué problema resuelve:** las apps de walkie-talkie suelen permitir que cualquiera haga sonar tu teléfono y
dependen de la nube. En NearTalk el **receptor decide**: autoriza por contacto, activa *No molestar* o se desconecta
con un toque, y nadie puede saltarse esa elección. Incluye además un **modo público de emergencia** (un canal
abierto tipo "frecuencia de radio") con advertencias claras de que no es privado.

> **Estado:** Fase 0 — base técnica lista, sin funcionalidades todavía. Ver [`PROJECT_STATUS.md`](PROJECT_STATUS.md).

## Principios

1. Control y consentimiento del receptor.
2. Audio estrictamente efímero.
3. Funciona en local sin Internet ni servidor.
4. Criptografía con bibliotecas auditadas; la Wi-Fi local no se considera segura.
5. UX simple y social, sin convertirse en una herramienta de acoso.

## Tecnología

- **Flutter** (Dart) con **Material 3** y un Design System minimalista propio, sin efectos GPU costosos.
- Núcleo de producto en Dart; Android nativo (Kotlin) solo para audio en tiempo real, servicio en segundo plano y
  APIs de red del sistema.
- Android es la plataforma de referencia; iOS llegará en una fase posterior.

## Empezar

```bash
flutter pub get
tool/check.sh     # validación completa
flutter run
```

Requisitos y flujo de trabajo en [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Mapa de documentación

| Documento | Para qué |
|---|---|
| [`NearTalk_Project_Spec.md`](NearTalk_Project_Spec.md) | Especificación del producto (fuente de verdad) |
| [`AGENTS.md`](AGENTS.md) | Cómo retomar el proyecto (personas y agentes de IA) |
| [`PROJECT_STATUS.md`](PROJECT_STATUS.md) | Estado actual, última sesión, siguiente tarea |
| [`ROADMAP.md`](ROADMAP.md) | Fases, tareas y criterios de aceptación |
| [`RULES.md`](RULES.md) | Reglas obligatorias del proyecto |
| [`architecture.md`](architecture.md) | Arquitectura y decisiones técnicas |
| [`design.md`](design.md) | Diseño visual y técnico, Design System, estados de UI |
| [`docs/adr/`](docs/adr/README.md) | Registro de decisiones arquitectónicas |
| [`docs/requirements.md`](docs/requirements.md) | Análisis de la spec; supuestos, preguntas, decisiones y riesgos |
| [`docs/threat-model.md`](docs/threat-model.md) | Modelo de amenazas y controles |
| [`docs/testing.md`](docs/testing.md) | Estrategia de pruebas |
| [`docs/performance-budget.md`](docs/performance-budget.md) | Presupuesto de rendimiento |
| [`docs/release.md`](docs/release.md) | Versionado y releases |
| [`CHANGELOG.md`](CHANGELOG.md) · [`CONTRIBUTING.md`](CONTRIBUTING.md) · [`SECURITY.md`](SECURITY.md) | Cambios, contribución, seguridad |

## Licencia

NearTalk es software libre: puedes redistribuirlo y/o modificarlo bajo los términos de la
**GNU General Public License, versión 3 o (a tu elección) cualquier versión posterior**
(`SPDX-License-Identifier: GPL-3.0-or-later`). Texto completo en [`LICENSE`](LICENSE).

Las bibliotecas reutilizables que se publiquen como módulos independientes usarán **MPL-2.0**, con su propio
archivo de licencia dentro del módulo (ADR-0013). Las contribuciones se aceptan bajo el
[Developer Certificate of Origin](CONTRIBUTING.md#6-licencia-y-dco) (DCO); no hay CLA.
