# ADR-0004: MVVM con `ChangeNotifier`, DI manual y `Navigator`

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura
- **Relacionado:** `architecture.md` §6–7, `RULES.md` §4 y §6

## Contexto

NearTalk tiene ~8–10 pantallas, estado compartido moderado (estado de recepción, sesiones, presencia, contactos)
y un núcleo que emite eventos. Hay que elegir gestión de estado, inyección de dependencias y navegación sin
sobrearquitectura y con pocas dependencias.

## Opciones consideradas

1. **Riverpod / BLoC** — populares y potentes (y recomendados por la guía de Flutter de `ui-ux-pro-max`); añaden
   dependencia, generación de código o conceptos extra que no hacen falta a esta escala.
2. **`provider` solo para DI** — patrón de la guía oficial; una dependencia pequeña.
3. **Built-ins: `ChangeNotifier`/`ValueNotifier` + `ListenableBuilder` + DI por constructor** — cero dependencias;
   explícito; suficiente para la escala prevista.
4. **Navegación:** `go_router` (declarativa, deep links) vs. `Navigator` (built-in).

## Decisión

- MVVM según la guía oficial de arquitectura de Flutter con built-ins (opción 3).
- DI manual: `main.dart` crea `AppDependencies` y lo pasa hacia abajo; las rutas construyen ViewModels.
- `Navigator` con rutas declaradas en `lib/app/routes.dart` y argumentos tipados; `PopScope` para back predictivo.
- `Result<T>` sellado para errores esperados (`architecture.md` §11).

## Consecuencias

- Sin dependencias de estado ni navegación; menos superficie de supply chain.
- Más código explícito al cablear dependencias; aceptable a esta escala.
- Revisar si: (a) el cableado manual supera ~15 dependencias por pantalla o se repite en muchos sitios → evaluar
  `provider` solo para DI; (b) aparecen deep links (p. ej. invitaciones de F3) → evaluar `go_router`. Cualquiera de
  los dos cambios requiere un ADR que reemplace este.

## Validación

F1.1 implementa shell, rutas y un ViewModel de ejemplo con tests; si el patrón resulta forzado, se reabre antes de F1.2.
