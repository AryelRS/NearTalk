# Modelo de amenazas y controles de seguridad

> Base: spec §11, §14 e invariantes INV-001…INV-010. Política de divulgación en [`SECURITY.md`](../SECURITY.md).
> Revisar este documento al cerrar cada fase y al aceptar ADR-0006/0007.

## 1. Activos

| Activo | Por qué importa |
|---|---|
| Contenido de voz | Privacidad; jamás debe persistir ni filtrarse (INV-001) |
| Clave privada de identidad | Suplantación total del usuario |
| Claves de sesión y nonces | Descifrado/repetición de sesiones |
| Lista de contactos y políticas | Grafo social; revela relaciones |
| Presencia y disponibilidad | Rastreo físico y patrones de vida |
| Control del receptor (DND, bloqueo, cuotas) | Protección contra acoso (INV-003, INV-007) |
| Consentimiento de datos móviles | Costos inesperados |

## 2. Fronteras de confianza

```text
[Usuario] ⇄ [UI Flutter] ⇄ [Núcleo Dart] ⇄ [Puentes] ⇄ [Android nativo] ⇄ [SO / otras apps]
                                         ⇅
                              [Red local hostil] ⇄ [Pares (pueden ser maliciosos)]
                                         ⇅ (F3)
                                  [Relay no confiable]
```

Todo lo que cruza la red se trata como hostil hasta autenticarlo. Un par emparejado autenticado sigue siendo
no confiable respecto a cuotas y política (cliente modificado).

## 3. Amenazas y mitigaciones

STRIDE aplicado + tabla de spec §14.

| ID | Amenaza | Categoría | Mitigación | Estado |
|---|---|---|---|---|
| T-01 | Persona no autorizada en la misma Wi-Fi escucha o inyecta audio | I, T, S | Handshake autenticado mutuo + AEAD antes de cualquier audio (ADR-0006) | Diseño |
| T-02 | Repetición de paquetes de control/voz capturados | T | Contadores + ventana anti-replay; claves por sesión | Diseño |
| T-03 | Cliente modificado ignora DND o cuotas | E | Política y cuotas evaluadas solo en el receptor (INV-007) | Diseño |
| T-04 | Contacto abusivo (spam de voz o Zumbidos) | DoS, acoso | Bloquear/silenciar desde pantalla y notificación; cuotas; DND sin bypass | Diseño |
| T-05 | Rastreo de presencia por terceros en LAN | I | Nombre de servicio aleatorio por arranque, sin TXT; reconocimiento por handshake autenticado (OQ-004, ADR-0007). Siguen visibles la IP y la MAC aleatorizada por red: riesgo residual | Diseño (verificado en F0.2) |
| T-06 | Dispositivo extraviado | I | Clave envuelta por Keystore; sin backups; revocación y re-emparejamiento | Diseño |
| T-07 | Suplantación en emparejamiento (QR fotografiado, MITM) | S | `pairing_nonce` de un solo uso como PSK de IKpsk1, expiración obligatoria, SAS ≥ 48 bits comparado entre pantallas (ADR-0006 C3–C4). Quien fotografía el QR tiene lo mismo que el invitado legítimo: la comparación humana del SAS es la última defensa (T-21) | Diseño |
| T-08 | Fuga de audio o claves por logs, crash dumps, cachés, backups | I | ADR-0005, logging sanitizado, `allowBackup=false`, sin SDKs de crash | Parcial (F0.0) |
| T-09 | Otra app invoca componentes de NearTalk (intents, servicio, acciones de notificación) | E | Componentes `exported=false` salvo launcher; `PendingIntent.FLAG_IMMUTABLE`; acciones de notificación sin parámetros controlables desde fuera | Diseño |
| T-10 | Parser de red o QR explotado con entradas malformadas | T, DoS | Parsers estrictos con límites; tests con entradas aleatorias; código nativo mínimo | Diseño |
| T-11 | Suplantación de nombre visible (homógrafos, overrides bidi) | S | Alias local; saneado de `display_name` (OQ-010); huella visible | Abierto |
| T-12 | Escucha maliciosa en canal público | I | Advertencia obligatoria, banda persistente, sin promesa de confidencialidad (INV-009) | Diseño |
| T-13 | Saturación o suplantación en canal público | DoS, S | Límite de duración, backoff, sin identidad atribuida (OQ-005/006) | Abierto |
| T-14 | Relay curioso (F3) | I | E2E; relay solo ve metadatos mínimos | Futuro |
| T-15 | Consumo de datos móviles sin permiso | — | Consentimiento independiente, desactivado por defecto (DP-011) | Diseño |
| T-16 | Dependencia comprometida (supply chain) | T | Política de dependencias, `pubspec.lock` versionado, revisión de cambios, Dependabot | Parcial (F0.0) |
| T-17 | Interrupción en situación sensible (sonar en mal momento) | — | DND sin bypass, respeto a DND del sistema y llamadas, control de pantalla bloqueada | Diseño |
| T-18 | Notificación en pantalla bloqueada revela con quién hablas | I | `VISIBILITY_PRIVATE` + versión pública genérica (OQ-009) | Abierto |
| T-19 | Inundación o repetición del mensaje 1 del handshake (CPU, batería, acciones repetibles) | DoS, T | Límite de tasa por origen y global antes de cualquier DH; carga del mensaje 1 no confiable; ninguna acción visible hasta el primer paquete de transporte válido (ADR-0006 C2) | Diseño |
| T-20 | Material de claves residual en el heap de Dart tras la sesión | I | Riesgo residual aceptado ante un sistema comprometido (spec §7); mitigación parcial con destrucción explícita y memoria nativa `sodium_malloc` para claves de larga vida (puertas de ADR-0006) | Aceptado |
| T-21 | Atacante con la foto del QR que intenta igualar el SAS en un ataque de intermediario | S | SAS ≥ 48 bits derivado con HKDF, QR de un solo uso con expiración corta, comparación obligatoria entre pantallas físicas (ADR-0006 C4) | Diseño |

## 4. Controles por área

- **Criptografía:** solo bibliotecas auditadas; ninguna primitiva propia; patrones estándar; vectores de prueba
  oficiales; nonces nunca reutilizados; claves de sesión efímeras (ADR-0006).
- **Almacenamiento:** clasificación de `architecture.md` §8; identidad envuelta por Keystore; escritura atómica.
- **Comunicaciones:** E2E sobre cualquier transporte; en LAN no se usa TLS (AS-010); hacia Internet (F3) TLS 1.3
  además de E2E; nunca HTTP en claro (`usesCleartextTraffic="false"` cuando exista código HTTP; los sockets locales no dependen
  de ese ajuste y siempre van cifrados por E2E).
- **Validación de entradas:** `design.md` §14.
- **Autenticación/autorización:** `architecture.md` §10.
- **Logging seguro:** `architecture.md` §12; prohibido registrar audio, claves, nonces, payloads, QR, claves
  públicas completas, nombres de contacto o IPs en release.
- **Plataforma Android:** `allowBackup=false`, reglas de extracción vacías, componentes no exportados,
  `PendingIntent` inmutables, sin `WebView`, sin portapapeles para claves (salvo acción explícita del usuario),
  `FLAG_SECURE` en la pantalla que muestra el QR de emparejamiento (evita capturas y la vista de recientes).

## 5. Permisos del sistema

Cada permiso se añade al manifest **solo** en la fase que lo necesita y con su fila aquí. Se solicita en
contexto, explicando el beneficio (spec §12).

| Permiso | Para qué | Fase | Cuándo se pide |
|---|---|---|---|
| `INTERNET` | Sockets locales (Android lo exige también para LAN) | F1.5 | Instalación (normal) |
| `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE` | Detectar red local y transporte | F1.5 | Instalación (normal) |
| `CHANGE_WIFI_MULTICAST_STATE` | `MulticastLock` para mDNS/NSD, solo si F0.4 demuestra que hace falta en API 29–32 (en API ≥ 33 lo toma `NsdService`; ADR-0007) | F1.5, condicional | Instalación (normal) |
| `RECORD_AUDIO` | Hablar | F1.7 | Primer PTT |
| `CAMERA` | Escanear QR con `flutter_zxing` (ADR-0011) | F1.3 | Al abrir el escáner |
| `POST_NOTIFICATIONS` (API 33+) | Notificación persistente y acciones | F1.8 | Al activar `AVAILABLE` en segundo plano |
| `FOREGROUND_SERVICE` + tipo(s) (`MEDIA_PLAYBACK`, `MICROPHONE`) | Recibir con pantalla bloqueada | F1.8 | Instalación; tipos según F0.4 |
| `WAKE_LOCK` | Mantener CPU durante una sesión activa | F1.8 (si F0.4 lo exige) | Instalación |
| `BLUETOOTH_CONNECT` (API 31+) | Ruta de audio Bluetooth | F2.2 | Al elegir salida BT |
| `NEARBY_WIFI_DEVICES` (API 33+) / ubicación (API < 33) | Wi-Fi Direct / Aware | F3 | Al activar ese transporte |
| `ACCESS_LOCAL_NETWORK` (Android 17, `targetSdk` 37+) | Todo tráfico LAN (TCP/UDP, mDNS); NearTalk necesita conexiones entrantes, por lo que el selector del sistema no basta (R-017) | Al subir `targetSdk` a 37 | Al pasar a `AVAILABLE` o al emparejar por primera vez |

Prohibidos: contactos del teléfono, ubicación para LAN, almacenamiento externo, `READ_PHONE_STATE` (el estado de
llamada se obtiene vía foco de audio), cualquier permiso de publicidad.

## 6. OWASP Mobile Top 10 (2024) / MASVS

| Riesgo OWASP | Aplicación en NearTalk | Control |
|---|---|---|
| M1 Uso inadecuado de credenciales | No hay credenciales de servicio; claves de identidad | Keystore, sin secretos en código (`SECURITY.md`) |
| M2 Supply chain | Paquetes pub, Gradle, binarios nativos | `RULES.md` §6, lockfile, revisión, Dependabot |
| M3 Autenticación/autorización inseguras | Emparejamiento y política | ADR-0006, `architecture.md` §10 |
| M4 Validación de entrada/salida | Wire format, QR, nombres | `design.md` §14, tests con entradas malformadas |
| M5 Comunicación insegura | LAN hostil | E2E obligatorio antes de audio |
| M6 Controles de privacidad | Voz, presencia, grafo social | INV-001/002, OQ-004, sin telemetría |
| M7 Protección binaria | App FOSS: la ofuscación no es control de seguridad | No se depende del secreto del código |
| M8 Configuración insegura | Manifest, backups, componentes exportados | §4 (plataforma), revisión del manifest fusionado |
| M9 Almacenamiento inseguro | Claves y contactos | ADR-0005, almacenamiento cifrado |
| M10 Criptografía insuficiente | Protocolo propio sobre primitivas | ADR-0006, revisión externa antes de v1.0 |

Categorías MASVS v2 cubiertas: STORAGE, CRYPTO, AUTH, NETWORK, PLATFORM, CODE, PRIVACY. RESILIENCE no es objetivo (app FOSS).

## 7. Revisión y actualización de dependencias

- Antes de añadir: checklist de `RULES.md` §6 (incluye licencia y si arrastra servicios de Google).
- Semanal (Dependabot cuando exista remoto) o al inicio de cada fase: `flutter pub outdated`; actualizar
  parches enseguida, menores por fase, mayores con PR propio y pruebas completas.
- Avisos de seguridad (GitHub Advisories, OSV) se atienden en ≤ 7 días si afectan a código alcanzable.

## 8. Pendientes de seguridad

OQ-005/006 (canal público), OQ-009 (notificaciones), OQ-010 (nombres), puertas de ADR-0006 antes de promover la
cripto a `lib/core/crypto` (F1.2), revisión externa del protocolo antes de v1.0.
