# ADR-0015: Sesión PTT de v0.1 — estrictamente 1:1 y límite de 60 s

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto (DP-004, DP-007)
- **Relacionado:** spec §6, §19.1, §19.4, FR-003, AS-006, OQ-012, ADR-0008, F0.6, F1.6, F1.7, F2.6

## Contexto

La primera versión debe ser simple y estable, pero los canales públicos de F2 necesitarán audio multiparte. Además,
hay que proteger frente a transmisiones accidentalmente permanentes.

## Decisión

### 1:1 en v0.1 (DP-004)

- Una sesión PTT de v0.1 tiene exactamente **dos participantes emparejados**: un emisor y un receptor.
- F0.6 y F1 **no** implementan audio grupal, mezcla ni arbitraje de turno.
- Para no bloquear F2 sin sobrearquitecturar:
  - El sobre del protocolo identifica `session_id` y emisor en cada mensaje (no se infiere del socket).
  - `SessionManager` gestiona sesiones por `session_id` (un mapa), aunque v0.1 permita una sola activa.
  - El motor de audio expone flujos de reproducción por sesión; v0.1 usa uno.
  - Nada de esto añade interfaces ni clases adicionales: son decisiones de forma de datos.

### Límite de 60 s (DP-007)

- Ajuste local `maxTransmissionSeconds`, valor por defecto **60**, rango permitido 10–120 s.
- **Emisor:** la UI muestra el tiempo restante y corta automáticamente al llegar al límite.
- **Receptor:** aplica su **propio** límite local y cierra la sesión si se supera (AS-006, INV-007); no se
  sincroniza la preferencia entre pares.
- Al expirar (o soltar, o perder red): detener captura/reproducción, liberar foco de audio, wake locks y sockets
  de la sesión, borrar claves de sesión y referencias a buffers (ADR-0005). Mismo camino de cierre en todos los casos.

## Consecuencias

- `SessionManager` tiene un único camino de cierre testeado con reloj falso para expiración, liberación y fallo de red.
- Añadir multiparte en F2 implica ampliar sesión y audio (mezcla/turno), no rehacer el protocolo base.

## Validación

F1.6/F1.7: tests unitarios de expiración en emisor y receptor; prueba en dispositivo de que tras 60 s no quedan
recursos activos (foco de audio liberado, servicio sin sesión, sin archivos).
