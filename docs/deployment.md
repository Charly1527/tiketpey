# Guía de compilación y despliegue

## 1. Requisitos por entorno

| Entorno | Requisitos |
|---|---|
| Backend local | Python 3.12+ (probado también con 3.14), pip |
| Backend con Docker | Docker Engine 24+ y Docker Compose v2 |
| Flutter Web | Flutter 3.50+ (channel stable) |
| Android | Flutter 3.50+, Android SDK 36 y Build Tools, JDK 17 |
| CI/CD | GitHub Actions (workflow incluido) |

> En este entorno de desarrollo había Flutter 3.50.3, Python 3.14 y Android SDK 35 con JDK 27; por eso el APK no se compiló localmente. El workflow de CI usa JDK 17 y el SDK que instala `flutter-action`.

## 2. Backend local

```bash
cd backend
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# Demo sin credenciales: en .env deja PEY_MOCK=true
alembic upgrade head
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

- Salud: `curl http://localhost:8000/api/health`
- Swagger: <http://localhost:8000/docs>
- Pruebas: `pytest -q` (30 pruebas)

### Variables de entorno del backend

| Variable | Descripción | Default |
|---|---|---|
| `APP_ENV` | `development` / `production`; en producción valida secretos y prohíbe mock | `development` |
| `DATABASE_URL` | SQLite (`sqlite:///./tikepay.db`) o PostgreSQL (`postgresql+psycopg://usuario:pass@host:5432/db`) | SQLite en `backend/tikepay.db` |
| `JWT_SECRET` | Firma de tokens; ≥32 caracteres en producción | valor inseguro de desarrollo |
| `JWT_EXPIRE_MINUTES` | Vigencia del token | `10080` (7 días) |
| `PEY_API_KEY` | API Key de Pey (solo backend) | vacío |
| `PEY_BASE_URL` | `https://api.pey.mx` | `https://api.pey.mx` |
| `PEY_WEBHOOK_SECRET` | Secreto `whsec_...` del webhook de Pey | vacío |
| `PEY_MOCK` | `true` usa proveedor simulado en memoria (demo/tests) | `false` |
| `PEY_QR_EXPIRATION_SECONDS` | Vigencia del QR (Pey exige 0 o ≥360) | `600` |
| `PEY_TIMEOUT_SECONDS` | Timeout HTTP hacia Pey | `15` |
| `CORS_ORIGINS` | `*` o lista separada por comas | `*` |
| `RATE_LIMIT_PER_MINUTE` | Límite general por IP | `300` |
| `AUTH_RATE_LIMIT_PER_MINUTE` | Límite de `/api/auth/*` por IP | `30` |

Generar secretos:

```bash
python -c "import secrets; print(secrets.token_urlsafe(48))"
```

## 3. Docker Compose (demo local)

```bash
cp .env.example .env     # PEY_MOCK=true por defecto
docker compose up --build
```

- API en `http://localhost:8000`, métricas de salud en `/api/health`.
- Datos SQLite persistentes en el volumen `tikepay_data`.
- El contenedor ejecuta `alembic upgrade head` antes de iniciar Uvicorn y corre como usuario `tikepay` sin privilegios.
- PostgreSQL opcional:
  ```bash
  # En .env:
  # DATABASE_URL=postgresql+psycopg://tikepay:tikepay@postgres:5432/tikepay
  docker compose --profile postgres up --build
  ```

> Estado: `docker-compose.yml` no se ejecutó en el entorno de generación porque Docker no estaba instalado.

## 4. Producción con HTTPS (Caddy + Let's Encrypt)

1. Apunta un registro DNS `A`/`AAAA` de `api.tunegocio.mx` al servidor.
2. Abre puertos 80 y 443.
3. Crea `.env` junto a `docker-compose.prod.yml`:
   ```env
   DOMAIN=api.tunegocio.mx
   JWT_SECRET=<48+ caracteres aleatorios>
   PEY_MOCK=false
   PEY_API_KEY=<api key de Pey>
   PEY_WEBHOOK_SECRET=whsec_...
   PEY_BASE_URL=https://api.pey.mx
   CORS_ORIGINS=https://app.tunegocio.mx
   ```
4. Levanta:
   ```bash
   docker compose -f docker-compose.prod.yml up -d --build
   ```
5. Verifica: `curl https://api.tunegocio.mx/api/health` → `provider_mode: "pey"`, `provider_ready: true`, `app_env: "production"`.
6. Configura el webhook en Pey (portal → Desarrollador → engrane de la API key) con URL:
   `https://api.tunegocio.mx/api/webhooks/pey`
   y copia el secreto `whsec_...` a `PEY_WEBHOOK_SECRET`, luego reinicia `api`.

Caddy renueva certificados automáticamente y añade HSTS, `X-Content-Type-Options`, `X-Frame-Options` y `Referrer-Policy` (ver `deploy/Caddyfile`). El backend no expone el puerto 8000 al host en producción.

Alternativa sin Caddy: cualquier PaaS que provea HTTPS (Render, Railway, Fly.io, AWS ECS, etc.) usando el `Dockerfile` de `backend/` y las mismas variables de entorno.

## 5. Configuración real de Pey

1. Obtén una API Key en <https://portal.pey.mx> con CoDi habilitado.
2. Configura `PEY_API_KEY` y `PEY_MOCK=false` en el backend.
3. Prueba primero con un monto pequeño (por ejemplo $1.00 o $0.01 MXN) desde la app real; **las transferencias reales no son reembolsables**.
4. Verifica en logs del backend los eventos `qr_created`, `payment_confirmed`, `payment_review` y `reconcile_error` (tabla `payment_events`).
5. Si activas webhook, este acelera la confirmación pero el polling de 5 s sigue funcionando como respaldo.

### Verificación real opt-in ($0.01 MXN)

```bash
cd backend
PEY_REAL_TEST=1 PEY_API_KEY='<api key con CoDi habilitado>' \
  .venv/bin/python -m pytest tests/test_pey_real_integration.py -s
```

Solo crea un QR de $0.01 MXN y consulta `GET /transaction/codi/qr/{id}`; **no realiza transferencias**. Si Pey responde `INVALID_STATE: API key does not have CoDi enabled`, habilita CoDi para esa API Key en el portal de Pey (o usa otra key con CoDi activo). No guardes la API Key en archivos versionados.

No se ejecutó una transferencia real durante la construcción del prototipo. Trátese como paso pendiente con autorización explícita.

## 6. Compilación Flutter

### Web

```bash
cd frontend
flutter pub get
flutter analyze
flutter test
flutter build web --release --dart-define=BACKEND_URL=https://api.tunegocio.mx
# Servir frontend/build/web por HTTPS (Caddy, Nginx, Netlify, Firebase Hosting…)
```

El build web de este prototipo se compiló correctamente (`flutter build web --release`). Algunas APIs (voz del navegador, almacenamiento seguro web) dependen del navegador y del contexto HTTPS; Android es la plataforma prioritaria.

### Android (local)

Requisitos: JDK 17, Android SDK 36, Build Tools.

```bash
cd frontend
flutter pub get
flutter build apk --release \
  --dart-define=BACKEND_URL=https://api.tunegocio.mx \
  --build-name=1.0.0 --build-number=1
# APK: build/app/outputs/flutter-apk/app-release.apk
```

- Para el emulador con backend local: `flutter run -d emulator-5554 --dart-define=BACKEND_URL=http://10.0.2.2:8000`.
- Para un dispositivo físico contra backend local: `adb reverse tcp:8000 tcp:8000` y usar `http://localhost:8000`; el archivo `android/app/src/main/res/xml/network_security_config.xml` solo permite tráfico HTTP en claro hacia `10.0.2.2`, `localhost` y `127.0.0.1`.
- Release actual firma con la clave de debug del template de Flutter. Para publicar en tienda, crea un keystore y configura `signingConfigs` en `android/app/build.gradle.kts`.
- Permisos declarados: `INTERNET`, `RECORD_AUDIO`, `BLUETOOTH*` (según `speech_to_text`) y query `android.speech.RecognitionService`.

### Android con CI/CD (GitHub Actions)

El workflow `.github/workflows/ci.yml`:

1. Ejecuta pruebas del backend y valida migraciones Alembic.
2. Ejecuta `flutter analyze` y `flutter test`.
3. Compila el APK release y la build web con `BACKEND_URL` tomado de la variable de repositorio `vars.BACKEND_URL` (o `https://api.example.com` por defecto).
4. Publica `tikepay-android-apk` y `tikepay-web` como artefactos de la ejecución.

Para descargar el APK: GitHub → Actions → ejecución → Artifacts. No se afirma que exista un APK en este repositorio porque el build local no pudo completarse en este entorno.

## 7. Base de datos y mantenimiento

- Esquema gestionado con Alembic:
  ```bash
  cd backend
  alembic upgrade head
  alembic revision --autogenerate -m "descripcion"
  ```
- Backup SQLite: copiar el archivo del volumen `tikepay_data` o usar `sqlite3 tikepay.db ".backup backup.db"`.
- Backup PostgreSQL: `pg_dump`.
- Para escalar a varias instancias del backend se recomienda PostgreSQL y mover el rate limiting a Redis/API Gateway.

## 8. Solución de problemas

| Síntoma | Causa probable | Solución |
|---|---|---|
| `No se pudo conectar con el servidor` | URL incorrecta o backend apagado | Revisa `Configurar servidor` en la app; en emulador usa `http://10.0.2.2:8000` |
| `PEY_API_KEY no está configurada` | `PEY_MOCK=false` sin API key | Configura `PEY_API_KEY` o usa `PEY_MOCK=true` solo para demo |
| `No se pudo generar el QR CoDi: ...` | Error de Pey (429, 400, 5xx) | Revisa `payment_events`, espera si es límite de tasa y reintenta |
| Pago en `review` | Importe/moneda distinto, pago tardío o duplicado | Revisa `payment_events` y concilia manualmente; no se cuenta como ingreso |
| Arranque en producción falla por secreto | `APP_ENV=production` exige `JWT_SECRET` ≥32, API key y webhook | Completa variables o usa `development` para demo |
| Webhook 401 | Secreto incorrecto, timestamp fuera de ±5 min o firma inválida | Copia el secreto `whsec_...` exacto y sincroniza reloj del servidor |
| Build Android falla por Java/Gradle | JDK 27 incompatible con Gradle del template | Usa JDK 17 (`JAVA_HOME`), o compila con el workflow de CI |
| `flutter build web` avisa sobre WASM | `flutter_secure_storage_web` usa APIs legacy | Es solo advertencia; el build JS estándar se genera correctamente |
| “Reconocimiento de voz no disponible” en Web | Navegador sin SpeechRecognition (Firefox) o página servida por HTTP en una IP de LAN | Usa Chrome/Edge y abre la app en `https://…` o `http://localhost:…`; o usa “Escribir orden” |
| “Reconocimiento de voz no disponible” en Android | Emulador sin servicios de voz de Google, permiso denegado o manifiesto viejo | Usa una imagen de emulador con Google Play, activa “Servicios de voz de Google”, concede permiso de micrófono y reinstala la app si cambió el manifiesto; o usa “Escribir orden” |
