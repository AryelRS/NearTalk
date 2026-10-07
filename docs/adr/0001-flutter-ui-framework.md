# ADR-0001: Flutter como framework de la aplicación

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto
- **Relacionado:** spec §10 (INC-001), AS-001, ADR-0002, ADR-0003

## Contexto

La spec §10 dibuja la UI con Jetpack Compose y módulos Android nativos. El propietario decidió desarrollar
NearTalk con Flutter. Android es la plataforma de referencia; iOS es una fase posterior (spec §2, §18 F3).

## Opciones consideradas

1. **Kotlin + Jetpack Compose** (spec original) — máximo acceso a APIs Android; cero código compartible con iOS.
2. **Flutter** — UI y lógica de producto compartibles con iOS; requiere código nativo para audio en tiempo real,
   servicio foreground y APIs de red específicas.
3. **Kotlin Multiplatform** — lógica compartida, UI nativa por plataforma; mayor coste de UI.

## Decisión

Flutter (canal stable, mínimo 3.44.8) con Material 3. El código específico de Android se escribe en Kotlin (y
C/C++ vía NDK si el audio lo requiere) detrás de puentes tipados (ADR-0002).

## Consecuencias

- La lógica de producto (política, sesión, protocolo) se escribe una vez en Dart y se prueba en host.
- Hacen falta puentes de plataforma para audio, servicio foreground, NSD y Keystore.
- La spec §10 se lee con esta sustitución; no se modifica el archivo de la spec.
- NFR-005 se cumple: Flutter es FOSS (BSD-3) y no requiere servicios propietarios.

## Validación

Spikes F0.2–F0.4 demuestran que Flutter + bordes nativos cumplen latencia y recepción en segundo plano.
