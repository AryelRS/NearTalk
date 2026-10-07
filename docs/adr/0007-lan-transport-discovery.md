# ADR-0007: Transporte LAN y descubrimiento

- **Estado:** Proposed
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura
- **Relacionado:** spec §9, FR-002, FR-011, INV-004, OQ-004, R-005, DP-008

## Contexto

FR-002 exige descubrir pares emparejados en la misma LAN sin Internet. La presencia no debe exponer identidades
a terceros (spec §9). El protocolo de sesión debe ser independiente del transporte.

## Opciones a evaluar

- **Descubrimiento:** `NsdManager` de Android vía Pigeon vs. paquete Dart `multicast_dns` (requiere
  `MulticastLock` nativo y tiene problemas conocidos en Android) vs. difusión UDP propia.
- **Planos:** TCP para control + UDP para voz (patrón SIP/RTP) vs. un único socket UDP con fiabilidad propia
  para control.
- **Privacidad de presencia (OQ-004):** nombre de servicio aleatorio por arranque/rotativo; reconocimiento por
  handshake autenticado o etiqueta derivada de secreto por par con rotación temporal.

## Propuesta inicial

- `NsdManager` nativo, tipo de servicio genérico, nombre aleatorio rotativo, sin datos identificables en TXT.
- TCP (control) + UDP (voz), ambos con el canal seguro de ADR-0006 encima.
- Interfaz Dart `Transport` con implementación LAN y doble en memoria para tests; hotspot = misma implementación.
- Detección y explicación de aislamiento de clientes / mDNS bloqueado (R-005).

## Criterios de salida de F0.2

- Dos dispositivos en router sin Internet se descubren en < 3 s en el 95 % de 20 intentos.
- Un tercer dispositivo no emparejado no puede asociar el anuncio a una identidad.
- Medición de batería del descubrimiento continuo durante 1 h.
- Comportamiento documentado en un router con aislamiento de clientes.
