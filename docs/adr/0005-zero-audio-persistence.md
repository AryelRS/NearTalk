# ADR-0005: Persistencia cero de audio y política de datos locales

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** arquitectura (mandato de spec)
- **Relacionado:** INV-001, INV-002, spec §7, FR-005, NFR-003, NFR-007, R-007

## Contexto

La spec exige que PCM, frames Opus, jitter buffers y claves de sesión nunca se escriban en archivos, bases de
datos, cachés, crash dumps ni logs, y que no exista UI de reproducción. Hay que convertirlo en reglas verificables.

## Decisión

1. **Clasificación de datos** (`architecture.md` §8): solo se persisten identidad (envuelta por Keystore),
   contactos con su política y ajustes. Todo lo demás vive en memoria.
2. **Módulos efímeros**: `core/{audio,session,crypto,protocol,transport}` no pueden usar APIs de almacenamiento
   (guardrail automático en `tool/check.sh`).
3. **Tipos de audio y claves de sesión** no implementan serialización a JSON ni `toString` con contenido; se
   sobrescriben con ceros al liberar cuando el lenguaje lo permita (nativo) y se sueltan referencias en Dart.
4. **Nativo**: buffers de captura/reproducción en RAM, tamaño mínimo estable; sin `MediaRecorder` ni archivos temporales.
5. **Plataforma**: `android:allowBackup="false"` + `data_extraction_rules.xml` excluyendo todo; sin crash
   reporting de terceros; logs sanitizados (`architecture.md` §12).
6. **UI**: prohibidas acciones `reproducir`, `historial`, `mensaje perdido`, `descargar`, `reenviar` para voz.
7. **Cuotas de Zumbido** en memoria: reiniciar el proceso las reinicia; aceptado porque el receptor sigue
   aplicando DND/bloqueo y el abuso requiere reinicios del receptor, no del emisor.

## Consecuencias

- Reinstalar o cambiar de teléfono implica re-emparejar (AS-004).
- Un test de inspección (F1.9) recorre el directorio de datos de la app tras sesiones y falla si encuentra
  archivos nuevos o contenido no clasificado.

## Validación

Guardrails en CI desde F0.0; test de inspección de almacenamiento y revisión de logcat en la demo P0 (spec §17).
