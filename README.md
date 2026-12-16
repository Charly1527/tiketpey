# TikePay · Dicta, suma y cobra.

Prototipo funcional de punto de venta móvil para micro y pequeños comercios de México. Convierte la nota de papel en una nota digital: el comerciante **dicta** su venta por voz (o toca el catálogo), TikePay **suma** automáticamente en centavos enteros y **cobra** con un QR CoDi real mediante la API oficial de [Pey](https://docs.pey.mx) verificando el pago desde el backend.

> **Prototipo de hackatón (Hackatón México 2026).** Los comprobantes son internos y **no** son facturas fiscales (CFDI). No se hacen afirmaciones de ahorro, velocidad o comisiones sin evidencia.

---

## 1. Estado honesto del prototipo

| Componente | Código generado | Ejecutado en este entorno | Verificado |
|---|---|---|---|
| Backend FastAPI + SQLAlchemy + Alembic | ✅ | ✅ `pytest`: **30 passed** | ✅ |
| Frontend Flutter (Android/Web) | ✅ | ✅ `flutter analyze`: sin issues · `flutter test`: **52 passed** | ✅ |
| Flujo HTTP completo (registro → venta → QR → pago → dashboard → comprobante) | ✅ | ✅ uvicorn + curl con `PEY_MOCK=true` | ✅ |
| Build web de Flutter | ✅ | ✅ `flutter build web --release` | ✅ artefacto `frontend/build/web` |
| Docker / Docker Compose | ✅ | ❌ Docker no estaba instalado en este entorno | ⚠️ No ejecutado aquí |
| Cliente Pey real | ✅ contra `docs.pey.mx/openapi.json` | ✅ pruebas unitarias con `httpx.MockTransport` + llamada real de autenticación (`GET /transaction/api-key` → 200) | ⚠️ La API Key de pruebas autenticó, pero Pey rechazó `POST /codi/qr` ($0.01) con `400 INVALID_STATE: API key does not have CoDi enabled`; falta habilitar CoDi y ejecutar la prueba real opt-in |
| Transferencia bancaria real | — | ❌ No autorizada / sin credenciales | ❌ Pendiente de prueba controlada |
| APK Android | ✅ configuración Android + CI | ❌ Falló el build local por incompatibilidad del entorno (Java 27 / Gradle / Android SDK 36) | ⚠️ Compilar con Android Studio o GitHub Actions (ver CI) |

El modo `PEY_MOCK=true` es un proveedor simulado **explícitamente aislado** para demo y pruebas. La app lo etiqueta como “Modo demo · pagos simulados”, el backend lo rechaza en `APP_ENV=production` y el endpoint de simulación devuelve `403` cuando el modo real está activo. Con `PEY_MOCK=false` y `PEY_API_KEY` configurada, el backend llama a la API real de Pey (`POST /codi/qr` y `GET /transaction/codi/qr/{id}`).

---

## 2. Funcionalidades

- **Punto de venta táctil**: catálogo inicial de 9 productos (editable), categorías, búsqueda, productos frecuentes, controles de cantidad, eliminación, conceptos libres y total siempre visible.
- **Voz en español de México** (`speech_to_text`, locale `es_MX`) con motor de reglas propio en Dart, sin APIs de IA de pago:
  - “Dos cafés, tres conchas y un agua.” → 2×Café, 3×Concha, 1×Agua = **$115.00**
  - “Agrega cinco tacos.” / “Quita una torta.” / “Dos refrescos y tres quesadillas.”
  - “Agrega una flauta de veinte pesos.” / “Agrega un concepto de cincuenta pesos.”
  - “¿Cuánto es el total?” / “Cambia la cantidad de cafés a tres.”
  - Números escritos y hablados (hasta miles), acentos, singular/plural, sinónimos, coincidencia difusa para errores de dictado, detección de productos desconocidos y confirmación de ambigüedades.
  - La voz **nunca** confirma pagos ni ejecuta transferencias.
  - Si el dispositivo no tiene motor de voz (emulador sin Google, navegador sin soporte o HTTP fuera de localhost), la app explica el motivo real y ofrece **“Escribir orden”** como alternativa con el mismo intérprete de reglas.
- **Cobro CoDi real vía Pey** (cuando `PEY_MOCK=false` y hay API Key):
  - `POST /codi/qr` con `amount`, `concept` (≤40), `expiration` (600 s), `numRef` numérico de 7 dígitos y `generateImage:false`.
  - Render del `qrString` con `qr_flutter`, referencia visible, vigencia con cuenta regresiva, indicador de espera e instrucciones.
  - Polling del backend cada **5 segundos**; el backend consulta `GET /transaction/codi/qr/{id}` con paginación (`nextToken`) y valida la transacción.
  - Webhook opcional `POST /api/webhooks/pey` con verificación de firma **Standard Webhooks** (`webhook-id`, `webhook-timestamp`, `webhook-signature`).
- **Reglas financieras** (ver §5): importes en centavos enteros, validación de monto/moneda/método en backend, idempotencia, detección de pagos duplicados, tardíos y discrepancias → estado `review`; historial auditable en `payment_events`.
- **Historial y dashboard** con datos reales: ingresos confirmados del día, ventas, ticket promedio, top productos, CoDi confirmados, pendientes y evolución de 7 días. Solo `paid` cuenta como ingreso.
- **Comprobantes digitales** (no CFDI) con folio, productos, total, método, referencia y transacción; se comparten con la hoja nativa de Android (`share_plus`).
- **Gestión de productos**, **configuración del negocio**, **URL del backend configurable** en tiempo de compilación (`--dart-define=BACKEND_URL=...`) o en tiempo de ejecución.
- **Modo sin conexión parcial**: catálogo en caché local, borradores de nota, dashboard/historial previamente sincronizados y sesión en caché. Los cobros y confirmaciones siempre requieren conexión.

---

## 3. Arquitectura

```mermaid
flowchart LR
    subgraph Móvil["Flutter (Android / Web)"]
        UI["Pantallas Material 3<br/>POS · Voz · Cobro · Ventas · Productos · Config"]
        P["Providers<br/>Session · Catalog · Pos · Checkout · Dashboard · Sales"]
        V["VoiceParser<br/>(reglas ES-MX, Dart puro)"]
        L["SQLite/SharedPreferences<br/>catálogo, borrador, caché"]
        S["Secure storage<br/>JWT"]
        UI --> P
        P --> V
        P --> L
        P --> S
    end

    subgraph Backend["FastAPI (Docker)"]
        API["REST /api/*<br/>JWT + aislamiento por comercio"]
        PAY["PaymentsService<br/>idempotencia · conciliación"]
        PEYC["PeyClient<br/>HttpPeyClient / MockPeyClient"]
        DB["SQLite / PostgreSQL<br/>SQLAlchemy + Alembic"]
        API --> PAY
        PAY --> DB
        PAY --> PEYC
    end

    Pey["Pey API<br/>POST /codi/qr<br/>GET /transaction/codi/qr/{id}<br/>Webhook firmado"]
    P -- "HTTPS · JSON · Bearer JWT" --> API
    PEYC -- "Authorization: Bearer PEY_API_KEY<br/>(solo backend)" --> Pey
    Pey -- "webhook codi.qr.payment_received" --> API
```

Diagramas detallados (secuencia de cobro, máquina de estados, modelo de datos, pipeline de voz y seguridad) en [`docs/architecture.md`](docs/architecture.md).

### Estructura del repositorio

```text
tikepay/
├── backend/                 FastAPI + SQLAlchemy + Alembic
│   ├── app/
│   │   ├── main.py          App factory, CORS, rate limit, errores
│   │   ├── core/            Configuración, seguridad (Argon2, JWT, webhooks), deps
│   │   ├── models/          Comercios, usuarios, productos, ventas, cobros, eventos
│   │   ├── schemas/         Pydantic v2
│   │   ├── routers/         health, auth, business, products, sales, payments, dashboard, webhooks
│   │   ├── services/        PeyClient (real/mock) y PaymentsService (reconciliación)
│   │   └── database/        Engine/Session SQLAlchemy
│   ├── migrations/          Alembic (migración inicial)
│   ├── tests/               Pytest (30 pruebas)
│   ├── requirements.txt
│   ├── Dockerfile
│   ├── .env.example
│   └── pytest.ini
├── frontend/                Flutter + Dart (Android y Web)
│   ├── lib/
│   │   ├── main.dart
│   │   ├── core/            config, theme, money, voice/voice_parser.dart, utilidades
│   │   ├── models/          Product, CartItem, Sale, Payment, Dashboard, VoiceParseResult…
│   │   ├── services/        ApiClient, LocalCache, TokenStore, VoiceRecognitionService
│   │   ├── repositories/    Auth, Catalog, Sales
│   │   ├── providers/       Session, Catalog, Pos, Checkout, Dashboard, Sales
│   │   ├── screens/         AuthFlow, Shell, Home (POS), Payment, Sales, Products, Settings
│   │   ├── widgets/         ProductCard, CartItemTile, StatusBadge, MetricCard…
│   │   └── theme/           (tema en core/theme.dart)
│   ├── test/                52 pruebas (voice, money, voice_service, pos, checkout, widget)
│   ├── android/             Permisos micrófono/red, network security config
│   ├── web/
│   └── pubspec.yaml
├── docs/                    Arquitectura, API, despliegue, guiones, limitaciones, OpenAPI
├── deploy/Caddyfile         HTTPS automático en producción
├── docker-compose.yml       Demo local (PEY_MOCK=true por defecto)
├── docker-compose.prod.yml  Producción con Caddy + secretos obligatorios
├── .github/workflows/ci.yml Pruebas + build APK/web + artefactos
├── .env.example
├── .gitignore
└── README.md
```

---

## 4. Inicio rápido

### Opción A · Docker Compose (demo local con pagos simulados)

```bash
cp .env.example .env          # por defecto PEY_MOCK=true
docker compose up --build
# API:     http://localhost:8000
# Swagger: http://localhost:8000/docs
```

> No pude ejecutar `docker compose` en este entorno porque Docker no está instalado; los archivos están listos para un entorno con Docker.

### Opción B · Backend local (Python 3.12+)

```bash
cd backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# Demo sin credenciales: edita .env y pon PEY_MOCK=true
alembic upgrade head
uvicorn app.main:app --reload --port 8000
```

### Opción C · Flutter

```bash
cd frontend
flutter pub get

# Web (backend local en http://localhost:8000)
flutter run -d web-server --web-port 8080 --dart-define=BACKEND_URL=http://localhost:8000

# Emulador Android (10.0.2.2 apunta a localhost del host; permitido en network_security_config)
flutter run -d emulator-5554 --dart-define=BACKEND_URL=http://10.0.2.2:8000

# APK release apuntando a un backend HTTPS real
flutter build apk --release --dart-define=BACKEND_URL=https://api.tu-dominio.mx
```

La URL del backend también se puede cambiar desde la pantalla de bienvenida/conexión o en Configuración (al cambiarla se cierra la sesión). En Android el tráfico HTTP en claro solo está permitido para `10.0.2.2`, `localhost` y `127.0.0.1`; cualquier otro host debe ser HTTPS.

### Primer uso (demo)

1. Abre la app → **Crear mi negocio** (se crea el comercio con el catálogo inicial de 9 productos).
2. En **Inicio** dicta “Dos cafés, tres conchas y un agua” o toca **Probar ejemplo**. Total: **$115.00**.
3. Toca **Cobrar CoDi**. Con `PEY_MOCK=true` verás el aviso de modo demo y el botón **Simular pago (demo)**.
4. Al confirmar, se muestra el comprobante compartible y se actualizan **Ventas** y el dashboard.
5. Con `PEY_MOCK=false` y credenciales reales de Pey, el QR proviene de `POST /codi/qr` y solo se confirma cuando el backend verifica una transacción `PAID` en `GET /transaction/codi/qr/{id}` (o un webhook firmado válido).

---

## 5. Integración con Pey

Documentación oficial consultada: <https://docs.pey.mx/openapi.json> (versión `2026-10-20`), <https://docs.pey.mx/docs/api/create-qr/>, <https://docs.pey.mx/docs/api/codi-api/> y webhooks.

### Variables de entorno (solo backend)

```env
PEY_API_KEY=
PEY_BASE_URL=https://api.pey.mx
PEY_WEBHOOK_SECRET=
PEY_MOCK=false
PEY_QR_EXPIRATION_SECONDS=600
```

- `PEY_API_KEY` nunca se incluye en Flutter, respuestas HTTP ni logs. La app móvil **no** solicita la API Key.
- **Crear QR**: `POST /codi/qr` con `Authorization: Bearer <API_KEY>`, `Accept/Content-Type: application/json` y cuerpo:
  ```json
  {"amount": 115.0, "concept": "TikePay T20261215-001-0001", "expiration": 600, "numRef": "1234567", "generateImage": false}
  ```
  `amount` se envía en pesos MXN (convertido desde centavos), `concept` se trunca a 40 caracteres, `expiration` = 600 s (mínimo oficial 360), `numRef` = 7 dígitos numéricos único por cobro. Se lee `id` y `qrString` de la respuesta `201`.
- **Consultar transacciones**: `GET /transaction/codi/qr/{id}` con paginación por `nextToken` (hasta 20 páginas). Respuesta `items[]` con `id`, `status` (`PENDING`/`PAID`), `amount`, `currency`, `paymentMethod`, `datePaid`… Solo `PAID` con monto exacto, moneda `MXN` y método `CODI` confirma.
- **Webhook**: Pey firma con Standard Webhooks. Se valida HMAC-SHA256 sobre `{webhook-id}.{webhook-timestamp}.{cuerpo_crudo}` contra `PEY_WEBHOOK_SECRET`, con tolerancia de 5 minutos, y se deduplica por `webhook-id` y por `transactionId`. Evento soportado: `codi.qr.payment_received`.
- El backend propaga errores 400/429/5xx de Pey como `502`/`503` con mensaje sanitizado y registra el fallo en `payment_events` y `last_error`. Si falla la creación del QR, la venta y el cobro quedan en `failed` y se puede reintentar.

### Reglas financieras implementadas

| Situación | Resultado |
|---|---|
| QR generado, sin transacciones | `pending` (no es ingreso) |
| Transacción `PENDING` | Sigue `pending` |
| `PAID` con monto, moneda MXN y método CODI correctos | `paid` en cobro y venta; `confirmed_at`; evento `payment_confirmed` |
| `PAID` con importe/moneda/método incorrectos | `review` en cobro y venta; no cuenta como ingreso |
| Segundo pago distinto sobre el mismo QR | `review` (`multiple_payments`); el primero deja de contar como ingreso confirmado |
| Pago después de expirar o cancelar | `review` (`late_payment`) |
| Misma transacción procesada de nuevo (poll o webhook) | No-op idempotente gracias a `seen_transaction_ids` |
| Mismo `Idempotency-Key` en `POST /api/payments` | Devuelve el cobro existente (200) |
| Venta con cobro `pending` activo | Reutiliza el cobro en lugar de crear otro QR |
| Venta ya pagada | `409` al intentar cobrar de nuevo |
| QR expirado sin pago | `expired` en cobro y venta |
| Cancelación local | `cancelled`; se advierte que el QR podría seguir pagadero hasta expirar |

Estados internos: `draft`, `pending`, `paid`, `expired`, `cancelled`, `failed`, `review`. **No** se confunden con estados de Pey.

---

## 6. API REST interna

Documentación interactiva: `/docs` (Swagger) y `/redoc`. Esquema estático: [`docs/openapi.json`](docs/openapi.json). Ejemplos con curl: [`docs/api-examples.md`](docs/api-examples.md).

| Método | Ruta | Descripción |
|---|---|---|
| GET | `/api/health` | Estado, versión y modo de proveedor (`pey`/`mock`) |
| POST | `/api/auth/register` | Crea comercio + propietario y siembra catálogo inicial |
| POST | `/api/auth/login` | Login con JWT |
| GET | `/api/auth/me` | Sesión actual |
| GET/PUT | `/api/business` | Consulta/edita negocio (solo propietario) |
| GET/POST | `/api/products` | Lista (filtros `search`, `category`, `include_inactive`) / crea |
| PUT/DELETE | `/api/products/{id}` | Edita / desactiva (soft-delete conserva historial) |
| POST/GET | `/api/sales` | Crea venta (precios de catálogo validados en servidor) / historial con filtros |
| GET | `/api/sales/{id}` | Detalle de venta |
| GET | `/api/sales/{id}/receipt` | Comprobante estructurado + texto (no CFDI) |
| POST | `/api/payments` | Crea/reutiliza cobro, genera QR CoDi (`Idempotency-Key`) |
| GET | `/api/payments/{id}` | Estado del cobro; si está `pending` concilia con Pey |
| POST | `/api/payments/{id}/cancel` | Cancelación local |
| POST | `/api/payments/{id}/simulate-paid` | Solo con `PEY_MOCK=true` (demo/tests) |
| GET | `/api/dashboard/today` | Métricas del día (hora América/Mexico_City) |
| GET | `/api/dashboard/summary?days=7` | Métricas + evolución |
| POST | `/api/webhooks/pey` | Webhook firmado de Pey |

Todos los endpoints de negocio requieren `Authorization: Bearer <JWT>` y filtran por `business_id` del usuario autenticado (aislamiento multi-comercio).

---

## 7. Pruebas

```bash
# Backend (30 pruebas) — usan SQLite temporal y MockPeyClient aislado
cd backend && .venv/bin/python -m pytest -q

# Prueba real opt-in de Pey ($0.01 MXN, solo crea QR y consulta; sin transferencias)
# Requiere una API Key con CoDi habilitado. No se ejecuta por defecto.
cd backend && PEY_REAL_TEST=1 PEY_API_KEY='...' .venv/bin/python -m pytest tests/test_pey_real_integration.py -s

# Frontend (52 pruebas)
cd frontend && flutter analyze && flutter test
```

Cobertura de pruebas backend: auth/hash Argon2, aislamiento entre comercios, CRUD de productos, validación de precios en servidor, conceptos libres, flujo completo de pago con mock, idempotencia, pagos `PENDING`, importe/moneda incorrectos → `review`, pagos múltiples, pagos tardíos, expiración, transacción duplicada, error del proveedor al crear QR, endpoint de simulación deshabilitado sin mock, dashboard (solo pagos confirmados), filtros de historial, webhook con firma válida/inválida/expirada/duplicada/monto incorrecto, rate limiting y cliente HTTP Pey con `httpx.MockTransport` (payload, paginación, errores, sin API key no se envía la petición). Además existe `tests/test_pey_real_integration.py`, una prueba real **opt-in** (omitida por defecto) que crea un QR de $0.01 MXN y consulta sus transacciones cuando `PEY_REAL_TEST=1` y `PEY_API_KEY` están definidos; no realiza pagos.

Cobertura frontend: parser de voz (20 casos), diagnóstico de voz (`VoiceRecognitionService` web/Android/permisos/errores), dinero en centavos, carrito y persistencia de borrador, aplicación de acciones de voz, CheckoutProvider (feliz, fallos, reintentos, cancelación, polling con `fake_async`, revisión, simulación) y prueba de widget del flujo de autenticación.

**Pruebas simuladas vs. reales**: todo lo anterior usa SQLite temporal y `MockPeyClient`/`httpx.MockTransport`. No se ejecutó ninguna transferencia bancaria real. La verificación con Pey producción requiere API Key y autorización explícita.

---

## 8. Seguridad

- Contraseñas con **Argon2** (`argon2-cffi`), nunca en texto plano.
- JWT HS256 con expiración configurable; en producción se exige `JWT_SECRET` de ≥32 caracteres.
- Token almacenado en `flutter_secure_storage` (Keystore/plataforma), no en `SharedPreferences`.
- Autorización por comercio en cada consulta/mutación; 404 para recursos ajenos.
- Validación estricta con Pydantic; el servidor calcula precios de catálogo y total (ignora importes del cliente para productos de catálogo).
- Idempotencia en cobros y deduplicación de webhooks/transacciones.
- Firma de webhooks Standard Webhooks con comparación en tiempo constante y tolerancia temporal.
- Rate limiting en memoria por IP (300 req/min general, 30 req/min en auth, configurable).
- CORS configurable; cabeceras de seguridad (HSTS, nosniff, X-Frame-Options) en Caddy.
- Logs sin API keys ni tokens; mensajes de error del proveedor sanitizados.
- `PEY_MOCK=true` y `APP_ENV=production` son incompatibles: el arranque falla.
- Validaciones de arranque para secretos en producción (`Settings.validate_runtime`).

---

## 9. Despliegue

Ver [`docs/deployment.md`](docs/deployment.md) para:
- Docker Compose local y producción con HTTPS automático (Caddy + Let's Encrypt).
- Variables de entorno y generación de secretos.
- Configuración del webhook de Pey en el portal.
- Compilación Android (local y CI con GitHub Actions, Java 17).
- PostgreSQL opcional, migraciones Alembic, backups y solución de problemas.

---

## 10. Documentación y entregables

| Entregable | Ubicación |
|---|---|
| Código fuente frontend / backend | `frontend/`, `backend/` |
| Modelos de base de datos y migración | `backend/app/models/models.py`, `backend/migrations/` |
| Pruebas automatizadas | `backend/tests/`, `frontend/test/` |
| Configuración Docker | `backend/Dockerfile`, `docker-compose.yml`, `docker-compose.prod.yml`, `deploy/Caddyfile` |
| Documentación OpenAPI | `/docs`, `/redoc`, `docs/openapi.json` |
| README profesional | `README.md` |
| `.env.example` | `backend/.env.example`, `.env.example` |
| Instrucciones de compilación y despliegue | `docs/deployment.md` |
| CI/CD Android | `.github/workflows/ci.yml` |
| Diagrama de arquitectura | `docs/architecture.md` (+ Mermaid en este README) |
| Guion de presentación | `docs/presentation-script.md` |
| Guion de video demostrativo | `docs/video-script.md` |
| Registro de limitaciones conocidas | `docs/limitations.md` |
| Ejemplos de solicitudes/respuestas | `docs/api-examples.md` |

---

## 11. Progreso estimado del prototipo

Porcentajes estimados al cierre de este bloque. Se distingue entre código generado, código ejecutado y funcionalidad comprobada:

| Área | Avance estimado | Nota |
|---|---:|---|
| Arquitectura | 95% | Diseño, diagramas y estructura implementados |
| Frontend | 85% | Pantallas y flujos completos; APK sin compilar en este entorno |
| Backend | 95% | API completa; 30 pruebas pasando |
| Punto de venta | 95% | POS, carrito, productos, conceptos libres, borradores |
| Reconocimiento de voz | 80% | Parser de reglas (20 tests), diagnóstico de disponibilidad y fallback “Escribir orden” (8 tests); integración `speech_to_text` no probada con micrófono físico aquí |
| Integración Pey | 75% | Cliente real implementado contra OpenAPI + tests con transporte simulado; falta prueba con API Key real |
| Confirmación bancaria | 60% | Reconciliación, webhook y reglas de revisión probados con mock; transferencia real pendiente |
| Persistencia | 90% | SQLite + migraciones + caché local; PostgreSQL soportado por URL |
| Historial | 90% | Filtros, detalle y estado; probado en backend/tests |
| Dashboard | 90% | Métricas reales y estados vacíos; probado en backend/tests |
| Seguridad | 85% | Argon2, JWT, aislamiento, rate limit, firmas, secretos; rate limit en memoria y sin refresh token |
| Diseño | 85% | Material 3, paleta y componentes; sin validación visual en dispositivo físico |
| Android | 50% | Manifiesto, permisos, network config y CI listos; APK no compilado por bloqueo del entorno |
| Despliegue | 80% | Docker/Compose/Caddy/CI escritos; Compose no ejecutado aquí (sin Docker) |
| Documentación | 95% | README, arquitectura, API, despliegue, guiones y limitaciones |
| **Avance general** | **~82%** | Prototipo demostrable en modo mock + integración Pey real lista para credenciales |

---

**TIKEPAY · Dicta, suma y cobra.**
Digitalizar un negocio puede ser tan sencillo como hablar.
