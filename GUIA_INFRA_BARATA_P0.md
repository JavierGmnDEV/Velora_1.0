# Guía barata: completar infra P0 (Apple + HTTPS + APNs)

Objetivo: dejar Velora lista para **TestFlight / App Store Review** gastando lo mínimo.

El código P0 del cliente ya está. Esto es **solo lo que haces tú** fuera del repo.

Fecha: 2026-08-09.

---

## Presupuesto realista (mínimo)

| Concepto | ¿Obligatorio? | Coste aprox. | Notas |
|----------|---------------|--------------|--------|
| **Apple Developer Program** | Sí (para App Store / TestFlight / Sign in with Apple / IAP / Push reales) | **~99 USD / año** | No hay atajo legal para publicar en App Store |
| Dominio (`api.…`) | Sí para Review con HTTPS | **~1–12 USD / año** | Cloudflare Registrar, Namecheap, Porkbun (elige el más barato `.com`/`.app`) |
| Certificado HTTPS | Sí | **0 USD** | Let's Encrypt (Caddy o Certbot) |
| VPS / server Ubuntu | Ya lo tienes | 0 extra | IP `73.245.91.155` |
| APNs Auth Key `.p8` | Sí para push | **0 USD** | Incluido en la membresía Apple |
| Producto IAP | Sí para cobro | **0 USD crear** | Apple se queda ~15–30% de cada venta |
| Email/SMTP auth | No en este plan | — | Auth prod = Apple |

**Total mínimo para Review:** ≈ **99 USD (Apple) + ~10 USD (dominio el primer año)**  
Todo lo demás puede ser gratis.

No compres: certificados SSL de pago, APNs “premium”, CI de pago, ni un segundo servidor solo para esto.

---

## Orden recomendado (barato y sin bloqueos)

```text
1) Pagar Apple Developer (si aún no)
2) App ID + capabilities + .p8
3) App en App Store Connect + IAP lifetime
4) Dominio barato → DNS → HTTPS (Let's Encrypt)
5) Pegar .p8 / vars en el Ubuntu y redeploy
6) Apuntar la app a https://api.tudominio.com
7) TestFlight Sandbox → checklist
```

---

## Paso 1 — Apple Developer Program (~99 USD/año)

1. Entra a [developer.apple.com/programs](https://developer.apple.com/programs/).
2. Inscríbete con el Apple ID que usarás para la app (cuenta individual está bien al inicio).
3. Paga la membresía anual.
4. Anota tu **Team ID** (Membership details).

Sin esto no puedes: Sign in with Apple en device real, IAP Sandbox serio, Push reales, ni subir a TestFlight.

**Ahorro:** una sola cuenta para todo (no abras Organization LLC solo por la app).

---

## Paso 2 — App ID + capabilities (0 USD)

1. [developer.apple.com/account](https://developer.apple.com/account) → **Certificates, Identifiers & Profiles** → **Identifiers** → **+**.
2. App IDs → App → Continue.
3. Description: `Velora`.
4. Bundle ID: **Explicit** → `com.velora.dating` (debe coincidir con Xcode).
5. Capabilities a marcar:
   - **Sign In with Apple**
   - **Push Notifications**
   - **In-App Purchase** (suele venir implícito; confírmalo)
6. Register / Save.

En Xcode (Mac):

1. Target **Velora** → Signing & Capabilities.
2. Team = tu cuenta de pago.
3. Bundle Identifier = `com.velora.dating`.
4. Capabilities: Sign in with Apple, Push Notifications (el proyecto ya tiene entitlements básicos).

---

## Paso 3 — Clave APNs `.p8` (0 USD)

Una sola key sirve para Sandbox y Production.

1. Developer → **Keys** → **+**.
2. Nombre: `Velora APNs`.
3. Marca **Apple Push Notifications service (APNs)**.
4. Continue → Register.
5. **Descarga el `.p8` ahora** (solo se descarga una vez). Guárdalo en un sitio seguro (no lo subas a GitHub público).
6. Anota:
   - **Key ID** (ej. `AB12CD34EF`)
   - **Team ID**
   - Nombre del archivo (ej. `AuthKey_AB12CD34EF.p8`)

### En el Ubuntu

```bash
# Copia el .p8 al server (ajusta usuario/ruta)
scp AuthKey_XXXXX.p8 USUARIO@73.245.91.155:~/Backend/Velora/backend/certs/

cd ~/Backend/Velora/backend
nano .env
```

Añade / ajusta:

```bash
VELORA_APPLE_BUNDLE_ID=com.velora.dating
VELORA_APNS_ENABLED=true
VELORA_APNS_TEAM_ID=TU_TEAM_ID
VELORA_APNS_KEY_ID=TU_KEY_ID
VELORA_APNS_SIGNING_KEY_RESOURCE=file:/etc/velora/certs/AuthKey_XXXXX.p8
```

El compose ya monta `./certs` en `/etc/velora/certs` (ver `docker-compose.prod.yml`). El archivo debe existir ahí.

Redeploy:

```bash
docker compose -f docker-compose.prod.yml --env-file .env up -d --force-recreate api worker
```

Detalle técnico: `backend/services/notification/CONEXION_REAL.md`.

**Ahorro:** no crees certificados APNs antiguos (.p12) por entorno; el `.p8` basta.

---

## Paso 4 — App Store Connect + IAP (0 USD crear)

1. [appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **My Apps** → **+** → New App.
2. Platforms: iOS.
3. Name: `VELORA` (o el disponible).
4. Bundle ID: selecciona `com.velora.dating`.
5. SKU: `velora1` (interno, lo que quieras).

### Producto lifetime

1. App → **Monetization** → **In-App Purchases** → **+**.
2. Type: **Non-Consumable**.
3. Reference name: `Velora Lifetime`.
4. Product ID: **`com.velora.dating.lifetime`** (exacto; ya está en el código).
5. Price: elige un tier (ej. ~9.99 USD).
6. Localizations ES/EN (nombre + descripción cortas).
7. Review screenshot si lo pide (captura del paywall vale).
8. Submit / Ready to Submit junto con la app.

**Ahorro:**

- Un solo IAP (lifetime). Sin suscripciones (más complejidad y comisiones recurrentes).
- Prueba en **Sandbox** con un Apple ID de prueba (Users and Access → Sandbox) — no pagas de verdad.

Webhook (cuando tengas HTTPS):

```text
https://api.TUDOMINIO.com/v1/billing/app-store/notifications
```

Ver `backend/services/billing/CONEXION_REAL.md`.

---

## Paso 5 — Dominio barato + HTTPS (Let's Encrypt = 0 USD)

App Store / ATS: la app en producción debe hablar **HTTPS**. HTTP por IP sirve para QA, no para Review serio.

### 5.1 Compra el dominio más barato

Opciones habituales baratas: **Porkbun**, **Cloudflare Registrar**, **Namecheap**.

Ejemplos de nombres:

- `api.veloraapp.com`
- `api.tudominio.com`

No necesitas un dominio “premium”. Un `.com` barato o un `.dev`/`.app` en oferta basta.

### 5.2 DNS

En el panel del dominio, registro **A**:

| Tipo | Nombre | Valor |
|------|--------|--------|
| A | `api` | `73.245.91.155` |

Espera propagación (minutos a unas horas). Prueba:

```bash
dig +short api.tudominio.com
# debe devolver 73.245.91.155
```

### 5.3 HTTPS en el server (elige UNA opción)

Si tu IP de casa **cambia**, no uses solo un registro A. Opciones gratis:

1. **Cloudflare Tunnel** (recomendado): nameservers del dominio → Cloudflare Free; `cloudflared` en el Ubuntu hacia nginx/`localhost:18080`. La IP dinámica deja de importar.
2. DynDNS (actualizar el A cuando cambie la IP).
3. Certificado Let's Encrypt delante de nginx/NPM si ya apuntas un A estable.

#### Opción A — Ya usas Nginx Proxy Manager (NPM)

1. En NPM: Proxy Host → Domain `api.tudominio.com` → forward a `127.0.0.1:18080` (o el upstream que ya uses).
2. SSL → Request certificate (Let's Encrypt) → Force SSL.
3. WebSocket support ON si más adelante usas `/v1/ws`.

Coste: **0**.

#### Opción B — Caddy del compose (Let's Encrypt automático)

En `.env` del backend:

```bash
VELORA_SITE_ADDRESS=api.tudominio.com
```

```bash
docker compose -f docker-compose.prod.yml --env-file .env --profile caddy up -d --wait
curl -fsS https://api.tudominio.com/actuator/health
```

Ojo: si NPM ya ocupa 80/443, **no** levantes Caddy a la vez. Usa solo NPM **o** solo Caddy.

#### Opción C — Nginx + Certbot

Ver `backend/RUNBOOK.md` §8.2.

### 5.4 Apuntar la app al HTTPS

En [VeloraConfig.swift](Velora1.0/Velora_1.0/Velora/Velora/Services/VeloraConfig.swift) (cuando el dominio esté vivo):

```swift
// Sustituir serverIP HTTP por:
static var apiBaseURL: URL {
  URL(string: "https://api.tudominio.com")!
}
```

(Puedes dejar la IP HTTP solo en `#if DEBUG` si quieres QA local barato.)

También:

```bash
VELORA_MEDIA_DELIVERY_BASE_URL=https://api.tudominio.com
```

en el `.env` del server + recreate `api`/`worker`.

---

## Paso 6 — Checklist mínimo antes de TestFlight

- [ ] `https://api.…/actuator/health` → UP
- [ ] Sign in with Apple en **iPhone real** → entra a onboarding/tabs
- [ ] Trial: entitlement con `has_access`
- [ ] IAP Sandbox: compra lifetime → app desbloquea
- [ ] Report / delete cuenta funcionan
- [ ] Push: tras login hay fila en `device_tokens` (y llega un match push si APNs enabled)
- [ ] E2E onboarding (opcional contra HTTPS):

```bash
API=https://api.tudominio.com python3 backend/scripts/test_ios_onboarding_e2e.py
```

Checklist más detallada: [CHECKLIST_P0_SANDBOX.md](CHECKLIST_P0_SANDBOX.md).

---

## Qué puedes posponer para no gastar

| Ítem | ¿Se puede esperar? |
|------|---------------------|
| Dominio “bonito” / marca cara | Sí — cualquier dominio barato sirve |
| Push en el primer TestFlight interno | Sí temporalmente (`VELORA_APNS_ENABLED=false`); actívalo antes de Review si prometes notificaciones |
| Webhook de reembolsos IAP | Mejor tenerlo; si no, verify del cliente cubre la compra inicial |
| Email/password + SMTP | Sí — fuera de P0 (auth = Apple) |
| Segundo VPS / CDN / S3 de pago | Sí — MinIO + API en el Ubuntu alcanza al inicio |

**No pospongas:** membresía Apple + bundle correcto + HTTPS para la build que mandas a Review.

---

## Errores caros a evitar

1. Comprar certificados SSL de pago → Let's Encrypt es suficiente.
2. Crear muchos App IDs / keys de más → uno de cada.
3. Subir el `.p8` a un repo público.
4. Poner Caddy y NPM pelearse por el puerto 443.
5. Product ID distinto a `com.velora.dating.lifetime` (rompe verify).
6. Bundle distinto a `com.velora.dating` (rompe Apple Sign-In / Push / IAP).

---

## Resumen en una frase

**Pagas ~99 USD/año a Apple + un dominio barato; el resto (HTTPS, APNs key, IAP) es configuración gratis sobre el server que ya tienes.**
