<p>
  <img src="branding/neartalk_icon.svg" alt="Icono de NearTalk" width="72" height="72" />
</p>

# NearTalk

**Voz en vivo *push-to-talk*, local-first, efímera y controlada por quien recibe.**

NearTalk es una aplicación FOSS de walkie-talkie para amigos, familia y equipos pequeños. Funciona en la misma
Wi-Fi o en un hotspot **sin Internet ni servidores**. Mantienes pulsado para hablar y sueltas para terminar;
si nadie escucha en ese instante, el audio se pierde: no hay notas de voz, grabaciones ni historial.

**Qué problema resuelve:** las apps de walkie-talkie suelen permitir que cualquiera haga sonar tu teléfono y
dependen de la nube. En NearTalk el **receptor decide**: autoriza por contacto, elige quién puede sonar con la
pantalla bloqueada, activa *No molestar* o se desconecta con un toque, y nadie puede saltarse esa elección. El
diseño incluye además un **modo público de emergencia** (un canal abierto tipo «frecuencia de radio» con
advertencias claras de que no es privado), planificado para la Fase 2.

> **Estado:** **Fase 2 en curso (F2.2 siguiente)** — versión interna `0.0.2+2` (no distribuible todavía; el
> `applicationId` definitivo y la firma de release están pospuestos hasta el final del proyecto, DP-002).
>
> - **Fase 0** (decisiones, spikes y protocolo v1): ✅ completada.
> - **Fase 1 / MVP local P0** (F1.1–F1.9): ✅ implementada y validada en dos dispositivos Android sin Internet.
> - **Fase 2 / Control social seguro P1**: 🟡 **F2.1** (preferencias de escucha y consentimiento) ✅ completada y
>   validada en hardware real; pendientes F2.2–F2.7.
>
> Seguimiento vivo en [`PROJECT_STATUS.md`](PROJECT_STATUS.md) y plan completo en [`ROADMAP.md`](ROADMAP.md).

## Qué funciona hoy

- **Emparejamiento mutuo offline (QR + SAS):** intercambio en red local sin Internet mediante código QR
  (`FLAG_SECURE`) y verificación mutua de código de seguridad de 15 dígitos (`Noise_IKpsk1`).
- **Descubrimiento LAN y presencia privada:** anuncio y descubrimiento mDNS/DNS-SD nativo (`_neartalk._tcp`) con
  nombres efímeros sin registros TXT, sondeo autenticado bilateral (`Noise_KK`) y aviso ante posible aislamiento de
  clientes Wi-Fi.
- **Voz *push-to-talk* 1:1 en vivo y efímera:** audio Opus (24 kbps CBR con relleno a tamaño constante, FEC en banda,
  *jitter buffer* adaptativo y PLC) sobre UDP cifrado (ChaCha20-Poly1305 con ventana anti-replay), límite de 60 s
  aplicado en ambos extremos, visualización reactiva al nivel de voz en emisión y recepción, y alternativa accesible
  *toca para hablar* con TalkBack. **Cero persistencia de audio** en disco y sin controles de grabación ni
  reproducción diferida.
- **Soberanía del receptor:** estados `Disponible`, `Solo favoritos`, `No molestar` (sin excepciones) y
  `Desconectado`; respeto al *No molestar* del sistema y corte automático durante llamadas telefónicas o VoIP;
  bloqueo inmediato (indistinguible de *No disponible* para el emisor) y desemparejamiento revocable con fallo
  cerrado.
- **Preferencias de escucha y pantalla bloqueada (F2.1):** consentimiento explícito tras emparejar, listas
  «Escuchar siempre» y «Preguntar siempre» en *Ajustes de voz*, y recepción en modo *solo aviso* por defecto con la
  pantalla bloqueada respetando el ajuste de privacidad de notificaciones de Android.
- **Segundo plano en Android:** servicio *foreground* con motor Flutter a nivel de aplicación, notificación
  persistente con acciones rápidas (`No molestar`, `Desconectar`) y detección de paradas agresivas por optimización
  de batería del fabricante (`ApplicationExitInfo`).
- **Identidad y almacén local cifrado:** identidad X25519 y datos locales envueltos con Android Keystore, excluidos
  de copias de seguridad (`allowBackup="false"`, `noBackupFilesDir`) y con bloqueo de captura de audio por otras apps
  (`allowAudioPlaybackCapture="false"`).

## Próximos pasos

Resumen de lo pendiente en [`ROADMAP.md`](ROADMAP.md):

- **F2.2:** rutas de salida de audio (altavoz, auricular, Bluetooth) y foco de audio.
- **F2.3:** Zumbido (*buzz*) con cuotas en ambos extremos y silencio por contacto.
- **F2.4:** bloqueo y silencio rápido desde la notificación durante la recepción.
- **F2.5:** soporte dedicado para hotspot local.
- **F2.6–F2.7:** modo público de emergencia, perfil de audio de emergencia y diagnóstico local.
- **F3.x:** Wi-Fi Direct/Aware, canales y grupos pequeños, relay autoalojable opcional con E2E, iOS y revisión externa
  de seguridad antes de `v1.0.0`.

## Principios

1. Control y consentimiento del receptor.
2. Audio estrictamente efímero.
3. Funciona en local sin Internet, cuentas ni servidor obligatorio.
4. Criptografía con bibliotecas auditadas; la Wi-Fi local no se considera segura.
5. UX minimalista, accesible y social, sin convertirse en una herramienta de acoso.

## Arquitectura y tecnología

- **UI y accesibilidad:** **Flutter** (Dart 3.12+, Flutter 3.44.8+) con **Material 3** y el lenguaje visual
  minimalista *Señal* (tema claro/oscuro, escala de texto al 200 %, TalkBack), sin efectos GPU costosos por defecto.
- **Separación de capas:** núcleo de producto en Dart puro (`lib/core`: política, sesión, protocolo, criptografía,
  transporte); nativo Android solo como borde — **Kotlin** para servicio *foreground*, NSD/mDNS, Keystore y permisos,
  y **C** (`AAudio` + `libopus` 1.6.1 vía `dart:ffi`) para la ruta de audio en tiempo real.
- **Protocolo y seguridad:** [Protocolo NearTalk v1](docs/protocol/v1.md) (rev. 4) sobre `libsodium` 1.0.21
  (`Noise_IKpsk1` / `Noise_KK`; control por TCP y voz Opus de tamaño fijo por UDP con AEAD ChaCha20-Poly1305).
- **Plataforma:** Android 10+ (`minSdk` 29, `compileSdk`/`targetSdk` 36) como plataforma de referencia, sin Google
  Play Services, Firebase ni telemetría; iOS llegará en la Fase 3.

## Empezar

Requisitos: Flutter `>= 3.44.8`, Android SDK (`compileSdk` 36) + NDK, compilador de C con `make` (para compilar
`libsodium` y `libopus`) y, para pruebas reales de red y audio, dos dispositivos Android físicos.

```bash
flutter pub get
tool/check.sh                   # validación completa (guardrails, formato, análisis, tests)
tool/check.sh guardrails        # solo reglas del proyecto (rápido)
flutter run                     # ejecutar en dispositivo
flutter build apk --debug       # compilar APK de depuración
```

> Si la ruta local del repositorio contiene espacios, `flutter test`, `run` y `build` requieren
> `TMPDIR="$HOME/.cache/neartalk-tmp"` (`tool/check.sh` lo configura automáticamente).

Guía completa de entorno y flujo de trabajo en [`CONTRIBUTING.md`](CONTRIBUTING.md); pruebas en dispositivos en
[`docs/testing.md`](docs/testing.md).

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
| [`docs/protocol/v1.md`](docs/protocol/v1.md) | Especificación del protocolo v1 (wire format, Noise, voz) |
| [`docs/adr/`](docs/adr/README.md) | Registro de decisiones arquitectónicas |
| [`docs/requirements.md`](docs/requirements.md) | Análisis de la spec; supuestos, preguntas, decisiones y riesgos |
| [`docs/threat-model.md`](docs/threat-model.md) | Modelo de amenazas y controles |
| [`docs/testing.md`](docs/testing.md) | Estrategia de pruebas y validación en dispositivos |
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
