# Chat con backend en producción — cambios pendientes

Guía de lo que hay que hacer cuando el backend esté desplegado en el servidor y la app iOS deba usar el chat real (no demo).

**App:** `Velora1.0/Velora_1.0/Velora/`  
**Backend:** `backend/services/chat/` (+ Postgres, Redis, MinIO)  
**Fecha:** 2026-08-22

Documentos relacionados:

- Infra general (HTTPS, APNs, dominio): [`GUIA_INFRA_BARATA_P0.md`](GUIA_INFRA_BARATA_P0.md)
- Redeploy del server: [`PASOS_REDEPLOY_SERVER.md`](PASOS_REDEPLOY_SERVER.md)
- Checklist TestFlight: [`CHECKLIST_P0_SANDBOX.md`](CHECKLIST_P0_SANDBOX.md)
- Contrato REST/WS del chat: [`backend/services/chat/PLAN.md`](../../backend/services/chat/PLAN.md)

---

## Resumen en una frase

**El chat iOS ya está cableado al API** cuando hay sesión JWT y `RemoteDirectory`. Lo que falta es sobre todo **infra + configuración** (HTTPS, migraciones, APNs) y **unos cables finos** en el cliente (marcar leído en servidor, paginación, deep links).

---

## 1. Estado actual

### Ya implementado (app ↔ backend)

| Funcionalidad | Cliente | Backend |
|---------------|---------|---------|
| Enviar texto | `AppState.send` → `VeloraApiClient.sendMessage` | `POST /v1/conversations/{id}/messages` |
| Enviar foto | `AppState.sendImage` → upload + send | `POST …/attachments/upload-url` + `PUT …/content` |
| Preview antes de enviar foto | `ChatPhotoSendPreviewSheet` (solo UI; no toca backend) | — |
| Ver una sola vez | `markMessageMediaViewed` | `POST …/messages/{id}/view-media` |
| Inbox | `refreshInboxFromBackend` | `GET /v1/conversations?limit=50` |
| Historial al abrir chat | `refreshConversationFromBackend` | `GET …/messages?limit=100` |
| Regla de 5 mensajes | Validación local + `serverCanSend` / WS | Transaccional en servidor (`429 QUICK_MESSAGE_LIMIT`) |
| Tiempo real | `VeloraRealtimeService` | `GET /v1/ws?token=…` + Redis fan-out |
| Eventos WS | `message.created`, `conversation.state_updated`, `match.*` | Outbox → WS |
| Reintentar mensaje fallido | `retryMessage` | Mismo POST con `client_message_id` idempotente |
| Unmatch / block | `VeloraApiClient.unmatch` | Cierra conversación |

### Modo demo vs backend live

```swift
// AppState.swift
var isUsingDemoData: Bool { !directory.isLive }
```

| Modo | Cuándo | Chat |
|------|--------|------|
| **Demo** | Sin token JWT al arrancar (`SampleDirectory`) | Todo local; `simulateReply` disponible |
| **Live** | Tras login (`RemoteDirectory` + `AuthTokenStore`) | REST + WebSocket + adjuntos reales |

Las vistas `ChatView`, `MessagesView`, `MatchesView` y `DiscoverView` solo llaman al backend si `!isUsingDemoData`.

---

## 2. Cambios en el servidor (bloqueantes)

### 2.1 Migraciones de base de datos

Asegurarse de que Flyway haya aplicado **al menos** estas migraciones de chat:

| Migración | Contenido |
|-----------|-----------|
| `V009__chat.sql` | `conversations`, `conversation_members`, `messages` |
| `V015__chat_attachments.sql` | Metadatos de adjuntos + storage keys |
| `V016__message_view_once.sql` | `view_once`, `viewed_at` |

> El doc [`PASOS_REDEPLOY_SERVER.md`](PASOS_REDEPLOY_SERVER.md) menciona V013–V014 (privacy/ocupación). **No sustituye** V009–V016 del chat.

Verificar en el server:

```bash
docker compose -f docker-compose.prod.yml exec postgres psql -U velora -d velora \
  -c "SELECT version, description FROM flyway_schema_history WHERE version IN ('009','015','016');"
```

### 2.2 Variables de entorno (`.env`)

Plantilla: `backend/.env.example`  
Producción: `backend/services/app/src/main/resources/application-prod.yml`

Variables **necesarias para chat**:

```bash
# Auth (Bearer + WebSocket)
VELORA_JWT_PRIVATE_KEY=...
VELORA_JWT_PUBLIC_KEY=...

# Datos
DB_PASSWORD=...
REDIS_PASSWORD=...

# Adjuntos de chat (MinIO/S3)
VELORA_STORAGE_ENDPOINT=http://minio:9000
VELORA_STORAGE_ACCESS_KEY=...
VELORA_STORAGE_SECRET_KEY=...
VELORA_STORAGE_BUCKET=velora-photos
VELORA_MEDIA_DELIVERY_BASE_URL=https://api.tudominio.com

# Push cuando el usuario está offline (WS caído)
VELORA_APNS_ENABLED=true
VELORA_APNS_TEAM_ID=...
VELORA_APNS_KEY_ID=...
VELORA_APNS_SIGNING_KEY_RESOURCE=file:/etc/velora/certs/AuthKey_XXXXX.p8
VELORA_APPLE_BUNDLE_ID=com.velora.dating

# HTTPS (Caddy) o proxy NPM
VELORA_SITE_ADDRESS=api.tudominio.com

# Producción pública: desactivar login dev
VELORA_DEV_AUTH_ENABLED=false
```

**Importante:** `VELORA_MEDIA_DELIVERY_BASE_URL` debe ser la URL **HTTPS pública** de la API. El iPhone no puede descargar adjuntos desde MinIO en `:9000` directamente.

### 2.3 HTTPS + WebSocket

App Store / ATS exigen HTTPS. El chat usa además WebSocket en el mismo host:

| Esquema HTTP | Esquema WS |
|--------------|------------|
| `https://api.tudominio.com` | `wss://api.tudominio.com/v1/ws?token=…` |

Si usas **Nginx Proxy Manager**: activar SSL (Let's Encrypt) y **WebSocket support** en el proxy hacia el puerto del API (`18080` o el que uses).

Si usas **Caddy** del compose: `VELORA_SITE_ADDRESS=api.tudominio.com` + profile `caddy`. No levantar Caddy y NPM a la vez en 443.

Health check:

```bash
curl -fsS https://api.tudominio.com/actuator/health
```

### 2.4 Redeploy

```bash
cd ~/Backend/Velora/backend
docker compose -f docker-compose.prod.yml --env-file .env up -d --force-recreate api worker
```

### 2.5 Usuarios de prueba

Para probar chat entre dos cuentas:

```bash
python3 backend/scripts/seed-test-users.py
# Tester fijo en VeloraConfig: velora-tester-javier / javier@velora.test
```

---

## 3. Cambios en la app iOS (configuración)

### 3.1 URL del API

Archivo: `Velora/Velora/Services/VeloraConfig.swift`

**Hoy:**

| Build | URL |
|-------|-----|
| DEBUG | `http://127.0.0.1:8080` |
| Release | `http://73.245.91.155` |

**Producción (cuando el dominio HTTPS esté vivo):**

```swift
static var apiBaseURL: URL {
  #if DEBUG
  // Simulador: localhost. iPhone físico: IP LAN del Mac o URL del server.
  return URL(string: "http://127.0.0.1:8080")!
  #else
  return URL(string: "https://api.tudominio.com")!
  #endif
}
```

`webSocketBaseURL` deriva automáticamente (`wss` si la base es `https`).

### 3.2 App Transport Security

Archivo: `Velora/Info.plist`

Hoy permite HTTP a `73.245.91.155` y localhost (`NSAllowsArbitraryLoads = true`).

**Cuando migres a HTTPS:** restringir ATS — quitar `NSAllowsArbitraryLoads` y dejar solo excepciones DEBUG si las necesitas.

### 3.3 Login en producción

- **Release:** Sign in with Apple → `POST /v1/auth/apple` (ya implementado).
- **DEBUG:** `POST /v1/auth/dev` con `testerDeviceId` (solo desarrollo).
- Tras login exitoso, `AppState.useBackendDirectory()` activa `RemoteDirectory` y arranca el WebSocket.

### 3.4 Push (mensajes offline)

El cliente ya registra el device token. Requiere:

1. `.p8` montado en el server (ver [`GUIA_INFRA_BARATA_P0.md`](GUIA_INFRA_BARATA_P0.md) §3).
2. iPhone **real** (simulador no recibe push APNs reales).
3. `VELORA_APNS_ENABLED=true`.

---

## 4. Cambios de código pendientes (app iOS)

El chat **funciona** sin estos cambios para un MVP, pero conviene hacerlos antes de escalar usuarios.

### Prioridad alta

| # | Cambio | Archivo(s) | Por qué |
|---|--------|------------|---------|
| 1 | **`markMessagesRead` → servidor** | `AppState.swift`, `VeloraApiClient.swift` | Hoy solo limpia unread local. El backend expone `PUT /v1/conversations/{id}/read` con `message_id`. Sin esto, el inbox remoto sigue mostrando no leídos. |
| 2 | **Paginación del inbox** | `VeloraApiClient.fetchInbox`, `AppState.refreshInboxFromBackend` | Hoy `limit=50` fijo; ignora `next_cursor`. Usuarios con >50 conversaciones no verán todas. |

**Implementación sugerida para (1):**

```swift
// VeloraApiClient.swift — nuevo método
static func markConversationRead(conversationId: UUID, messageId: UUID) async throws {
  try await sendJSON(
    method: "PUT",
    path: "/v1/conversations/\(conversationId)/read",
    body: ["message_id": messageId.uuidString.lowercased()],
    bearer: try requireToken()
  )
}

// AppState.markMessagesRead — tras limpiar local, si directory.isLive:
// último mensaje de ellos → markConversationRead
```

### Prioridad media

| # | Cambio | Archivo(s) | Por qué |
|---|--------|------------|---------|
| 3 | **Paginación del historial** | `fetchMessages`, `ChatView` | Hoy `limit=100` fijo; ignora `before_seq`. Conversaciones largas truncan historial. |
| 4 | **Error 429 del servidor** | `AppState.deliverMessage` | Si el API devuelve `QUICK_MESSAGE_LIMIT`, actualizar `serverCanSend = false` para no desincronizar UI. |
| 5 | **Deep link desde push** | `VELORAApp.swift` (`onOpenURL`) | Hoy es stub. Match push ya lleva `velora://match/{id}`; mensajes aún no abren el chat directo. |
| 6 | **Deep link en push de mensaje** | Backend `notification` | Añadir `deep_link: velora://conversation/{id}` al payload de mensaje nuevo. |

### Prioridad baja / P2

| # | Cambio | Notas |
|---|--------|-------|
| 7 | Ocultar menú demo en chat | `ChatView` → `simulateReply`, `debugAgeMatch` solo `#if DEBUG` o cuando `isUsingDemoData` |
| 8 | Lifecycle de match inactivo | `evaluateMatchLifecycles`, `confirmContinuation` son **solo cliente** hoy; dos dispositivos pueden ver estados distintos |
| 9 | `GET /v1/conversations/{id}/state` al abrir chat | Refuerzo si el WebSocket falla momentáneamente |
| 10 | Moderación de texto (paso 6 backend) | Pendiente en `backend/services/chat/PENDIENTE.md` |

---

## 5. Flujo completo del chat (producción)

```text
┌─────────────┐     POST /v1/auth/apple      ┌─────────────┐
│   iPhone    │ ───────────────────────────► │   Backend   │
│  (login)    │ ◄── access_token + refresh ─ │             │
└─────────────┘                              └─────────────┘
       │
       │  GET /v1/matches  (conversation_id al matchear)
       │  GET /v1/conversations  (inbox)
       │  WS /v1/ws?token=…  (tiempo real)
       ▼
┌─────────────┐
│  ChatView   │
└─────────────┘
       │
       │  Texto: POST …/messages  (client_message_id idempotente)
       │  Foto:  POST …/attachments/upload-url
       │         PUT  …/attachments/{id}/content  (JPEG)
       │         POST …/messages  (attachment_id, view_once opcional)
       │
       │  Preview foto (ChatPhotoSendPreviewSheet) — solo cliente, antes del POST
       │
       ▼
┌─────────────┐     message.created (WS)     ┌─────────────┐
│  Otro user  │ ◄─────────────────────────── │ Redis outbox│
└─────────────┘     push APNs si offline     └─────────────┘
```

### Endpoints que usa el cliente hoy

| Acción | HTTP | Path |
|--------|------|------|
| Inbox | GET | `/v1/conversations?limit=50` |
| Historial | GET | `/v1/conversations/{id}/messages?limit=100` |
| Enviar mensaje | POST | `/v1/conversations/{id}/messages` |
| Subir foto | POST + PUT | `…/attachments/upload-url` → `…/attachments/{id}/content` |
| Descargar foto | GET | `/v1/conversations/attachments/{attachmentId}` |
| Ver una sola vez | POST | `…/messages/{msgId}/view-media` |
| Marcar leído | PUT | `/v1/conversations/{id}/read` ⚠️ **no cableado en iOS** |
| Tiempo real | WS | `/v1/ws?token={access_token}` |

Auth en todas las peticiones REST: `Authorization: Bearer {access_token}`.  
Refresh automático en 401 → `POST /v1/auth/refresh`.

---

## 6. Checklist E2E (chat en server live)

Ejecutar con **dos cuentas** (p. ej. tester Javier + otra del seed) en **iPhone real** o simulador con backend accesible.

### Infra

- [ ] `https://api.…/actuator/health` → UP
- [ ] Migraciones V009, V015, V016 aplicadas
- [ ] `VELORA_MEDIA_DELIVERY_BASE_URL` = HTTPS público
- [ ] WebSocket accesible (`wss://…/v1/ws`)

### Auth y conexión

- [ ] Login Apple (Release) o dev (DEBUG) → token guardado
- [ ] App muestra matches reales (`GET /v1/matches`)
- [ ] Inbox carga (`GET /v1/conversations`)
- [ ] WebSocket conectado (mensaje llega sin refrescar manualmente)

### Texto

- [ ] Enviar mensaje → aparece con tick/pending → confirma
- [ ] Otro usuario lo recibe en tiempo real (WS)
- [ ] 6º mensaje sin respuesta → bloqueado (cliente + `429` del servidor)
- [ ] Tras respuesta del otro → se desbloquea (`conversation.state_updated`)

### Fotos

- [ ] Seleccionar foto → **preview** (`ChatPhotoSendPreviewSheet`) → confirmar envío
- [ ] Cancelar en preview → no se envía nada
- [ ] "Otra foto" → vuelve a galería sin enviar
- [ ] Enviar foto normal → thumbnail en burbuja + descarga en el otro device
- [ ] "Ver una sola vez" → placeholder en receptor → tap → consume (`view-media`)

### Offline / push

- [ ] Usuario B cierra app → usuario A envía mensaje → push llega a B (con APNs)
- [ ] Reabrir app → inbox actualizado + WS reconectado

### Pendiente post-MVP

- [ ] Marcar leído sincroniza con servidor (`PUT …/read`)
- [ ] Tap en push de mensaje abre el chat correcto (deep link)

---

## 7. Archivos clave (referencia rápida)

### iOS

| Archivo | Rol |
|---------|-----|
| `Services/VeloraConfig.swift` | Base URL HTTP/WS |
| `Services/AppState.swift` | Lógica chat, inbox, WS handlers |
| `Services/VeloraApiClient.swift` | REST chat + adjuntos |
| `Services/VeloraRealtimeService.swift` | WebSocket |
| `Services/AuthTokenStore.swift` | JWT access/refresh |
| `Services/ChatAttachmentStore.swift` | Caché local JPEG |
| `Views/ChatView.swift` | UI chat + picker + preview foto |
| `Views/Components/ChatPhotoSendPreviewSheet.swift` | Preview pre-envío (WhatsApp-style) |
| `Views/MessagesView.swift` | Inbox |

### Backend

| Archivo | Rol |
|---------|-----|
| `services/chat/api/ChatController.java` | REST conversaciones/mensajes |
| `services/chat/api/ChatAttachmentController.java` | Upload/download adjuntos |
| `services/chat/service/SendMessageService.java` | Regla 5 + idempotencia |
| `services/chat/ws/` | WebSocket + Redis fan-out |
| `common/.../db/migration/V009*.sql` | Schema chat |

---

## 8. Orden recomendado de trabajo

```text
1. Server: migraciones V009–V016 + redeploy api/worker
2. Server: HTTPS + dominio + VELORA_MEDIA_DELIVERY_BASE_URL
3. Server: APNs .p8 + VELORA_APNS_ENABLED=true
4. iOS: VeloraConfig → https://api.tudominio.com (Release)
5. iOS: ATS más estricto cuando HTTPS esté estable
6. Probar checklist §6 con dos cuentas
7. iOS: cablear PUT /read (prioridad alta)
8. iOS + backend: paginación y deep links (prioridad media)
```

---

## 9. Qué NO hace falta rehacer

- El envío de texto, fotos, view-once, inbox básico, WebSocket y reintentos **ya están implementados**.
- El preview de foto antes de enviar es **100% cliente**; no requiere cambios en el backend.
- No hace falta un servicio de chat aparte: todo vive en el monolito `backend/services/app` con módulo `chat`.

Si algo del checklist falla, revisar logs del container `api` y la respuesta HTTP en Xcode (Network) o con:

```bash
curl -H "Authorization: Bearer TOKEN" https://api.tudominio.com/v1/conversations?limit=5
```
