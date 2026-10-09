# ADR-0007: Transporte LAN y descubrimiento

- **Estado:** Accepted (2026-10-07) — criterios de F0.2 cumplidos en tres dispositivos reales; aislamiento de
  clientes aceptado como riesgo residual y prueba de Android 16 aplazada a la subida de `targetSdk` 37 (ver
  "Seguimiento")
- **Fecha:** 2026-10-06 (propuesta) · 2026-10-07 (aceptación)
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

## Decisión

- **Descubrimiento:** `NsdManager` nativo, tipo de servicio genérico, nombre aleatorio por arranque, sin registros
  TXT. Reconocimiento del contacto por handshake autenticado (ver "Análisis de OQ-004"). La baliza UDP broadcast se
  descarta.
- **Sin tráfico periódico propio en `AVAILABLE`** (balizas, keepalives): un paquete por segundo costó ~7 veces más
  energía que NSD en la HONOR (ver "Batería"). La presencia la mantiene el mDNS del sistema.
- **`MulticastLock`:** la app no lo toma en API ≥ 33, donde `NsdService` lo mantiene mientras hay un descubrimiento
  activo. En API 29–32 queda por verificar en F0.4 (ver "Descubrimiento sin `MulticastLock`").
- **Planos:** TCP para control + UDP para voz, ambos con el canal seguro de ADR-0006 encima. El plano de control se
  abre al entrar en la conversación con un contacto (la primera conexión TCP tarda ~210 ms).
- Interfaz Dart `Transport` con implementación LAN y doble en memoria para tests; hotspot = misma implementación.
- Ciclo de vida del anuncio: desregistrar al pasar a `OFFLINE` o cerrar, ignorar direcciones propias y tratar
  `ECONNREFUSED` como par ausente (hallazgo 6).
- Aislamiento de clientes / mDNS bloqueado (R-005): aviso tras ~10 s sin pares (ver "Aislamiento de clientes").

## Criterios de salida de F0.2

- ✅ Dos dispositivos en router sin Internet se descubren en < 3 s en el 95 % de 20 intentos (hotspot sin Internet:
  40/40, peor caso 1,8 s).
- ✅ Un tercer dispositivo no emparejado no puede asociar el anuncio a una identidad (hallazgo 7).
- ✅ Medición de batería del descubrimiento continuo durante 1 h (ver "Batería").
- ✅ Comportamiento documentado en un router con aislamiento de clientes (sin red de prueba; riesgo residual aceptado).

## Spike

`spikes/lan/` comparaba `NsdManager` con una baliza UDP broadcast y medía TCP (control) y UDP (media) entre todos los
dispositivos que lo ejecutaban, con `run.sh` para instalar y recoger resultados en todos los dispositivos `adb` a la
vez. Se eliminó al aceptar este ADR (`RULES.md` §10); se recupera con `git checkout e75395f -- spikes/lan`. Su
`README.md` describe los experimentos, incluido el de Android 16 (experimento 7) y el de batería (experimento 6).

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

**Router doméstico con 3 dispositivos** (se suma un HUAWEI LMR-LX9, Android 12; todos anuncian y descubren a la vez):

| Dirección | NSD p50 / p95 / máx | Baliza p50 / p95 / máx | TCP RTT p50 / p95 | UDP pérdida · RTT p50 / p95 / máx · jitter |
|---|---|---|---|---|
| Redmi → HUAWEI | 35 / 285 / 352 (20/20) | 686 / 970 / 2632 (20/20) | 9,9 / 18,3 | 0 % · 9,3 / 17,3 / 28,7 · 2,1 |
| Redmi → HONOR | 51 / 301 / 372 (20/20) | 477 / 761 / 1524 (20/20) | 6,8 / 9,2 | 0 % · 8,6 / 11,5 / 25,2 · 1,4 |
| HUAWEI → Redmi | 30 / 35 / 83 (20/20) | 702 / 719 / 1139 (20/20) | 8,0 / 11,5 | 0 % · 8,8 / 18,6 / 32,0 · 2,3 |
| HUAWEI → HONOR | 47 / 56 / 91 (20/20) | 604 / 1139 / 1619 (20/20) | 6,7 / 8,9 | 0 % · 8,4 / 11,5 / 25,6 · 1,6 |
| HONOR → HUAWEI | (resumen truncado por logcat) | — | 7,5 / 9,4 | 0 % · 8,2 / 10,8 / 11,7 · 1,1 |
| HONOR → Redmi | (resumen truncado por logcat) | — | 8,8 / 11,6 | 0 % · 10,0 / 13,1 / 14,6 · 1,6 |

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
   eventos de teclado inyectados; HarmonyOS/EMUI (HUAWEI) pide confirmación en pantalla para cada `adb install`. Una
   app en la pantalla de bloqueo siguió midiendo.
6. **Registro fantasma (observado una vez, no reproducido):** tras cambiar de red con el servicio registrado y
   reinstalar la app, la HONOR siguió viendo su propio nombre anterior apuntando a su IP (conexión rechazada). Un
   `force-stop` simple no lo reproduce y el nombre no se anunció a otros dispositivos. Mitigación en producto:
   desregistrar explícitamente al pasar a `OFFLINE` o cerrar, ignorar direcciones propias y tratar `ECONNREFUSED`
   como par ausente.
7. **Privacidad del anuncio (OQ-004):** cualquier dispositivo de la LAN solo ve `nt-<8 hex>` sin registros TXT; el
   nombre cambia en cada arranque (la HONOR usó cinco nombres distintos en cinco arranques). Siguen visibles la IP
   y la MAC (aleatorizada por red desde Android 10) mientras dura la sesión de red: riesgo residual inherente.

**Aislamiento de clientes (R-005):** el laboratorio no tiene una red con aislamiento. Comportamiento esperado e
inevitable: el punto de acceso descarta el tráfico entre clientes, así que no hay descubrimiento ni conexión. No se
puede distinguir con certeza de "no hay pares", por lo que la app (F1.5) mostrará tras ~10 s sin pares en una red
con salida a Internet: "Si hay otros teléfonos en esta red y no aparecen, puede que la red bloquee la comunicación
entre dispositivos; prueba con una zona Wi-Fi portátil". Riesgo residual aceptado.

**Android 16+ (R-017):** ningún dispositivo del laboratorio tiene Android 16; la prueba de `RESTRICT_LOCAL_NETWORK`
se hace antes de subir `targetSdk` a 37 (requisito para ese cambio, no para este ADR).

## Descubrimiento sin `MulticastLock` (2026-10-07)

Spike con `MULTICAST_LOCK=false BEACON=false`, router doméstico, 20 rondas, pantallas encendidas:

| Dirección | NSD p50 / p95 / máx | TCP RTT p50 / p95 | UDP pérdida · RTT p50 / p95 |
|---|---|---|---|
| Redmi → HONOR | 22 / 27 / 7708 (20/20) | 7,3 / 8,2 | 0 % · 8,2 / 10,6 |
| HONOR → Redmi | 24 / 29 / 450 (20/20) | 7,7 / 9,7 | 0 % · 7,8 / 10,7 |

- El criterio se cumple (al menos 19 de 20 rondas < 3 s en cada sentido); una ronda tardó 7,7 s.
- `dumpsys wifi` muestra quién desactiva el filtro multicast: en la HONOR (Android 13), `NsdService` (UID 1000) toma
  un `MulticastLock` mientras la app descubre y lo suelta al parar. En el Redmi (Android 12), Google Play Services
  (`mdns-android`) mantiene uno permanente, así que la prueba **no demuestra** que API 29–32 funcione sin lock en un
  dispositivo sin servicios de Google (relevante para quien instale desde F-Droid). Se verifica en F0.4.

## Batería (2026-10-07)

Método (experimento 6 del spike): `dumpsys battery unplug` simula batería sin desconectar `adb`, y se leen los
valores de "Estimated power use" de `batterystats`. Son estimaciones del perfil de energía de cada fabricante, no
mediciones (con USB conectado la descarga real es 0), y la HONOR no asigna energía a la CPU: sirven para comparar
órdenes de magnitud.

| Escenario | Redmi Note 9S (5077 mAh) | HONOR ELN-W09 (6506 mAh) |
|---|---|---|
| **Solo NSD**, sin `MulticastLock` de la app, app visible con pantalla encendida, 1 h | app 0,13 mAh (pantalla 178 mAh) | app 1,8 mAh (pantalla 107 mAh) |
| NSD + baliza 1 Hz + `MulticastLock`, pantalla apagada desde el minuto ~1,5, 1 h | app 0,52 mAh; el sistema bloqueó la red de la app (`EPERM`) ~40 s después de apagarse la pantalla | app 13,2 mAh, casi todo Wi-Fi (~4150 paquetes enviados) |
| Igual, 8 h 21 min con pantalla apagada | app 0,10 mAh; CPU despierta solo 22 min | app 4,5 mAh; la app casi no se ejecutó (9 s de CPU, 1304 paquetes) |

1. Con solo NSD, el coste de la app es despreciable frente a la pantalla (≤ 1,8 mAh/h, < 0,03 % de batería por
   hora). El trabajo de mDNS lo hace el sistema y `batterystats` lo reparte entre UIDs del sistema, así que no se
   puede aislar: el coste total en segundo plano se mide en F0.4 (`docs/performance-budget.md` §5).
2. Lo caro es el tráfico periódico de la app: la baliza de 1 Hz costó ~13 mAh/h en la HONOR, unas 7 veces lo de NSD.
   De ahí la regla "sin tráfico periódico propio en `AVAILABLE`".
3. Sin servicio foreground la app no trabaja en segundo plano: el Redmi suspende la CPU y bloquea la red de la app al
   apagar la pantalla, y MagicOS congela el proceso. Confirma el servicio foreground de ADR-0002 (F0.4, R-001, R-004).

## Seguimiento

- **F0.4 (2026-10-07, ADR-0002):** con la pantalla apagada y el servicio en primer plano, la HONOR (API 33) siguió
  siendo descubrible por NSD, también en Doze profundo; el Redmi (API 31, MIUI) no: 0/1 sin lock y 1/3 con el
  `MulticastLock` del receptor. El unicast a su IP sí lo despierta (7/7). **Consecuencia:** guardar la última
  dirección de cada contacto, intentar primero el unicast y usar NSD para refrescarla (F1.5). Pendiente: un
  dispositivo sin servicios de Google. La batería en `AVAILABLE` se midió en F0.4 (ADR-0002).
- **Antes de subir `targetSdk` a 37:** experimento 7 del spike (Android 16, `RESTRICT_LOCAL_NETWORK`) en un
  dispositivo con Android 16 (R-017).
- **F1.5:** implementación de producto (puente Pigeon, `Transport`, aviso de aislamiento).
- **ADR-0008:** el jitter buffer debe absorber ≥ 80 ms en hotspot (hallazgo 4).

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
comportamiento en Android 16 con `RESTRICT_LOCAL_NETWORK` (experimento 7; ver "Spike" para recuperarlo).
