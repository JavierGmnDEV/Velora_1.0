# Verificación con selfie

## Estado actual

La verificación en vivo (selfie vs foto principal con Vision en el dispositivo) está **activada**.

- Flag: `VeloraFeatureFlags.selfieVerificationEnabled = true`
- En onboarding se exige selfie tras tener foto de perfil (si el flag está on).
- Código: `PhotoVerificationViews.swift`, `PhotoVerificationService.swift`.

## Qué queda (no bloquea el flag)

1. Probar en **dispositivo real** (cámara frontal); en simulador el fallback es galería.
2. (Recomendado) Re-verificar en el **backend** con un modelo serio; el check local es un gate anti-catfishing del cliente.
3. Decidir si el selfie se sube al server (hoy no se sube; solo se usa en el dispositivo).

## Cómo apagarlo otra vez

```swift
// VeloraFeatureFlags.swift
static let selfieVerificationEnabled = false
```
