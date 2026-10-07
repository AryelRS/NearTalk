# ADR-0003: Material 3 + diseño minimalista + prohibición de efectos GPU costosos

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto
- **Relacionado:** `design.md`, `RULES.md` §5 y §7, NFR-D01, NFR-D03, AS-009, R-012

## Contexto

NearTalk debe sentirse inmediato (PTT), funcionar en dispositivos modestos (emergencias, gama baja) y mantener
el servicio en segundo plano con poca batería. La UI debe tener identidad propia sin depender de decoración.

## Opciones consideradas

1. **Material 3 por defecto sin personalizar** — rápido; identidad genérica.
2. **Sistema visual totalmente propio** — identidad fuerte; reimplementa accesibilidad, estados y adaptabilidad.
3. **Material 3 como base + capa minimalista propia** — componentes, accesibilidad y adaptabilidad de M3; identidad
   vía tokens, color semilla, forma, jerarquía y unos pocos componentes propios (PTT, estado de recepción, banda
   de emergencia).

## Decisión

Opción 3, con estas reglas de proyecto:

> Material 3 es la base visual del proyecto.
> La interfaz utiliza un lenguaje minimalista personalizado.
> Los efectos GPU costosos están prohibidos por defecto.
> Cualquier excepción debe justificarse, medirse y documentarse.

- Prohibidos por defecto: `BackdropFilter`/blur, `ImageFilter`, `ShaderMask`, shaders propios, `ColorFiltered`,
  `ClipPath`, `saveLayer`, widget `Opacity`, `BoxShadow` propios, gradientes animados, partículas, animaciones
  decorativas continuas.
- `InkSparkle` (splash por defecto de M3 en Android, basado en shader) se sustituye por `InkRipple`.
- Superficies tonales (`surfaceContainer*`) en lugar de sombras.
- Sin *dynamic color* por defecto (AS-009).
- Sin fuentes descargadas en tiempo de ejecución (privacidad y offline): fuente del sistema.

## Consecuencias

- `tool/check.sh` falla si aparecen APIs prohibidas fuera de `tool/gpu_allowlist.txt`.
- Una excepción requiere: justificación UX, zona acotada (`RepaintBoundary`), medición en dispositivo real con
  DevTools, ADR propio y entrada en la allowlist (proceso en `design.md` §8).
- Los colores de estado tienen contraste verificado por test (`test/app/theme/status_colors_test.dart`).

## Validación

Presupuesto de frames de `docs/performance-budget.md` §3 en el dispositivo de referencia, medido en F1.9.
