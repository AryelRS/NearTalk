# Diseño técnico y visual de NearTalk

> Sistema visual: **Material 3 + diseño minimalista personalizado** (ADR-0003).
> Código fuente del sistema: [`lib/app/theme/`](lib/app/theme/). Si este documento y el código discrepan,
> manda el código y se corrige el documento en el mismo commit.
> Arquitectura general: [`architecture.md`](architecture.md). Normas: [`RULES.md`](RULES.md) §3, §5, §7, §8.

## 1. Propósito y alcance

Define cómo se ve, se siente y se construye la UI de NearTalk: tokens, tema, componentes, estados de UI,
animación, rendimiento gráfico, adaptabilidad, accesibilidad, estructura de código y contratos entre capas.

## 2. Principios visuales

NearTalk es una herramienta de comunicación en tiempo real, a veces usada en situaciones de estrés. La UI debe ser:

- **Inmediata:** el estado de recepción y el botón PTT se entienden en < 1 s.
- **Honesta:** muestra exactamente lo que pasa (`Conectando`, `Hablando`, `No disponible`, transporte activo);
  nunca simula presencia, entrega ni alcance (spec §9).
- **Tranquila:** sin gamificación, contadores de presión ni "últimos vistos" (spec §13).
- **Ligera:** superficies planas y tonales, sin decoración costosa (§8).
- **Accesible por defecto:** contraste verificado, objetivos ≥ 48 dp, TalkBack, texto hasta 200 % (§11).

**Por qué Material 3:** aporta componentes probados, estados de interacción, accesibilidad, adaptabilidad y un
sistema de color con contraste garantizado. **Por qué minimalista:** la identidad de NearTalk está en la
jerarquía (estado y PTT dominan), la claridad del lenguaje y unos pocos componentes propios, no en efectos.

### 2.1 Lenguaje visual «Señal»

Una radio de bolsillo moderna, no un equipo militar ni retro. Sobre la base M3, tres rasgos dan identidad:

1. **Color de señal.** Un teal-cian de marca (`BrandPalette.signalOnLight`) genera el esquema con la variante
   `vibrant`: cian luminoso sobre superficies teal casi negras en oscuro, teal sobrio en claro. El color de
   señal marca lo que comunica (PTT en reposo, presencia, ondas); al transmitir, el PTT conserva un teal más profundo
   «al aire» (`StatusColors.onAir`), acompañado por barras de voz real y texto, nunca confundible con error.
2. **Ondas.** Anillos concéntricos estáticos (`SignalRings`) rodean lo que emite o informa: el PTT (el anillo
   exterior se vacía con el tiempo restante), los estados vacíos y de resultado (`Beacon`) y la marca en el
   onboarding. Trazos simples: ni capas, ni desenfoque, ni animación continua (§8).
3. **Rótulos de panel.** Grupos encabezados por rótulos en mayúsculas espaciadas (`SectionLabel`:
   «RECEPCIÓN», «CONTACTOS», «HABLAR CON»), como la serigrafía de una radio; títulos firmes (M3 con pesos
   600–700) y cifras tabulares en tiempos y códigos.

El destinatario del PTT siempre está escrito («HABLAR CON · Ana»): nunca se adivina a quién se habla.

## 3. Tokens de diseño (tres capas)

Modelo *primitivo → semántico → componente* (skill `design-system`), adaptado a Flutter:

| Capa | Qué contiene | Dónde vive |
|---|---|---|
| Primitivos | Paleta de marca (`BrandPalette`: icono, splash, maestro), escala de espaciado 4 dp, radios, tamaños de icono (`IconSizes`), breakpoints, tamaño táctil mínimo; duraciones y curvas M3 de Flutter (`Durations`, `Easing`) | `lib/app/theme/tokens.dart`, `lib/app/theme/brand.dart`, SDK |
| Semánticos | Roles de `ColorScheme` (`primary`, `surfaceContainerLow`…), `StatusColors` (estados de recepción, «al aire», emergencia), roles de `TextTheme` | `ColorScheme.fromSeed`, `status_colors.dart`, `Theme.of(context)` |
| Componente | Temas de componentes en `ThemeData` (`cardTheme`, `appBarTheme`…) y constantes de cada componente propio (p. ej. tamaño del botón PTT) | `app_theme.dart`, archivo del componente en `lib/shared/widgets/` |

Reglas:

- Ningún color literal (`Color(0x…)`, `Colors.*`) fuera de `lib/app/theme/`. Los widgets usan
  `Theme.of(context).colorScheme` o `StatusColors.of(context)`.
- Ningún número mágico de espaciado/radio: `Spacing.*`, `Radii.*`. Excepción: 0 y valores derivados de la
  geometría de un componente propio, documentados en ese componente.
- Ningún `TextStyle` construido desde cero: partir de `Theme.of(context).textTheme.<rol>` y, si hace falta,
  `copyWith` mínimo.
- Movimiento: `Durations.short4` (200 ms), `Durations.medium2` (300 ms) y `Easing.standard*` del SDK.

## 4. Tema

### 4.1 `ThemeData`

`AppTheme.light` / `AppTheme.dark` (`lib/app/theme/app_theme.dart`) se construyen una vez (campos `static final`).
`MaterialApp` usa `themeMode` del sistema. Overrides actuales sobre M3, cada uno justificado en el código:

| Override | Motivo |
|---|---|
| `splashFactory: InkRipple.splashFactory` | `InkSparkle` (por defecto en Android) usa un fragment shader (§8) |
| `textTheme`: titulares 600–700 y tracking negativo en `headline*` | Jerarquía firme sin cambiar tamaños M3 (§4.4) |
| `appBarTheme`: `scrolledUnderElevation: 0`, fondo `surface` | Barra plana; sin animación de color al hacer scroll |
| `cardTheme`: elevación 0, `surfaceContainerLow`, radio `Radii.lg` | Superficies tonales sin sombra (§4.6) |
| `listTileTheme`: radio `Radii.lg`, seleccionado en `primaryContainer` | La fila seleccionada es el destinatario del PTT: debe leerse de un vistazo |
| `dialogTheme`: radio `Radii.xl`, `surfaceContainerHigh` | Forma y nivel tonal M3 explícitos |
| Botones (`filled`/`outlined`/`text`): altura mínima 48 dp | Uso de campo, a veces con prisa: botones tan altos como el objetivo táctil |
| `inputDecorationTheme`: contorno con radio `Radii.md` | Campos coherentes con tarjetas y menús |
| `popupMenuTheme`, `snackBarTheme` (flotante), `dividerTheme` (`outlineVariant`) | Misma familia de radios y superficies |
| `extensions: [StatusColors]` | Roles de color que M3 no tiene (§4.3) |

Añadir un override exige un comentario con el motivo. Si M3 lo resuelve por defecto, no se toca.

### 4.2 `ColorScheme`

- `ColorScheme.fromSeed(seedColor: AppTheme.seed, dynamicSchemeVariant: vibrant)` conserva la semilla de marca
  (`#00838A`) y genera la base oscura. Claro usa `primary #087C80`, `primaryContainer #BDECEF`,
  `surface #F7FAFA` y contenedores neutros `#F1F6F6`, `#EAF1F1`, `#DFE8E8`;
  `onSurface #172122`, `onSurfaceVariant #596667`, `outlineVariant #CAD5D5`.
  Los roles `tertiary` / `onTertiary` son índigo para recepción (`#4354BC` / blanco en claro,
  `#BCC3FF` / `#15216A` en oscuro). Los colores siguen centralizados en el tema.
- Claro y oscuro generados de la misma semilla. Sin *dynamic color* (AS-009): la identidad no cambia con el fondo
  de pantalla.
- Uso de roles: `primary` para la acción principal (PTT en reposo) y la señal (presencia, ondas);
  `primaryContainer` para la fila seleccionada; `secondaryContainer` para los avisos informativos; `tertiaryContainer` índigo para la voz
  entrante (solicitud y recepción); `error`/`errorContainer` solo para errores, avisos de riesgo y acciones
  destructivas; superficies con la escala `surfaceContainer*`.

### 4.3 Colores de estado (`StatusColors`)

Pares fondo/primer plano definidos a mano y verificados por `test/app/theme/status_colors_test.dart`
(≥ 4,5:1; emergencia ≥ 7:1).

| Estado | Icono | Claro (fondo / texto) | Contraste | Oscuro (fondo / texto) | Contraste |
|---|---|---|---:|---|---:|
| `AVAILABLE` · Disponible | `Icons.hearing` | `#CDEFD3` / `#0B3D1A` | 10,0 | `#1F4D2B` / `#BFF0C8` | 7,7 |
| `FAVORITES_ONLY` · Solo favoritos | `Icons.star` | `#EADDFF` / `#25005A` | 13,3 | `#4A2C7A` / `#EADDFF` | 8,4 |
| `DO_NOT_DISTURB` · No molestar | `Icons.do_not_disturb_on` | `#FFDAD6` / `#410002` | 13,3 | `#7A1F1A` / `#FFDAD6` | 8,0 |
| `OFFLINE` · Desconectado | `Icons.link_off` | `#E2E2E6` / `#2F3033` | 10,2 | `#3A3B3F` / `#E2E2E6` | 8,7 |
| PTT «al aire» (`onAir`) · Hablando | `Icons.mic` | `#00696D` / `#FFFFFF` | ≥ 4,5 | `#63D7D8` / `#003739` | ≥ 4,5 |
| Canal público de emergencia | `Icons.cell_tower` | `#FFB300` / `#000000` | 11,7 | igual | 11,7 |

El color **nunca** comunica solo: siempre icono + texto (spec §13 exige textos claros como `No molestar`).
Los tests verifican además los textos de estado sobre la página y sobre la fila seleccionada, y que «al aire»
no coincide con `primary`, `error` ni la banda de emergencia.

### 4.4 Tipografía

- Fuente del sistema (Roboto en Android) con la escala tipográfica M3. Sin fuentes empaquetadas ni descargadas
  (`google_fonts` prohibido: hace peticiones de red).
- Roles: `headlineMedium` título de onboarding y código de seguridad · `titleLarge` barra y mensajes de estado ·
  `titleMedium` nombre de contacto y destinatario · `bodyLarge` texto · `bodyMedium` secundario · `labelLarge`
  botones y etiqueta del PTT · `labelMedium` en mayúsculas espaciadas (`SectionLabel`, tracking 1,2, peso 700)
  para los rótulos de grupo.
- Pesos: `headlineMedium` 700, `headlineSmall`/`titleLarge`/`titleMedium`/`labelLarge` 600 (`AppTheme`); los
  tamaños son los de M3 para que el escalado de texto se comporte como en el resto del sistema.
- Cifras tabulares (`FontFeature.tabularFigures()`) en cronómetros y cuentas atrás para que no "bailen".
- Nunca tamaño de texto < 12 sp; nunca `textScaler` fijo.

### 4.5 Espaciado y radios

- Escala 4 dp: `Spacing.xs 4 · sm 8 · md 12 · lg 16 · xl 24 · xxl 32 · xxxl 48`.
- Márgenes de pantalla: `lg` (compacto), `xl` (medio y superior). Separación entre elementos de lista: `sm`.
- Radios: `Radii.sm 8` (chips) · `md 12` (campos, menús, snack bars) ·
  `lg 16` (tarjetas, filas de lista, avisos, selector de recepción) · `xl 28` (diálogos y dock del PTT); botones en estadio y PTT
  circular (`CircleBorder`).
- Iconos: `IconSizes.sm 16` (junto a etiquetas pequeñas) · `md 20` (menús, selector, avisos) · `lg 24` ·
  `xl 32` (glifo del PTT) · `hero 48`.

### 4.6 Elevación y superficies

- Jerarquía por **color tonal**, no por sombra: `surface` (fondo) → `surfaceContainerLow` (tarjetas, casillas sin
  seleccionar) → `surfaceContainer` (dock del PTT, menús) → `surfaceContainerHigh` (diálogos, marco del QR).
- Divisores con `outlineVariant`. Sin `BoxShadow` propios; la elevación de componentes M3 se deja por defecto.

### 4.7 Estados de interacción

- Capas de estado M3 (hover/focus/pressed) vía `InkRipple` y temas de componentes; no se reimplementan.
- Deshabilitado: opacidad de contenido 38 % / contenedor 12 % (valores M3) aplicada por los componentes;
  un control deshabilitado explica por qué cuando no es obvio (p. ej., Zumbido en espera: muestra el tiempo restante).
- Foco visible siempre (teclado, switch access, TalkBack).
- Feedback del PTT: cambio visual inmediato (el disco se hunde al 97 %) + háptico (`HapticFeedback`) en presionar y
  soltar, independiente de la red. Mantener pulsado usa eventos de puntero crudos (`Listener`), no gestos de toque:
  empieza al apoyar el dedo sin el retraso del ruedo de gestos, sigue aunque el pulgar se desplace y solo termina
  cuando se levanta ese dedo; un segundo dedo no hace nada.
- Seleccionado: color tonal + borde + icono relleno + texto en negrita, y `selected` en la semántica.

### 4.8 Iconografía

- `Icons` de Material (fuente incluida en el SDK, *tree-shaken*). Sin paquetes de iconos ni emojis como iconos.
- Variante *outlined* por defecto; *filled* para el estado seleccionado/activo.
- Tamaños de `IconSizes` (§4.5). Iconos con significado llevan etiqueta semántica; los decorativos junto a texto se excluyen de semántica.
- Vocabulario: `Icons.sensors` presencia en red local · `Icons.wifi_tethering` conectando · `Icons.mic_none`/`mic`
  PTT en reposo/hablando · `Icons.hearing` escuchar · `Icons.block` bloqueado · `Icons.qr_code_scanner` emparejar.

### 4.9 Identidad de marca e icono

- **Marca:** una radio de bolsillo compacta (cuerpo redondeado, antena corta y gruesa, ventana recortada, botón
  de hablar) que emite dos ondas. Silueta legible a 48 px; sin texto ni detalles finos (ningún trazo < 1,5 px a
  48 px, verificado por test).
- **Fuente única:** `BrandMarkGeometry` (`lib/shared/widgets/brand_mark.dart`), en el lienzo de 108 unidades de
  un icono adaptativo de Android. De ella salen `BrandMark` (la marca en la app, con colores del tema) y, con
  `flutter test tool/brand/generate_brand_assets.dart`, el icono adaptativo (fondo `BrandPalette.ink`, primer plano
  y capa monocroma para iconos temáticos de Android 13+), la marca del splash (claro/oscuro) y los maestros de
  `branding/`. `test/android/launcher_icon_test.dart` falla si un archivo generado se aparta de la geometría.
- **Maestros (`branding/`):** `neartalk_mark.svg` + `neartalk_mark_1024.png` (fondo transparente, colores para
  fondos claros) y `neartalk_icon.svg` + `neartalk_icon_512.png` (ficha de tienda) + `neartalk_icon_1024.png`
  (opaco, listo para iOS, que rechaza transparencias).
- **Android:** solo el icono adaptativo vectorial (`mipmap-anydpi-v26`); con `minSdk` 29 no hacen falta PNG por
  densidad. Splash: marca sobre `splash_background` en API 29–30 (`launch_background.xml`) y API de splash del
  sistema con el icono en API 31+ (`values-v31`, `values-night-v31`).
- **iOS:** no hay proyecto iOS (Android es la plataforma de referencia, spec §2). Al crearlo, el icono de 1024 de
  `branding/` va a `ios/Runner/Assets.xcassets/AppIcon.appiconset`.

## 5. Componentes del Design System

Viven en `lib/shared/widgets/` y se crean **en la fase que los necesita** (no antes):

| Componente | Propósito | Fase | Reglas clave |
|---|---|---|---|
| `PttButton` | Mantener para hablar | F1.7 ✅ (rediseño MVP) | Disco ≥ 120 dp dentro de `SignalRings`; reposo (`primary`), conectando (progreso), hablando («al aire», el anillo exterior se vacía con el tiempo), no disponible (se puede volver a pulsar), bloqueado, ocupado; icono + texto debajo; punteros crudos (§4.7); háptico; cifras tabulares; semántica «Hablar con X» con pista; alternativa tocar-para-hablar (OQ-008) |
| `ReceiveStateSelector` | Cambiar estado de recepción con un toque | F1.4 ✅ | Grande y tocable (spec §13); casillas con icono contorneado/relleno + texto + borde; 2 por fila, o 1 según el espacio real del texto (sin palabras partidas a 200 %) |
| `ContactTile` | Contacto con disponibilidad privada | F1.4 ✅ | `ListTile` M3 redondeado; `ContactAvatar`; hechos con icono + texto (favorito, en red local, bloqueado, pendiente; bloqueado oculta el resto); tocar selecciona destinatario; resto en el menú; sin "último visto" |
| `ContactAvatar` | Inicial del contacto en un círculo tonal | MVP | Tono derivado de la clave pública (estable al renombrar); decorativo; nunca usa el color de selección para comunicar disponibilidad |
| `NoticeBanner` | Aviso en línea (`info`/`warning`) | MVP | Icono + título + mensaje + acciones + cerrar; `liveRegion`; sustituye a las tarjetas de aviso hechas a mano |
| `SectionLabel` | Rótulo de grupo en mayúsculas | MVP | `labelMedium` 700, tracking 1,2; cabecera semántica leída tal cual |
| `SignalRings` | Motivo de ondas alrededor de un círculo | MVP | Trazos estáticos; arco de progreso opcional; sin capas ni animación |
| `BrandMark` | Marca de NearTalk | MVP | Geometría única con el icono (§4.9); decorativa |
| `StatusChip` | Estado compacto (propio o de par) | F1.4 | Icono + etiqueta; nunca solo color |
| `StateView` / `StateMessage` / `Beacon` | Vistas de carga/vacío/error/offline/permiso/parcial | F1.1 ✅ | Implementa §6; encabezadas por un `Beacon` (icono en disco tonal con anillos; tono de error para problemas); mensaje + acción de recuperación; probado en 4 tamaños, texto 200 % y guías de accesibilidad |
| `PermissionRationale` | Explicar un permiso antes de pedirlo | F1.7 ✅ | Icono del permiso concreto; beneficio concreto; botón "Continuar" y "Ahora no" (spec §12) |
| `BuzzButton` | Zumbido secundario | F2.3 | Menos dominante que PTT; deshabilitado con cuenta atrás tras ráfaga (spec §8) |
| `OutputRouteIndicator` | Salida activa (altavoz/auricular/BT) | F2.2 | Siempre visible durante recepción (spec §12) |
| `EmergencyBanner` | Banda `CANAL PÚBLICO DE EMERGENCIA · <canal>` + `Salir del canal` | F2.6 | Alto contraste (`StatusColors.emergency`); persistente; no se puede ocultar; botón salir siempre accesible |
| `EmergencyWarningDialog` | Advertencia obligatoria (spec §4A) | F2.6 | Texto de la spec; `Cancelar` y `Entrar al canal`; sin preselección |

Widgets de feature (no Design System) con regla propia: `QrScannerView` y `QrCodeView` en
`features/pairing/ui/widgets/` son los **únicos** archivos que importan `flutter_zxing` (ADR-0011).
En `features/home/ui/widgets/`: `PttDock` (destinatario «HABLAR CON», solicitud o recepción en curso y PTT) e
`IncomingRequestCard` («X quiere hablarte» con «Escuchar»/«Rechazar», OQ-001: nada suena antes del sí).

Un contacto revocado por `UNPAIR` conserva la fila y la política local (TD-021): icono `link_off` y texto
«Desemparejado por la otra persona · vuelve a emparejar», sin presencia y con PTT deshabilitado. El bloqueo
mantiene su precedencia visual. Un emparejamiento pendiente tampoco habilita el PTT.

Un componente nuevo entra en el Design System si se usa en ≥ 2 pantallas o encapsula una regla del producto
(p. ej. semántica del PTT). Si no, vive en `features/<f>/ui/widgets/`.

## 6. Patrones de UI y estados de UI

F2.1 / DP-018 añade `ListeningPreferenceDialog`: «Sí» preseleccionado, pregunta y explicación desplazables
sobre quién podrá sonar con pantalla bloqueada y cómo cambiarlo en Ajustes; nada cambia hasta «Guardar».
Mientras se escribe, se evitan confirmaciones/cierres repetidos; el error se anuncia y permite reintentar.
`ListeningSettingsScreen` usa listas lazy de los dos pares exactos de permisos, independientes de Favoritos.
Las combinaciones personalizadas se muestran en «Otros permisos» sin reinterpretarlas (AS-026); un contacto
bloqueado mantiene icono y texto de bloqueo. Acceso mediante ajustes en la cabecera de Home.

### 6.1 Vista + ViewModel

```dart
class ContactsViewModel extends ChangeNotifier {
  ContactsViewModel(this._contacts);
  final ContactsRepository _contacts;

  UiState<List<Contact>> get state => _state;
  UiState<List<Contact>> _state = const Loading();

  Future<void> load() async { /* Result → UiState; notifyListeners() */ }
  Future<void> block(ContactId id) async { /* comando */ }
}
```

La vista escucha con `ListenableBuilder(listenable: vm, builder: …)` lo más abajo posible en el árbol.

### 6.2 Representación de estados (`lib/shared/ui_state.dart`)

```dart
sealed class UiState<T> {
  factory UiState.fromFailure(Failure f); // NetworkFailure→Offline, PermissionFailure→PermissionDenied, resto→Failed
}
final class Loading<T>, Empty<T>;
final class Success<T>(T data);
final class Failed<T>(Failure failure);                       // Failure de lib/core/result.dart
final class Offline<T>({T? data});                            // con datos previos si los hay
final class PermissionDenied<T>(AppPermission permission, {bool permanently});
final class Partial<T>(T data, List<Failure> issues);
```

Los estados solo contienen datos; las acciones (`onRetry`, `onPermissionAction`) y el estado vacío propio de cada
pantalla se pasan a `StateView` (`lib/shared/widgets/state_view.dart`), que renderiza todos los casos con
`StateMessage` y anima los cambios con `motionDuration` (movimiento reducido → sin animación).
`switch` exhaustivo en la vista: el compilador obliga a tratar todos los casos.

| Estado | Cuándo | Presentación | Acción |
|---|---|---|---|
| `Loading` | Operación en curso > 150 ms | `CircularProgressIndicator` (sin skeletons animados); el contenido previo se mantiene si existe | — |
| `Success` | Datos listos | Contenido | — |
| `Empty` | Sin datos (p. ej., sin contactos) | `StateView`: icono, explicación breve | Acción primaria (Emparejar contacto) |
| `Failure` | Error recuperable | `StateView` con mensaje humano, sin jerga | `Reintentar` si aplica |
| `Offline` | Sin Wi-Fi/LAN utilizable | Banner o `StateView`: "Sin red local"; datos previos visibles | Abrir ajustes de Wi-Fi |
| `PermissionDenied` | Permiso de micrófono/notificaciones/cámara negado | `PermissionRationale`; si es permanente, explicar cómo activarlo | Pedir de nuevo o abrir ajustes |
| `Partial` | Parte de la info disponible (p. ej., transporte degradado) | Contenido + aviso discreto con lo que falta | Detalles opcionales |

Reglas de lenguaje (spec §13): `No molestar` y `Desconectado`, nunca `ausente`. Al emisor, `No disponible` sin
detalle (OQ-003). Prohibidos textos de voz `reproducir`, `historial`, `mensaje perdido`, `descargar`, `reenviar`.

## 7. Animaciones

- Breves (100–300 ms), funcionales (comunican cambio de estado o jerarquía), preferentemente implícitas
  (`AnimatedContainer`, `AnimatedSwitcher`, `AnimatedOpacity`, `FadeTransition`).
- Ninguna animación decorativa continua. En reposo el PTT permanece quieto. Durante transmisión y recepción de voz, las barras
  laterales representan amplitud real y un halo circular suave detrás del disco (`VoiceHalo`) pulsa con la energía vocal, mientras
  los aros exteriores (`SignalRings`) permanecen estáticos y nítidos dedicados a su función de temporizador (arco de cuenta atrás); el cronómetro se actualiza 1 vez/s.
- **Reducción de movimiento:** toda duración pasa por `motionDuration(context, d)` (`lib/app/theme/motion.dart`),
  que devuelve `Duration.zero` si `MediaQuery.disableAnimationsOf(context)` es `true`.
- Transiciones de página: las de M3 por defecto; no se crean transiciones propias.
- `VoiceLevelVisualizer` recibe nivel normalizado 0–1: barras de trazos simples, proporciones fijas, altura
  mínima visible y repintado local. El RMS TX se calcula desde el mismo frame PCM de la captura PTT existente,
  suavizado y con puerta de ruido, a un máximo de 25 Hz; no hay otra captura de micrófono ni actualización de la
  lista de contactos.
  El halo circular detrás del botón pulsa suavemente con ese mismo nivel mediante un dibujo vectorial plano
  (sin `BoxShadow` ni filtros de desenfoque GPU costosos). Con movimiento reducido las barras y el halo reactivo se
  mantienen estáticos / invisibles. Son feedback funcional sin efectos GPU costosos; no requieren allowlist.
- Conectando muestra progreso localizado; recibiendo usa altavoz e índigo (`scheme.tertiary`), con barras y aro reactivos
  a la voz entrante (`receivedLevels`). En recepción en solo aviso o sin medición entrante, las barras permanecen inactivas.
  Zumbido futuro: ≤ 600 ms, una vez.

## 8. Rendimiento gráfico: regla de efectos GPU

**Regla:** cero efectos GPU costosos salvo excepciones justificadas, acotadas, medidas y documentadas (ADR-0003).

Prohibido por defecto (el guardrail de `tool/check.sh` detecta los marcados con ✱):

- ✱ `BackdropFilter`, ✱ `ImageFilter.*` (blur, matrix), glassmorphism.
- ✱ `ShaderMask`, ✱ `FragmentProgram`/`FragmentShader`, shaders innecesarios (incluido `InkSparkle`).
- ✱ `ColorFiltered`, ✱ `ClipPath`, ✱ `saveLayer`, ✱ widget `Opacity` (usar alfa en el color o `FadeTransition`).
- ✱ `BoxShadow` propios; sombras múltiples superpuestas.
- Gradientes animados, partículas, animaciones decorativas continuas, transparencias apiladas que causen overdraw.
- `ClipRRect` sobre contenido que cambia: preferir `shape` en `Material`/`Card` o `decoration` con `borderRadius`.

**Proceso de excepción:**

1. Justificación UX concreta (qué entiende el usuario gracias al efecto que no lograría de otra forma).
2. Zona acotada: widget pequeño envuelto en `RepaintBoundary`.
3. Medición en dispositivo real de referencia en modo `profile` (DevTools: raster thread, frames > 16 ms,
   capas con `saveLayer`) antes y después.
4. ADR propio con la evidencia y la entrada en `tool/gpu_allowlist.txt` (`<archivo> <ADR> <motivo>`).
5. Reverificación en dispositivo real en cada release que toque ese archivo.

## 9. Rendimiento Flutter

- `const` en todo widget y valor que lo permita (lint `prefer_const_*` activo).
- **Rebuilds mínimos:** `ListenableBuilder`/`ValueListenableBuilder` en el subárbol que cambia; separar el
  cronómetro y el estado del PTT del resto de la pantalla; extraer widgets en clases (no métodos `_buildX`)
  para que Flutter pueda cortocircuitar rebuilds.
- `build()` puro y barato: sin E/S, sin ordenar/filtrar listas grandes, sin crear controladores, sin parseo.
- **Listas:** `ListView.builder`/`SliverList` siempre que la lista pueda crecer; `itemExtent`/`prototypeItem`
  si la altura es fija; `Key` estable en elementos con estado.
- **Árbol poco profundo:** evitar contenedores anidados innecesarios (`Padding` + `Align` en lugar de `Container`
  con todo); `SizedBox` para huecos.
- **Imágenes:** la UI no usa imágenes ráster salvo el icono; si llegan (p. ej., QR), generarlas al tamaño de
  pantalla, cachear el resultado y usar `cacheWidth`/`cacheHeight`.
- **Criterios de uso:**

| Herramienta | Usar cuando | No usar cuando |
|---|---|---|
| `RepaintBoundary` | Un widget repinta a menudo y su entorno no (medidor de nivel, cronómetro) y DevTools lo confirma | "Por si acaso" en todas partes: cada capa cuesta memoria |
| Builders (`LayoutBuilder`, `ListenableBuilder`) | Acotar reconstrucción o adaptar a restricciones | Envolver pantallas completas |
| Listas lazy | Listas de longitud variable | Listas fijas de ≤ ~10 elementos |
| Caché | Resultado costoso y estable (QR generado, `TextPainter` medido) | Datos que cambian en cada frame |
| Precarga selectiva | Recurso que se mostrará con certeza en el siguiente paso (p. ej., cámara al abrir escáner) | Especulativa |
| Isolates (`Isolate.run`/`compute`) | Trabajo síncrono > 8 ms en el isolate de UI (generación de claves, parseo grande) medido | Trabajo trivial: el coste de copiar datos lo supera |

- Sin optimizaciones prematuras: cada optimización no trivial cita la medición que la motiva en el PR.

## 10. Responsive y adaptive

Clases de tamaño M3 (`Breakpoints` en `tokens.dart`), decididas con `MediaQuery.sizeOf(context)`:

| Clase | Ancho | Dispositivos típicos | Layout |
|---|---|---|---|
| Compacta | < 600 | Teléfonos (pequeños y grandes), vertical | Un panel. Estado arriba, contactos en lista, PTT anclado abajo en la zona del pulgar |
| Media | 600–839 | Teléfono horizontal, tablets pequeñas, plegables | Un panel con ancho de contenido máximo ~ 560 dp centrado, o dos columnas si hay altura |
| Expandida | 840–1199 | Tablets | Lista-detalle: contactos a la izquierda, PTT y estado del contacto a la derecha |
| Grande | ≥ 1200 | Tablets grandes, escritorio futuro | Igual que expandida con márgenes mayores |

- **Horizontal en teléfono** (altura < 480): PTT a un lado de la lista, no debajo; nada de scroll para alcanzar el PTT.
- **Implementación actual (Home):** recepción, avisos y contactos forman un único panel desplazable; el `PttDock`
  queda fijo debajo en compacta (como mucho el 70 % del alto: con texto enorme desplaza por dentro en vez de tapar
  la lista) y al lado en anchura ≥ 600 (incluido el teléfono en horizontal). El diámetro del PTT es el 30 % del
  lado corto, entre 120 y 124 dp.
- Navegación: `NavigationBar` en compacta; `NavigationRail` en media o superior (si hay ≥ 3 destinos).
- Sin dimensiones rígidas: `Flexible`/`Expanded`, `ConstrainedBox` con máximos, tamaños mínimos táctiles;
  el PTT se dimensiona con `clamp` entre un mínimo (120 dp) y una fracción del lado corto.
- Densidades: todo en píxeles lógicos; iconos vectoriales; sin recursos ráster por densidad salvo el launcher.
- `SafeArea` y gestos del sistema respetados; teclado con `resizeToAvoidBottomInset`.
- Pruebas: widget tests en 320×640, 411×891, 891×411 y 1280×800 con texto al 100 % y 200 %.

## 11. Accesibilidad

Parte del diseño desde el primer widget (NFR-D01):

- **Contraste:** ≥ 4,5:1 texto, ≥ 3:1 iconos y bordes de controles; verificado por test para colores propios.
- **Tamaño táctil:** ≥ 48×48 dp (`minTouchTarget`, `MaterialTapTargetSize.padded`); separación ≥ 8 dp.
- **Escalado de texto:** hasta 200 % sin recortes ni solapes; usar `MediaQuery.textScalerOf`; nunca fijar escala.
- **Lectores de pantalla:** `Semantics` con etiqueta, valor y pista en controles propios (PTT, selector de estado,
  banda de emergencia); `liveRegion` para cambios de estado relevantes (`Conectando` → `Hablando`); orden lógico
  de lectura igual al visual; agrupar con `MergeSemantics` lo que se lee junto.
- **Foco:** orden de foco con `FocusTraversalGroup`; foco visible; al abrir diálogos el foco va al diálogo y vuelve al cerrarlo.
- **PTT accesible:** con navegación accesible (TalkBack) se activa automáticamente tocar para empezar y tocar
  para terminar (OQ-008), mediante la acción semántica de doble toque. La prueba real de mantener con TalkBack
  falló (TD-019). Sin navegación accesible se mantiene pulsar y soltar; el límite de duración sigue aplicado.
  Mientras hay navegación accesible, la activación pertenece solo a `Semantics.onTap`: el `InkWell` no registra
  otro tap físico que pueda alternar por segunda vez al soltar el dedo. Sin navegación accesible se conserva
  el tap físico del modo alternativo opcional.
- **Movimiento reducido:** respetado en todas las animaciones (§7).
- **No solo color:** estados con icono + texto; errores con texto.
- **Háptica y sonido** como refuerzo, nunca como único canal.
- Verificación: `meetsGuideline(androidTapTargetGuideline)`, `textContrastGuideline` y
  `labeledTapTargetGuideline` en widget tests de cada pantalla; revisión manual con TalkBack por fase.

## 12. Estructura de carpetas y convenciones de nombres

Estructura completa en `architecture.md` §5. Dentro de una feature:

```text
lib/features/contacts/
  ui/contacts_screen.dart          # ContactsScreen (vista)
  ui/contacts_view_model.dart      # ContactsViewModel
  ui/widgets/contact_actions.dart  # widgets privados de la feature
  data/contacts_repository.dart    # ContactsRepository (si hace falta)
test/features/contacts/ui/contacts_view_model_test.dart
```

| Elemento | Convención | Ejemplo |
|---|---|---|
| Archivos | `snake_case.dart` | `receive_state_selector.dart` |
| Clases, enums, typedefs | `UpperCamelCase` | `ReceiveState`, `PttButton` |
| Miembros, variables | `lowerCamelCase` | `isTransmitting` |
| Pantallas / ViewModels | `<Nombre>Screen` / `<Nombre>ViewModel` | `PairingScreen` |
| Repositorios / servicios | `<Nombre>Repository` / `<Nombre>Service` | `ContactsRepository`, `AudioService` |
| Tests | `<archivo>_test.dart` espejo de `lib/` | `policy_engine_test.dart` |
| Claves ARB | `lowerCamelCase` por intención | `receiveStateDoNotDisturb` |
| Identificadores de protocolo | `snake_case` estable, versionado, nunca traducido | `emergency_1` |

## 13. Contratos entre capas

Bocetos orientativos; los nombres definitivos se fijan al implementar cada fase. Modelos inmutables
(`final` + `const` + `==`/`hashCode` donde se comparen). Las interfaces (`abstract interface class`) solo
existen donde hay ≥ 2 implementaciones reales, incluidas las de prueba de una frontera de plataforma.

### 13.1 Modelos principales (`lib/core/**`)

```dart
enum ReceiveState { offline, available, favoritesOnly, doNotDisturb }

extension type const ContactId(String value) {}          // opaco, derivado de la clave pública
final class Contact { ContactId id; PublicKey key; String alias; ContactPolicy policy; }
final class ContactPolicy {                              // spec §5, valores iniciales conservadores
  LiveVoice liveVoice;                // allow | askOrBlock | block      (defecto askOrBlock)
  LockedScreenOutput lockedScreen;    // speaker | notifyOnly | block    (defecto notifyOnly)
  BuzzPermission buzz;                // allow | favoritesOnly | mute | block (defecto favoritesOnly)
  OutputRoute outputRoute;            // speaker | earpiece | bluetooth | followSystem
  bool favorite; bool blocked;
}
final class AppSettings {                               // ajustes locales, no se sincronizan
  int maxTransmissionSeconds;         // 60 por defecto, rango 10–120 (ADR-0015)
  bool allowMobileData;               // false por defecto (DP-011), independiente del Wi-Fi
}
sealed class SessionState { Idle, Requesting, Active, Ending, Rejected } // nunca guarda audio
final class BuzzEvent { ContactId from; DateTime at; }   // validado por cuotas del receptor
final class EmergencyChannel { String channelId; int version; } // etiqueta traducida aparte
// Catálogo inicial (DP-010), dato y no lógica: emergency_1, emergency_2, local_coordination
enum TransportKind { lan, hotspot, wifiDirect, wifiAware, internet }
```

### 13.2 Núcleo y servicios

| Contrato | Responsabilidad | Implementaciones | Interfaz |
|---|---|---|---|
| `PolicyEngine` | `decide(...)` puro (`architecture.md` §10) y estado de recepción | 1 | No (clase concreta, sin E/S) |
| `BuzzQuota` | Ventanas de cuota por identidad (spec §8) con reloj inyectable | 1 | No |
| `SessionManager` | Máquina de estados de sesión, arbitraje PTT, timeouts | 1 | No |
| `Transport` | Enviar/recibir paquetes y descubrir pares | `LocalTransport` (LAN/hotspot), `InMemoryTransport` (tests); `RelayTransport` en F3 | Sí |
| `AudioService` | Captura/reproducción/Opus nativos (vía `core/platform`) | Nativo + falso (tests) | Sí |
| `SecureChannel` | Handshake y AEAD sobre la biblioteca de ADR-0006 | 1 (+ vectores) | No |
| `Keystore` | Envolver y desenvolver documentos locales (`wrap`/`unwrap`, ADR-0016) | Nativo + memoria (tests) | Sí |

### 13.3 Repositorios y casos de uso

- `ContactsRepository`, `SettingsRepository`, `IdentityRepository`: fuente única de verdad de su dato;
  exponen `ValueListenable`/`Stream` y operaciones que devuelven `Result<T>`.
- **Casos de uso** solo cuando una operación combina varios repositorios/servicios con reglas propias
  (p. ej., `PairContact`: validar QR + handshake + guardar contacto + política inicial). Una clase con un
  método `call`. Si una operación es una sola llamada a un repositorio, el ViewModel llama al repositorio.

## 14. Estrategia de validación

| Frontera | Qué se valida | Cómo |
|---|---|---|
| Red → `core/protocol` | Versión, tipo, longitudes, contador, tamaño máximo; rechazo de lo desconocido | Parser estricto; fuzzing con bytes aleatorios en tests |
| QR → `pairing` | Versión, longitud de clave, nonce, expiración, tamaño total | Parser estricto + tests de entradas malformadas |
| Texto de terceros (`display_name`) | Longitud máx., caracteres de control, overrides bidi (suplantación), espacios | Saneado al recibir; alias local editable (OQ-010) |
| Entrada del usuario (alias, ajustes) | Longitud, rangos (p. ej., duración máx. 10–120 s) | Objetos de valor que validan en el constructor + `Form`/`validator` en UI |
| Nativo → Dart | Valores de enums y rangos del puente | Tipos generados por Pigeon; `switch` exhaustivo |

Errores de validación → `Result.err` con `Failure` específico; nunca excepciones no controladas desde datos externos.
