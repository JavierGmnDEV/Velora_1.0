# Pasos en el servidor — redeploy (privacy V013 + occupation V014)

Haz esto en el Ubuntu donde corre Velora (`~/Backend/Velora` o tu ruta real).

## 1. Actualizar código

```bash
cd ~/Backend/Velora
git pull
cd backend
```

Si el iOS vive en otro repo, ese `git pull` es solo del backend.

## 2. Rebuild de la imagen API

```bash
docker build -t velora-api -f services/app/Dockerfile .
```

## 3. Recrear api + worker (Flyway corre al arrancar)

Si usas **Nginx / NPM** en el host (sin Caddy del compose):

```bash
docker compose -f docker-compose.prod.yml --env-file .env up -d --force-recreate api worker
```

Si usas **perfil Caddy** del compose:

```bash
docker compose -f docker-compose.prod.yml --env-file .env --profile caddy up -d --force-recreate api worker
```

Flyway aplica en orden:
- `V013__privacy.sql` → tabla `privacy_settings` + vista discovery
- `V014__occupation.sql` → columnas `occupation`, `show_occupation`

## 4. Comprobar que subió

```bash
# Health
curl -fsS http://127.0.0.1:18080/actuator/health
# o vía nginx/dominio:
# curl -fsS https://api.tudominio.com/actuator/health

# Migraciones aplicadas
docker compose -f docker-compose.prod.yml --env-file .env exec postgres \
  psql -U velora -d velora -c "SELECT version, description, success FROM flyway_schema_history ORDER BY installed_rank DESC LIMIT 5;"

# Privacy (debe ser 401 sin token)
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18080/v1/me/privacy

# Profile (debe ser 401 sin token)
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:18080/v1/me/profile
```

Esperado: health **UP**, últimas versiones **013** y **014**, privacy/profile → **401**.

## 5. Logs si algo falla

```bash
docker compose -f docker-compose.prod.yml --env-file .env logs --tail=100 api
```

Busca errores de Flyway (`Migration`, `V013`, `V014`).

## Qué queda activo después del redeploy

| Endpoint / cambio | Efecto |
|-------------------|--------|
| `GET/PUT /v1/me/privacy` | Pause / incognito / hide age / etc. |
| Discovery | Pause e incognito no aparecen en el feed |
| `PUT /v1/me/profile` + `occupation` / `show_occupation` | Ocupación sincronizada con la app |
| Perfiles públicos | Solo muestran ocupación si `show_occupation=true` |
