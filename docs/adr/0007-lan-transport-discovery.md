# ADR-0007: Transporte LAN y descubrimiento

- **Estado:** Proposed — resultados en dispositivos reales a favor de la propuesta; faltan batería, aislamiento de
  clientes, tercer dispositivo y Android 16 (ver "Pendiente para aceptar")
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
- Ejecutado en el laboratorio el 2026-10-07 (resultados abajo).

## Resultados en dispositivos (2026-10-07)

Dispositivos: Xiaomi Redmi Note 9S (Android 12) y HONOR ELN-W09 (Android 13), conectados por USB. 20 rondas de
descubrimiento por dirección; 20 `PING` TCP y 250 paquetes UDP de 80 bytes cada 20 ms por enlace. Tiempos en ms.

**Router doméstico** (5 GHz, con Internet):

| Dirección | NSD p50 / p95 / máx | Baliza p50 / p95 / máx | TCP RTT p50 / p95 | UDP pérdida · RTT p50 / p95 / máx · jitter |
|---|---|---|---|---|
| Redmi → HONOR | 10 / 12 / 23 (20/20) | 690 / 722 / 2640 (20/20) | 5,6 / 9,0 | 0 % · 6,2 / 8,0 / 9,9 · 0,8 |
| HONOR → Redmi | 19 / 345 / 395 (20/20) | 682 / 731 / 1869 (20/20) | 5,7 / 7,7 | 0 % · 6,0 / 7,9 / 9,7 · 1,0 |

**Hotspot de la HONOR sin SIM, sin Internet** (cubre FR-011 y el criterio "router sin Internet"):

| Dirección | NSD p50 / p95 / máx | Baliza | TCP RTT p50 / p95 | UDP pérdida · RTT p50 / p95 / máx · jitter |
|---|---|---|---|---|
| Redmi → HONOR | 34 / 39 / 1788 (20/20) | 0/20 | 3,1 / 13,7 | 0 % · 5,5 / 72 / 132 · 8,5 |
| HONOR → Redmi | 22 / 29 / 147 (20/20) | 0/20 | 3,6 / 7,2 | 0 % · 6,5 / 79 / 145 · 9,5 |

Hallazgos:

1. **NSD (mDNS) cumple el criterio** (< 3 s en el 95 % de 20 intentos) en router y en red sin Internet: 80/80
   rondas, peor caso 1,8 s. La ronda 1 (par recién registrado) tardó 23–395 ms.
2. **La baliza broadcast se descarta:** cola de hasta 2,6 s en el router y **0/40 en hotspot**: en el anfitrión del
   hotspot sin enlace de subida no hay ruta por defecto y `255.255.255.255` falla con `ENETUNREACH` (errno 101).
3. **Primera conexión TCP ≈ 214 ms** en ambos sentidos (despertar del ahorro de energía Wi-Fi + ARP), frente a
   ~6 ms después. Impacto en F0.6/F1.6: abrir el plano de control al entrar en la conversación con un contacto (o al
   empezar a pulsar) y medir en F0.3 el tiempo "pulsar → Hablando" (presupuesto ≤ 500 ms).
4. **UDP sin pérdidas** (1000 paquetes). En router la cola es baja (p95 ≤ 8 ms); en hotspot la cola crece (p95
   72–79 ms, máx 145 ms, jitter ≈ 9 ms): el jitter buffer adaptativo (ADR-0008) debe absorber ≥ 80 ms en hotspot.
5. ROMs: MagicOS bloquea `cmd wifi start-softap` y MIUI no lo ofrece (el hotspot se activa a mano); MIUI rechaza
   eventos de teclado inyectados. Una app en la pantalla de bloqueo siguió midiendo.

**Decisión recomendada:** `NsdManager` nativo con nombre aleatorio sin TXT; TCP para control y UDP para media; el
hotspot usa la misma implementación (FR-011 viable sin código específico).

**Pendiente para aceptar:** batería de 1 h con descubrimiento continuo (la primera medición se invalidó al cambiar
de red a mitad); red con aislamiento de clientes; tercer dispositivo para la prueba de privacidad; un dispositivo
Android 16 para la protección de red local (R-017).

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
