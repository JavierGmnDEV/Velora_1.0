# Checklist Sandbox / QA — P0 producción

Ejecutar en **dispositivo real** cuando sea posible (APNs y Sign in with Apple reales). Simulador: DEBUG login + report/delete/entitlement vía API.

## Precondiciones

- [ ] Backend UP: `curl -fsS http://73.245.91.155/actuator/health`
- [ ] App instalada con bundle `com.velora.dating`
- [ ] (Opcional) APNs `.p8` en server y `VELORA_APNS_ENABLED=true`

## Auth

- [ ] DEBUG: Entrar como Javier → feed o onboarding sin "token expired"
- [ ] Device: Sign in with Apple → JWT guardado → onboarding o tabs
- [ ] Cerrar app y reabrir → refresh automático si el access expiró

## Billing

- [ ] Tras login: `GET /v1/billing/entitlement` tiene `has_access` (trial o lifetime)
- [ ] Paywall bloquea tabs solo si `has_access=false`
- [ ] Sandbox compra lifetime → `verify` → `access_type=lifetime`
- [ ] Reinstalar + mismo Apple ID: trial no se reinicia (anti-abuso)

## Safety

- [ ] Reportar perfil → 202 en API; usuario bloqueado
- [ ] Eliminar cuenta → `DELETE /v1/me` 204; sesión local limpia; re-login Apple = usuario nuevo

## Push

- [ ] Tras login, fila en `device_tokens` (query DB o logs)
- [ ] Match mutuo genera push en Sandbox (device real)
- [ ] Logout borra / deja de usar el token

## Comando E2E onboarding (sin Apple)

```bash
API=http://73.245.91.155 python3 backend/scripts/test_ios_onboarding_e2e.py
```

Debe salir `OK — onboarding E2E green`.
