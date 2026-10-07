# Spike F0.2 — descubrimiento LAN y planos de control/media

Prototipo **desechable** para cerrar [ADR-0007](../../docs/adr/0007-lan-transport-discovery.md). No es código de
producto: no sigue la arquitectura de `lib/`, no pasa por `tool/check.sh` y se elimina cuando el ADR se acepte
(`RULES.md` §10).

## Qué mide

En cada dispositivo, contra cada otro dispositivo que ejecute el spike en la misma red:

| Medición | Cómo |
|---|---|
| Descubrimiento NSD (mDNS/DNS-SD) | `NsdManager` nativo, servicio `_ntspike._tcp`, nombre aleatorio por arranque. N rondas: parar y reiniciar el descubrimiento y medir hasta resolver host/puerto de cada par |
| Descubrimiento por baliza UDP | Broadcast a `255.255.255.255:45454` cada 1 s con `NTSPIKE1 <instancia> <puerto TCP>`; mismo cronómetro por ronda |
| Plano de control (TCP) | Tiempo de conexión, `HELLO` (intercambio del puerto UDP) y 20 `PING`/`PONG` con `TCP_NODELAY` |
| Plano de media (UDP) | 250 paquetes de 80 bytes cada 20 ms (5 s, tamaño y ritmo de frames de voz), eco del par: pérdida, RTT y jitter |

Privacidad (OQ-004): el anuncio solo contiene un nombre aleatorio que cambia en cada arranque y el puerto; no hay
registros TXT ni identidad. La dirección IP y la MAC (aleatorizada por red en Android 10+) siguen siendo visibles
para la LAN: es inherente a cualquier transporte local.

## Notas de dispositivos

- La app enciende la pantalla al arrancar, se muestra sobre la pantalla de bloqueo y la mantiene encendida
  (`FLAG_KEEP_SCREEN_ON`), así que las pruebas no necesitan a nadie delante del teléfono.
- `adb shell svc power stayon` deja de aplicar mientras `dumpsys battery unplug` simula batería, y MIUI rechaza
  `settings put system screen_off_timeout` (`WRITE_SETTINGS`) e `input keyevent` (`INJECT_EVENTS`) desde el shell.

## Ejecutar

Requisitos: ≥ 2 dispositivos conectados por `adb` (`docs/testing.md` §7), desbloqueados y en la misma Wi-Fi.

```bash
spikes/lan/run.sh            # 20 rondas (≈ 4–5 min)
ROUNDS=5 spikes/lan/run.sh   # prueba rápida
MULTICAST_LOCK=false spikes/lan/run.sh   # NSD sin MulticastLock de la app
BEACON=false spikes/lan/run.sh           # solo NSD, sin baliza broadcast
```

El script compila en modo `profile`, instala, arranca en todos a la vez, espera los resúmenes (`NTSPIKE {...}` en
logcat), imprime una tabla y guarda el JSON crudo en `spikes/lan/results/` (ignorado por git). La app también
muestra el registro en pantalla y tiene un botón para repetir.

Verificado en host (sin dispositivos): `flutter test` ejecuta dos instancias en un mismo proceso con NSD simulado
sobre loopback; TCP y UDP funcionan (0 % de pérdida). La baliza broadcast no puede verificarse en el host de
desarrollo porque no devuelve broadcasts a sí mismo; se valida en la LAN real.

## Experimentos que completan F0.2

1. **Red doméstica** (la de depuración inalámbrica): `run.sh` con todos los dispositivos.
2. **Router sin Internet:** conectar dispositivos y máquina a un router sin salida; repetir.
3. **Hotspot de uno de los teléfonos** (FR-011): los demás conectados al hotspot; repetir. Con los dispositivos por
   USB, `adb` no se pierde al cambiar de red. Hay que activarlo **a mano**: MagicOS (HONOR) bloquea
   `cmd wifi start-softap` y MIUI (Android 12) no lo ofrece. Un dispositivo **sin SIM** como punto de acceso sirve a la
   vez como "red sin Internet" (experimento 2). Pasos: activar *Zona Wi-Fi portátil* en el anfitrión, conectar el
   otro dispositivo desde sus ajustes de Wi-Fi, `ROUNDS=20 spikes/lan/run.sh`, y volver ambos a la red habitual.
4. **Aislamiento de clientes** (R-005): en una red con aislamiento, anotar qué falla (descubrimiento, TCP, UDP) y
   qué ve la persona usuaria (la app avisa si no encuentra pares).
5. **Tercer dispositivo no emparejado:** comprobar en su registro que solo ve nombres `nt-xxxxxxxx` que cambian al
   reiniciar el spike en los demás.
6. **Batería (1 h):** compilar e instalar con `--dart-define=ROUNDS=1 --dart-define=MULTICAST_LOCK=false
   --dart-define=BEACON=false` (lo que usará el producto: solo NSD); en cada dispositivo
   `adb shell dumpsys batterystats --reset`, `adb shell dumpsys battery unplug` (simula batería sin desconectar
   `adb`) y `am start`; tras 60 min, `adb shell dumpsys batterystats` y `adb shell dumpsys battery reset`. El coste
   de la app es la línea `UID u0aNNN` de "Estimated power use (mAh)": son estimaciones del perfil de energía del
   fabricante, no medidas (con USB conectado la descarga real es 0).
7. **Android 16, protección de red local (R-017):**
   `adb shell am compat enable RESTRICT_LOCAL_NETWORK org.neartalk.spike.lan_spike`, repetir sin y con el permiso
   (botón "Nearby Wi-Fi permission"); revertir con `compat reset`.

Resultados → tabla en ADR-0007 (dispositivos, red, p50/p95 por método, pérdida UDP, observaciones) y entrada en
`PROJECT_STATUS.md`.
