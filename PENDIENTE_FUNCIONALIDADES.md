# Velora 1.0 — Funcionalidades pendientes / a medias

Inventario del frontend iOS (`Velora1.0/Velora_1.0/Velora/`) frente a lo que ya está cableado al API del server.

Última actualización calidad P1: 2026-08-09.

---

## Ya funciona (frontend + API)

- Auth JWT vía `/v1/auth/dev` (DEBUG) y **Sign in with Apple** → `POST /v1/auth/apple`
- Refresh automático de access token (`POST /v1/auth/refresh`)
- Logout (`POST /v1/auth/logout`)
- **Delete account** → `DELETE /v1/me` (+ limpieza local)
- **Report** → `POST /v1/users/{id}/report` (+ block)
- Onboarding → perfil, fotos (vía API `/content`), **GPS real** (`LocationService` + `PUT /v1/me/location`), preferencias, complete
- Edit profile → sync perfil + fotos + **altura / religión**
- Preferencias de discovery (verifiedOnly / appleOnly / dealbreakers) → API
- **Ocupación** sync (`occupation` + `show_occupation` en profile; V014)
- Feed / swipes / matches / chat (**WebSocket** realtime + **inbox** `GET /v1/conversations`)
- Block / unmatch
- **Entitlement server** gobierna el paywall (`GET /v1/billing/entitlement` + trial + `app-store/verify`)
- **Push token** register/unregister — requiere `.p8` en server y dispositivo real
- **Hydrate** tras login: `GET /v1/me` + `/v1/me/profile` + prefs + privacy
- **Privacy** → `GET/PUT /v1/me/privacy` (pause / incognito sacan del discovery)
- **Selfie verification** flag **on** (`VeloraFeatureFlags.selfieVerificationEnabled`)

---

## P0 checklist (producción)

- [x] Apple Sign-In → API (cliente)
- [x] Release oculta email/recovery; DEBUG mantiene `/v1/auth/dev`
- [x] Delete account API
- [x] Reports API
- [x] Paywall = entitlement API + verify JWS
- [x] Product ID `com.velora.dating.lifetime` + bundle `com.velora.dating`
- [x] Push token client wiring
- [ ] Apple Developer: App ID + Sign in with Apple + Push + IAP producto creado  
  → guía paso a paso barata: [`GUIA_INFRA_BARATA_P0.md`](GUIA_INFRA_BARATA_P0.md)
- [ ] Server `.env`: APNs `.p8`, `VELORA_APNS_ENABLED=true`, bundle id  
  → misma guía, pasos 3 y 5
- [ ] HTTPS dominio antes de Review  
  → misma guía, paso 5
- [ ] Sandbox checklist: login Apple, trial, compra, report, delete, push en device  
  → [`CHECKLIST_P0_SANDBOX.md`](CHECKLIST_P0_SANDBOX.md)

---

## Sigue pendiente (no P0)

### Auth email real + recovery

No existen endpoints en el backend. Epic aparte (passwords, SMTP, reset tokens).

### Calidad producto — Lote 1–3 (código)

- [x] GPS real (CoreLocation; sin Miami fijo)
- [x] Prefs verifiedOnly / appleOnly / dealbreakers
- [x] Altura / religión / **ocupación** sync
- [x] Entitlement API → paywall
- [x] `GET /v1/me` + profile hydrate + `fetchInbox`
- [x] Privacy sync (`V013__privacy.sql` + `/v1/me/privacy`)
- [x] Selfie flag on — ver [`PENDIENTE_VERIFICACION_SELFIE.md`](PENDIENTE_VERIFICACION_SELFIE.md) (UX device + opcional server-side)

Redeploy del server (V013 + V014): [`PASOS_REDEPLOY_SERVER.md`](PASOS_REDEPLOY_SERVER.md)

### P2 / P3

- [x] WebSocket chat (`/v1/ws` + `VeloraRealtimeService`)
- match lifecycle server, zodiaco sync, etc.

---

## Infra que debes hacer tú (no es código)

Guía paso a paso para el tío (Apple + dominio + servidor + APNs):

→ **[`README_TIO_APP_STORE.md`](../README_TIO_APP_STORE.md)** (raíz del repo Velora)

Resumen:
1. App ID `com.velora.dating` en Apple Developer + capabilities.
2. APNs Auth Key `.p8` → montar en server y activar vars.
3. Dominio HTTPS delante del API antes de Review.
4. (Pagos: ver sección **Pagos** en [`README_TIO_APP_STORE.md`](../README_TIO_APP_STORE.md); IAP, no Apple Pay para el paywall.)
