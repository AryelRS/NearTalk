# ADR-0007: Transporte LAN y descubrimiento

- **Estado:** Proposed — spike implementado (`spikes/lan/`), mediciones en dispositivos pendientes
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura
- **Relacionado:** spec §9, FR-002, FR-011, INV-004, OQ-004, R-005, R-017, DP-008, ADR-0002, ADR-0006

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

## Estado del spike (2026-10-06)

- `spikes/lan/` compara `NsdManager` con una baliza UDP broadcast y mide TCP (control) y UDP (media) entre todos
  los dispositivos que lo ejecutan. `spikes/lan/run.sh` lo instala y recoge resultados en todos los dispositivos
  `adb` a la vez; los experimentos están en `spikes/lan/README.md`.
- Verificado en host: dos instancias en un proceso, NSD simulado, sockets reales por loopback → TCP y UDP
  correctos (RTT < 1 ms, 0 % pérdida). La baliza no se puede verificar en el host (no devuelve broadcasts).
- **Pendiente:** ejecutar en el laboratorio (requiere `adb pair` de los dispositivos con la máquina,
  `docs/testing.md` §7) y anotar aquí los resultados.

## Análisis de OQ-004 (presencia privada)

| Opción | Privacidad | Coste | Valoración |
|---|---|---|---|
| Nombre aleatorio rotativo, sin TXT, reconocimiento por **handshake autenticado** (Noise KK/IK) probando las claves de los contactos | Un tercero solo ve un nombre aleatorio; un sondeo no autenticado no revela la clave del respondedor (en KK/IK nunca se transmite) | O(contactos × anuncios) intentos, despreciable a la escala esperada (AS-016); se cachea instancia→contacto mientras el anuncio no cambie | **Recomendada** |
| Etiqueta TXT por contacto = HMAC(clave del par, época) | Revela el número de contactos y permite correlacionar dentro de una época | Bajo | Descartada |
| Etiqueta TXT única derivada de la identidad | Rastreable | Mínimo | Prohibida (spec §9) |

La IP y la MAC (aleatorizada por red desde Android 10) siguen siendo visibles en la LAN; es inherente a cualquier
transporte local y se documenta como riesgo residual. Cierre de OQ-004 junto con ADR-0006 (F0.5).

## Impacto de Android 17 (R-017)

Con `targetSdk` 37, todo el tráfico LAN (TCP/UDP unicast, broadcast, multicast y mDNS) queda bloqueado sin
`ACCESS_LOCAL_NETWORK`. El selector de `NsdManager` (`FLAG_SHOW_PICKER`) no sirve a NearTalk porque necesita
recibir conexiones entrantes de forma persistente: habrá que **pedir el permiso en contexto** y manejar su denegación
(`EPERM` en UDP, timeouts en TCP) como un estado `PermissionDenied` (`design.md` §6). El spike permite probar el
comportamiento en Android 16 con `RESTRICT_LOCAL_NETWORK` (experimento 7 de `spikes/lan/README.md`).
