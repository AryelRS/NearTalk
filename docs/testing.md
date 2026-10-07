# Estrategia de pruebas y calidad

> Comando único: `tool/check.sh` (guardrails, formato, análisis estático, tests). Lo ejecutan personas, agentes y CI.

## 1. Principios

- La lógica del producto vive en el núcleo Dart puro para probarse rápido en host (ADR-0002).
- Cada invariante tiene al menos una prueba que falla si se rompe.
- Se prueba comportamiento, no implementación. Sin mocks de lo que es puro: se usa el objeto real.
- Dobles de prueba solo en fronteras de plataforma (`Transport`, `AudioService`, `KeyStore`) y relojes inyectables.
- Un bug corregido deja una prueba de regresión.

## 2. Pirámide

| Nivel | Qué | Dónde | Cuándo corre |
|---|---|---|---|
| Unit | Política, cuotas, sesión, protocolo, validación, migraciones, ViewModels | `test/` | Cada cambio, CI |
| Widget | Pantallas y componentes, estados de UI, accesibilidad, layouts | `test/` | Cada cambio, CI |
| Golden | Componentes estáticos del Design System | `test/**/goldens/` | CI (Linux fijo) |
| Integración (1 dispositivo) | Arranque, permisos, servicio, navegación, rendimiento | `integration_test/` | Antes de cerrar fase y de release |
| Dos+ dispositivos | Descubrimiento, sesiones, audio, DND/bloqueo reales | Procedimiento manual §7 | Spikes, cierre de fase, release |

## 3. Pruebas obligatorias de invariantes (NFR-007)

| Invariante | Prueba mínima |
|---|---|
| DND sin bypass (spec §4) | Para cada tipo de evento y cada combinación de política de contacto, `decide` rechaza en `DO_NOT_DISTURB` (tabla exhaustiva) |
| Bloqueo con precedencia (spec §5) | `blocked: true` rechaza todo, sin importar estado ni favoritos |
| Cuotas de Zumbido (spec §8) | 3 en ráfaga aceptados, 4º descartado en ventana de 60 s; enfriamiento 45 s; ≤ 10 por 10 min; reloj falso |
| Anti-replay | Paquete repetido, fuera de ventana o con contador menor → descartado |
| Versión incompatible (NFR-006) | Versión mayor desconocida → rechazo explícito con código |
| No persistencia (INV-001) | Guardrail estático + test de inspección del directorio de datos tras N sesiones (F1.9) |
| Sin UI de reproducción (INV-002) | Widget test: ninguna pantalla contiene acciones/textos prohibidos |
| Límite de duración (AS-006) | El receptor corta al superar su límite aunque el emisor no lo haga |
| Emergencia (INV-009) | Entrar a canal exige confirmación; banda visible; Zumbidos desactivados |

## 4. Unit tests

- Funciones puras con tablas de casos (`for` sobre registros) para política y cuotas.
- Tiempo controlado: reloj inyectado (`DateTime Function()`) o `fake_async` (ya es transitiva de `flutter_test`;
  declararla en `dev_dependencies` al usarla).
- Protocolo: ida y vuelta (serializar → parsear), vectores fijos y bytes aleatorios (con semilla fija) que nunca deben lanzar excepciones no controladas.

## 5. Widget tests

- Cada pantalla: todos los `UiState` (`design.md` §6) se renderizan sin excepción.
- Accesibilidad por pantalla: `androidTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`.
- Layouts: 320×640, 411×891, 891×411, 1280×800; texto al 100 % y 200 %.
- Interacción PTT: pulsar/mantener/soltar con `TestGesture`.

## 6. Golden tests

- Solo componentes estables y estáticos del Design System (chip de estado, banda de emergencia, `StateView`).
- No para pantallas completas ni contenido dinámico (cronómetros, listas, animaciones).
- Se generan y comparan en Linux/CI con fuente de prueba fija; actualizar goldens exige revisión visual en el PR.

## 7. Integración y pruebas con dos dispositivos

Requisitos: ≥ 2 Android físicos (R-016), router sin salida a Internet, opcionalmente un router con aislamiento de clientes.

Procedimiento base (se detalla en F0.2 y se guarda en `docs/protocol/` o en el ADR correspondiente):

1. Instalar build `profile` en ambos; activar modo avión + Wi-Fi.
2. Emparejar, descubrir, PTT en ambas direcciones, DND, bloqueo, Zumbidos (F2), canal público (F2).
3. Latencia: reproducir un clic junto al micrófono del emisor y grabar con un tercer dispositivo ambos sonidos;
   medir diferencia en un editor de audio. 20 repeticiones → p50/p95.
4. Inspección de persistencia: `adb shell run-as <package> find . -type f -newer <marca>` tras las sesiones;
   revisar `adb logcat` filtrado por el proceso.
5. Anotar dispositivos, versión de Android, red y resultados en `PROJECT_STATUS.md`.

## 8. Pruebas de rendimiento

Solo donde hay riesgo real: arranque, PTT, lista de contactos, cambio de estado, recepción en segundo plano.
`integration_test` en modo profile con `traceAction`, comparando con `docs/performance-budget.md`.

## 9. Cobertura

| Ámbito | Objetivo de líneas |
|---|---|
| `lib/core/policy`, `lib/core/session`, `lib/core/protocol` | ≥ 90 % |
| Resto de `lib/core` | ≥ 80 % |
| ViewModels | ≥ 80 % |
| Global | ≥ 70 % (informativo; no se escriben tests vacíos para subir el número) |

`flutter test --coverage` genera `coverage/lcov.info` (ignorado por git).

## 10. Linting y análisis estático

- `flutter analyze` con `analysis_options.yaml` (modo estricto de tipos, lints adicionales): 0 issues.
- `dart format` obligatorio.
- Guardrails propios en `tool/check.sh`: efectos GPU, fronteras de módulos, almacenamiento en módulos efímeros, secretos.

## 11. CI

`.github/workflows/ci.yml` (activo cuando exista remoto en GitHub): `flutter pub get` + `tool/check.sh` en
Ubuntu con Flutter fijado. A partir de F0.2 se añade `flutter build apk --debug` para validar Gradle/nativo.

## 12. Regresión y validación previa a release

Checklist en `docs/release.md` §4. Incluye: `tool/check.sh` verde, integración en dispositivo, procedimiento de
dos dispositivos completo, criterios de spec §17 aplicables a la fase, revisión de seguridad y rendimiento.
