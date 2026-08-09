# Pendiente: reactivar verificación con selfie

## Estado actual

La verificación en vivo (selfie vs foto principal con Vision en el dispositivo) está **desactivada**.

- Flag: `VeloraFeatureFlags.selfieVerificationEnabled = false`
- En onboarding solo se exige al menos una foto de perfil.
- El código de UI y de Vision permanece en el proyecto (`PhotoVerificationViews.swift`, `PhotoVerificationService.swift`) para reactivarlo sin reescribirlo.

## Qué hay que hacer más adelante

1. Poner `VeloraFeatureFlags.selfieVerificationEnabled = true`.
2. Comprobar que el paso de fotos del onboarding vuelve a exigir selfie y muestra el botón / sheet.
3. (Recomendado) Re-verificar en el **backend** con un modelo serio; el check local es solo un gate anti-catfishing del cliente.
4. Decidir si el selfie se sube al server (hoy no se sube; solo se usa en el dispositivo).
5. Probar en dispositivo real (cámara frontal); en simulador el fallback es elegir una foto de la galería.

## Por qué se apagó

El flujo de onboarding (fotos + selfie) estaba poco pulido y bloqueaba el alta mientras se cableaba el resto al backend. Se deja apagado a propósito hasta estabilizar UX y, idealmente, verificación server-side.
