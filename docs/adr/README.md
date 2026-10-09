# Architecture Decision Records

Registro de decisiones arquitectónicas de NearTalk. Formato: [`0000-template.md`](0000-template.md).

## Reglas

- Un ADR por decisión significativa: difícil de revertir, afecta a varios módulos, cambia una regla o elige
  una dependencia estructural.
- Numeración secuencial de 4 dígitos; nunca se reutiliza un número.
- Un ADR **Accepted** no se edita en lo sustancial: se crea uno nuevo que lo reemplaza (`Superseded por`).
  Se permiten correcciones de erratas y añadir evidencia de validación.
- Un ADR **Proposed** puede editarse libremente hasta aceptarse.
- Toda excepción a la regla de efectos GPU (`design.md` §8) requiere ADR propio.
- Actualizar este índice y `PROJECT_STATUS.md` en el mismo commit.

## Índice

| ADR | Título | Estado | Cierre previsto |
|---|---|---|---|
| [0001](0001-flutter-ui-framework.md) | Flutter como framework de la aplicación | Accepted | — |
| [0002](0002-dart-core-native-edges.md) | Núcleo en Dart, bordes nativos y un engine de ámbito de aplicación | Accepted (validado en F0.4) | — |
| [0003](0003-material3-minimal-design-gpu-rule.md) | Material 3 + diseño minimalista + prohibición de efectos GPU costosos | Accepted | — |
| [0004](0004-mvvm-manual-di-navigator.md) | MVVM con `ChangeNotifier`, DI manual y `Navigator` | Accepted | — |
| [0005](0005-zero-audio-persistence.md) | Persistencia cero de audio y política de datos locales | Accepted | — |
| [0006](0006-cryptography-and-identity.md) | Criptografía, identidad y emparejamiento (libsodium, Noise KK/IKpsk1) | Accepted (2026-10-07, con condiciones C1–C6) | — |
| [0007](0007-lan-transport-discovery.md) | Transporte LAN y descubrimiento | Accepted | F0.2 |
| [0008](0008-audio-codec-pipeline.md) | Codec y pipeline de audio | Accepted | F0.3 |
| [0009](0009-audio-focus-routing.md) | Foco de audio, rutas de salida y DND del sistema | Proposed | F0.3 / F2.2 |
| [0010](0010-android-api-29-baseline.md) | Android 10 (API 29) como versión mínima | Accepted | — |
| [0011](0011-qr-scanning-flutter-zxing.md) | Escaneo y generación de QR con `flutter_zxing` | Accepted | — |
| [0012](0012-distribution-and-release-signing.md) | Distribución multicanal, identidad de la app y firma de releases | Accepted | — |
| [0013](0013-licensing-and-dco.md) | Licencias GPL-3.0-or-later / MPL-2.0 y contribuciones con DCO | Accepted | — |
| [0014](0014-locked-screen-notify-only.md) | `notify_only` como comportamiento por defecto con pantalla bloqueada | Accepted | — |
| [0015](0015-ptt-session-scope-v0-1.md) | Sesión PTT de v0.1: estrictamente 1:1 y límite de 60 s | Accepted | — |
| [0016](0016-local-store-keystore-wrapped.md) | Almacén local de documentos cifrados con el Android Keystore | Proposed | F1.2 |
