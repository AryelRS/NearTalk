# ADR-0014: `notify_only` como comportamiento por defecto con pantalla bloqueada

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto (DP-005)
- **Relacionado:** spec §2, §5 (`locked_screen_output`), §12, §13, INV-001, INV-003, INV-008, OQ-002, ADR-0002, ADR-0009, R-001, R-003

## Contexto

La spec permite por contacto `locked_screen_output: speaker | notify_only | block` y propone `notify_only` como
valor inicial. Hay que fijar el valor por defecto y su significado operativo.

## Decisión

Con la pantalla bloqueada, el valor por defecto para todo contacto es **`notify_only`**: NearTalk **notifica** la
transmisión entrante y **no reproduce** audio automáticamente. `speaker` (reproducir con pantalla bloqueada) solo
se activa por contacto, de forma explícita, tras explicar quién podrá sonar y cómo desactivarlo (spec §13).
`block` descarta sin notificar.

Semántica de `notify_only` (mecanismo de protocolo cerrado en F0.6: el receptor responde `TX_ACCEPT` y descarta los
frames antes de decodificar, `docs/protocol/v1.md` §8.2; la prueba en dispositivo queda para F2.1, OQ-002):

1. Llega una solicitud de sesión de un contacto permitido mientras la pantalla está bloqueada.
2. Se muestra una notificación **en vivo** ("Un contacto quiere hablar"; el nombre solo con la pantalla
   desbloqueada, OQ-009) con acciones `Escuchar`, `No molestar`, `Bloquear`.
3. Los frames de audio que lleguen mientras tanto se **descartan antes de decodificar**: nunca se almacenan para
   reproducirlos después (INV-001).
4. Si la persona desbloquea o pulsa `Escuchar` durante la transmisión, la reproducción empieza **desde ese
   instante** (en vivo, sin recuperar lo anterior).
5. Al terminar la transmisión, la notificación desaparece. No queda rastro de "mensaje perdido" (spec §7).
6. El emisor ve los mismos estados genéricos que siempre; no se le revela que el receptor tiene la pantalla bloqueada.

## Perspectivas

| Perspectiva | Efecto |
|---|---|
| **Privacidad** | Nadie alrededor de un teléfono bloqueado oye una voz inesperada; la notificación no revela el contacto en la pantalla de bloqueo; nada se guarda. |
| **UX** | El receptor decide si escucha; reduce interrupciones y el potencial de acoso (spec §20, pregunta 4). Coste aceptado: se pierde lo dicho antes de desbloquear (coherente con el modelo de radio). |
| **Ejecución en background** | Con la app en segundo plano, la ruta por defecto es: mantener escucha de solicitudes de sesión, evaluar política y publicar una notificación. No hay decodificación ni reproducción de audio en el caso por defecto. |
| **Servicios foreground** | El servicio necesita mantener la red y notificar; el tipo `mediaPlayback` solo se requiere cuando hay reproducción real (pantalla desbloqueada o contactos `speaker`). Esto reduce la superficie de políticas de Android 14+ y de Google Play (R-003); el tipo exacto se decide en F0.4. |
| **Dispositivo bloqueado** | Pantalla bloqueada + `notify_only` nunca enciende el altavoz. La notificación persistente de presencia (INV-008) sigue visible. Si el sistema no permite notificar con fiabilidad, se degrada a recepción solo en primer plano y se comunica (spec §12). |

## Consecuencias

- `ContactPolicy.lockedScreen` tiene `notifyOnly` como valor por defecto (`design.md` §13.1).
- La tabla de política (`architecture.md` §10, paso 7) y sus tests cubren las tres opciones.
- La pantalla de ajustes de un contacto incluye la explicación previa para habilitar `speaker`.

## Erratas

**2026-10-19, DP-017 y DP-018 (aprobadas por el propietario).** Prevalecen sobre la sección «Decisión»:

- **Punto 2 (acciones de la notificación).** Con la pantalla bloqueada, `No molestar` funciona sin desbloquear y
  `Bloquear` exige desbloquear: `setAuthenticationRequired` en API 31+, y en API 29–30 se ignora con el keyguard
  puesto (T-42). `Escuchar` solo aparece cuando la voz no suena sola y no exige desbloquear (AS-024).
- **Punto 4 (desbloquear).** Desbloquear solo une la reproducción en vivo de un contacto con `live_voice: allow`.
  Con `ask_or_block` hace falta `Escuchar`, porque «Preguntar» promete preguntar antes de sonar (T-43).
- **Valor inicial y `speaker`.** El valor almacenado al emparejar sigue siendo el conservador de spec §5
  (`notify_only`). Al terminar un emparejamiento la app pregunta, tras la explicación de spec §13, si escuchar
  siempre a ese contacto también con la pantalla bloqueada, con «Sí» preseleccionado. «Sí» fija
  `live_voice: allow` + `speaker`; «No» deja `ask_or_block` + `notify_only`. En Ajustes, las listas
  «Escuchar siempre» y «Preguntar siempre» (independientes de Favoritos) cambian esos valores por contacto. Así,
  `speaker` se activa de forma explícita, como exige esta ADR, y se cumple INV-006. Implementación en F2.1.

## Validación

F2.1: tests de política para las tres opciones; prueba en dispositivo bloqueado de que con `notify_only` no hay
salida de audio y la notificación desaparece al terminar la transmisión.

## Errata 2026-10-20 — DP-019

El propietario solicita identificar al contacto tanto al pedir permiso como durante la recepción activa, incluida la pantalla bloqueada. Se elimina la redacción manual al apagarse la pantalla. La notificación conserva VISIBILITY_PRIVATE y una versión pública sin identidad: Android decide cuál mostrar según el ajuste de contenido sensible. Si ese contenido está permitido, personas cercanas pueden ver el nombre local; es la contrapartida aceptada por el propietario. La versión pública distingue una solicitud de la voz que ya suena. Escuchar sigue disponible cuando hace falta autorizar o activar audio; no se añade si ya está sonando. Bloquear continúa requiriendo autenticación. Sustituye únicamente la política anterior de ocultar siempre el nombre.
