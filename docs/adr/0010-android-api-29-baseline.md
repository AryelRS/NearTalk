# ADR-0010: Android 10 (API 29) como versión mínima

- **Estado:** Accepted
- **Fecha:** 2026-10-06
- **Decisores:** propietario del producto (DP-009)
- **Relacionado:** DP-009, ADR-0002, ADR-0008, R-003, R-017

## Contexto

Flutter 3.44 genera proyectos con `minSdk` 24. Cada versión antigua soportada añade ramas de compatibilidad en
lo que más riesgo tiene en NearTalk: servicios foreground, audio en tiempo real y conectividad local.

## Opciones consideradas

1. **API 24/26** (Android 7/8): más dispositivos; comportamiento de segundo plano, audio y red más heterogéneo.
2. **API 29** (Android 10): tipos de servicio foreground declarados en el manifest, encoder Opus de `MediaCodec`
   disponible como alternativa, TLS 1.3 por defecto, APIs de red modernas; cubre la gran mayoría de dispositivos
   activos.
3. **API 31+**: aún más simple, pero excluye demasiados dispositivos útiles en emergencias.

## Decisión

`minSdk = 29` en `android/app/build.gradle.kts`. `targetSdk`/`compileSdk` siguen los valores de Flutter (hoy 36).
No se optimiza para Android 8/9.

## Consecuencias

- Menos ramas de compatibilidad y matriz de pruebas centrada en versiones modernas.
- Se reconsidera bajar a API 26 **solo** si F0.3/F0.4 aportan evidencia de valor real sin complejidad importante
  (nuevo ADR que reemplace a este).
- Subir `targetSdk` a 37 (Android 17) exigirá el permiso `ACCESS_LOCAL_NETWORK` (R-017, ADR-0007).

## Validación

APK debug verificado con `minSdkVersion:'29'` (`aapt2 dump badging`). Los dispositivos de prueba deben ser
Android 10+; se registran en `docs/testing.md` §7.
