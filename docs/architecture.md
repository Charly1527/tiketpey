# Arquitectura de TikePay

## 1. Vista de componentes

```mermaid
flowchart TB
    subgraph Cliente["Flutter · Android / Web"]
        direction TB
        S["Screens (Material 3)"]
        P["Providers (ChangeNotifier)"]
        R["Repositories"]
        API["ApiClient (http)"]
        VP["VoiceParser (Dart puro)"]
        VS["VoiceRecognitionService<br/>speech_to_text es-MX"]
        LC["LocalCache<br/>SharedPreferences JSON"]
        TS["SecureTokenStore<br/>flutter_secure_storage"]
        S --> P
        P --> VP
        VP --> P
        P --> VS
        P --> R
        R --> API
        P --> LC
        R --> LC
        R --> TS
    end

    subgraph Servidor["Backend · FastAPI"]
        direction TB
        MW["Middlewares<br/>CORS · rate limit · validación"]
        AUTH["AuthRouter<br/>Argon2 · JWT"]
        PROD["ProductsRouter"]
        SALE["SalesRouter"]
        PAYR["PaymentsRouter"]
        DASH["DashboardRouter"]
        WH["WebhooksRouter<br/>Standard Webhooks"]
        PS["PaymentsService<br/>idempotencia · conciliación"]
        PC["PeyClient"]
        DB[("SQLAlchemy<br/>SQLite / PostgreSQL")]
        MW --> AUTH & PROD & SALE & PAYR & DASH & WH
        AUTH --> DB
        PROD --> DB
        SALE --> DB
        DASH --> DB
        PAYR --> PS
        WH --> PS
        PS --> DB
        PS --> PC
    end

    Pey["Pey API<br/>api.pey.mx"]
    API -- "HTTPS + Bearer JWT" --> MW
    PC -- "Bearer PEY_API_KEY" --> Pey
    Pey -- "webhook firmado" --> WH
```

## 2. Decisión de diseño: la API Key nunca sale del backend

Flutter solo conoce la URL del backend y un JWT de sesión. `PeyClient` se instancia en el servidor con `PEY_API_KEY`, `PEY_BASE_URL` y timeout. `Settings.validate_runtime()` impide arrancar en producción con `PEY_MOCK=true`, sin `JWT_SECRET` robusto, sin API Key o sin secreto de webhook.

`PaymentsService` orquesta todo el dinero: el cliente envía productos/cantidades (o conceptos libres con precio); el servidor fija precios de catálogo, calcula el total en centavos, crea la venta y el cobro, y solo cambia a `paid` tras evidencia válida del proveedor.

## 3. Secuencia de cobro CoDi

```mermaid
sequenceDiagram
    autonumber
    participant U as Comerciante
    participant F as Flutter (POS/Cobro)
    participant B as Backend FastAPI
    participant D as Base de datos
    participant P as Pey API
    participant C as Cliente bancario

    U->>F: Toca "Cobrar CoDi"
    F->>B: POST /api/sales {items}
    B->>B: Valida productos y precios, calcula total
    B->>D: Inserta Sale(draft) + SaleItems
    B-->>F: SaleOut (folio, total_cents)
    F->>B: POST /api/payments {sale_id} + Idempotency-Key
    B->>D: Crea Payment(pending) / reutiliza cobro activo
    B->>P: POST /codi/qr {amount, concept, expiration, numRef, generateImage:false}
    P-->>B: 201 {id, qrString}
    B->>D: Guarda pey_qr_id, qr_string; Sale=pending; evento qr_created
    B-->>F: PaymentOut(pending, qr_string, reference, expires_at)
    F->>F: Render QR + cuenta regresiva
    U->>C: Muestra QR
    C->>P: Pago CoDi
    loop Cada 5 segundos mientras pending
        F->>B: GET /api/payments/{id}
        B->>P: GET /transaction/codi/qr/{id} (paginado)
        P-->>B: items[] {status, amount, currency, paymentMethod, datePaid}
        B->>B: Aplica reglas financieras
        B->>D: Actualiza Payment/Sale + PaymentEvent
        B-->>F: PaymentOut(status)
    end
    alt Transacción PAID válida
        B->>D: Payment=paid, Sale=paid, confirmed_at, transaction_id
        B-->>F: paid
        F->>F: Oculta QR, muestra confirmación
        F->>B: GET /api/sales/{id}/receipt
        B-->>F: Comprobante (no CFDI)
        F->>F: Compartir (share_plus)
    else Importe/moneda incorrectos, pago tardío o duplicado
        B->>D: Payment=review, Sale=review, evento payment_review
        B-->>F: review
        F->>F: Muestra "Pago en revisión" (no cuenta como ingreso)
    else Sin pago y expires_at alcanzado
        B->>D: Payment=expired, Sale=expired
        B-->>F: expired
    end
```

Si el webhook `codi.qr.payment_received` está configurado, Pey lo envía a `POST /api/webhooks/pey`; el backend valida la firma Standard Webhooks, deduplica por `webhook-id` y procesa la transacción con las mismas reglas (`apply_transactions`). El polling y el webhook son idempotentes y convergentes: comparten `seen_transaction_ids`.

## 4. Máquina de estados

### Venta (`sales.status`)

```mermaid
stateDiagram-v2
    [*] --> draft: POST /api/sales
    draft --> pending: POST /api/payments (QR creado)
    draft --> failed: Error al crear QR
    pending --> paid: Pago válido confirmado
    pending --> expired: Vigencia vencida sin pago
    pending --> cancelled: Cancelación local
    pending --> failed: Error al regenerar/reintentar
    pending --> review: Discrepancia / pago múltiple / tardío
    expired --> pending: Nuevo intento de cobro sobre la misma venta
    failed --> pending: Reintento de cobro
    cancelled --> [*]: Requiere nueva venta
    paid --> review: Segundo pago detectado
    paid --> [*]
```

### Cobro (`payments.status`)

```mermaid
stateDiagram-v2
    [*] --> pending: payment creado
    pending --> paid: PAID + monto exacto + MXN + CODI
    pending --> review: amount/currency/method mismatch
    pending --> expired: expires_at <= now sin pago
    pending --> cancelled: POST /cancel
    pending --> failed: PeyError al crear QR
    expired --> review: Pago tardío
    cancelled --> review: Pago tardío
    failed --> review: Pago tardío
    paid --> review: Segundo pago distinto
    review --> [*]: Conciliación manual (fuera de alcance)
```

Estados internos de TikePay: `draft`, `pending`, `paid`, `expired`, `cancelled`, `failed`, `review`. No equivalen automáticamente a estados de Pey; Pey devuelve `PENDING`/`PAID` en transacciones.

### Reglas de reconciliación (`apply_transactions`)

1. Solo se procesan transacciones con `status == PAID`; `PENDING` se ignora.
2. Si el `id` de la transacción ya está en `seen_transaction_ids` → no-op.
3. Si monto ≠ `expected_amount_cents`, moneda ≠ `MXN` o método ≠ `CODI` → `review` (`amount_mismatch`, `currency_mismatch`, `method_mismatch`).
4. Si la venta/cobro ya estaba `paid` o tiene `provider_transaction_id` y llega otra transacción distinta → `review` (`multiple_payments`).
5. Si el cobro estaba `expired`, `cancelled`, `failed` o en `review` y llega un pago → `review` (`late_payment`).
6. Si estaba `pending` y todo coincide → `paid`, guarda `provider_transaction_id`, `confirmed_at` (de `datePaid` o ahora), marca la venta `paid` con método `codi` y registra `payment_confirmed`.
7. Cada transición relevante crea un `PaymentEvent` auditable con datos de la transacción.

## 5. Modelo de datos

```mermaid
erDiagram
    BUSINESSES ||--o{ USERS : tiene
    BUSINESSES ||--o{ PRODUCTS : tiene
    BUSINESSES ||--o{ SALES : registra
    BUSINESSES ||--o{ PAYMENTS : cobra
    USERS ||--o{ SALES : atiende
    SALES ||--|{ SALE_ITEMS : contiene
    SALES ||--o{ PAYMENTS : cobra_con
    PRODUCTS ||--o{ SALE_ITEMS : referenciado
    PAYMENTS ||--o{ PAYMENT_EVENTS : audita

    BUSINESSES {
      int id PK
      string name
      string business_type
      json configuration
      datetime created_at
    }
    USERS {
      int id PK
      int business_id FK
      string name
      string email UK
      string password_hash
      string role
    }
    PRODUCTS {
      int id PK
      int business_id FK
      string name
      string category
      int price_cents
      bool active
    }
    SALES {
      int id PK
      string folio UK
      int business_id FK
      int user_id FK
      int total_cents
      string status
      string payment_method
      datetime confirmed_at
    }
    SALE_ITEMS {
      int id PK
      int sale_id FK
      int product_id FK
      string concept
      int quantity
      int unit_price_cents
      int subtotal_cents
    }
    PAYMENTS {
      int id PK
      int sale_id FK
      int business_id FK
      string pey_qr_id UK
      text pey_qr_string
      string reference
      int expected_amount_cents
      string currency
      string status
      string provider_mode
      string idempotency_key
      string provider_transaction_id
      json seen_transaction_ids
      datetime expires_at
      datetime confirmed_at
      datetime last_checked_at
      string last_error
    }
    PAYMENT_EVENTS {
      int id PK
      int payment_id FK
      string event_type
      string message
      json data
      datetime created_at
    }
    WEBHOOK_EVENTS {
      int id PK
      string webhook_id UK
      string event_type
      json payload
    }
```

- Todos los importes monetarios son **enteros en centavos** (`price_cents`, `unit_price_cents`, `subtotal_cents`, `total_cents`, `expected_amount_cents`). Solo al hablar con Pey se convierte a pesos con `Decimal` y redondeo half-up.
- Restricciones: FKs con `ON DELETE`, unicidad de email, folio, `(business_id, name)` en productos, `(business_id, idempotency_key)` en cobros, `pey_qr_id`, `webhook_id`; checks de precios/cantidades/totales no negativos.
- Migraciones con Alembic (`migrations/versions/02049ac5f960_initial_schema.py`).

## 6. Frontend Flutter

### Capas

- **Screens** (`lib/screens`): `AuthFlowScreen` (bienvenida/login/registro), `ShellScreen` (navegación inferior), `HomeScreen` (POS + voz + nota), `PaymentScreen` (QR, vigencia, polling, comprobante), `SalesScreen` (dashboard + historial + filtros), `ProductsScreen` (CRUD catálogo), `SettingsScreen`.
- **Providers** (`ChangeNotifier` + `provider`): `SessionProvider`, `CatalogProvider`, `PosProvider`, `CheckoutProvider`, `DashboardProvider`, `SalesProvider`.
- **Repositories**: `AuthRepository`, `CatalogRepository`, `SalesRepository` (API + caché local).
- **Services**: `ApiClient`, `LocalCache`, `TokenStore` (`flutter_secure_storage`), `VoiceRecognitionService` (`speech_to_text`).

### Voz: pipeline

```mermaid
flowchart LR
    MIC["Micrófono Android<br/>speech_to_text es-MX"] --> TXT["Transcripción parcial/final"]
    TXT --> NORM["VoiceParser.normalize<br/>minúsculas, sin acentos, puntuación"]
    NORM --> CLAUSE["División en cláusulas<br/>(comas, y/e sin romper números)"]
    CLAUSE --> INTENT["Intención<br/>agregar / quitar / cambiar cantidad / total / implícito"]
    INTENT --> ITEM["Extracción de cantidad,<br/>precio explícito y descripción"]
    ITEM --> MATCH["Coincidencia con catálogo<br/>singular/plural, sinónimos, Levenshtein"]
    MATCH --> RESULT["VoiceParseResult<br/>actions + warnings + unknown"]
    RESULT --> POS["PosProvider.applyVoiceResult<br/>actualiza nota; desconocidos se confirman con el usuario"]
```

El parser es Dart puro y se prueba sin micrófono ni plugins (`test/voice_parser_test.dart`). La UI muestra transcripción, indicador de escucha, permisos/errores y permite corregir manualmente cantidades o eliminar líneas. Productos desconocidos nunca se agregan solos: se pide confirmación y precio para convertirlos en concepto libre. Ambigüedades muestran las opciones del catálogo.

### Cobro en el cliente

`CheckoutProvider` coordina:

1. `POST /api/sales` → estado `creatingSale`.
2. `POST /api/payments` con `Idempotency-Key` → `creatingPayment`.
3. Estado `waiting`; `Timer.periodic(5s)` llama `GET /api/payments/{id}` (un solo poll en vuelo a la vez).
4. Al recibir `paid`: detiene el timer, ejecuta una sola vez el callback de confirmación (limpia carrito, refresca dashboard/historial/health), obtiene el comprobante y pasa a `paid`.
5. `expired`/`cancelled`/`failed`/`review` detienen el polling y muestran acciones (reintentar, generar nuevo QR, volver). Un reintento sobre venta cancelada crea una venta nueva; en venta `failed`/`expired` reutiliza la venta y crea un cobro nuevo.
6. Si el usuario sale de la pantalla de cobro, el polling continúa en el provider y el POS muestra un banner “Cobro en curso · Ver cobro”.

### Modo sin conexión

- Caché local en `SharedPreferences` (JSON): catálogo activo, borrador de nota, contadores de uso para frecuentes, última sesión (usuario/negocio, **sin token**), dashboard e historial.
- Si falla la red (`statusCode == 0`): catálogo y borrador siguen disponibles; dashboard/historial muestran banner de caché; la sesión cacheada permite abrir el POS. Un `401` cierra la sesión y limpia datos locales (evita fuga entre comercios).
- Cobrar CoDi, confirmar pagos, gestionar productos y ver el comprobante requieren conexión y evidencia del backend.
- El JWT se guarda cifrado con `flutter_secure_storage`, nunca en `SharedPreferences`.

### Tema y UX

- Paleta: azul oscuro `#0F172A`, verde esmeralda `#10B981`, verde oscuro `#047857`, blanco, fondo `#F8FAFC`, gris `#64748B`, advertencia `#F59E0B`, error `#DC2626`.
- Material 3, tarjetas redondeadas, botones táctiles amplios, navegación inferior (Inicio, Ventas, Productos, Configuración), estados vacíos y mensajes en español de México.
- El total y el botón de cobro permanecen fijos en la parte inferior de la pantalla principal.

## 7. Seguridad y operación

- **Autenticación**: Argon2 (`time_cost=3`, `memory_cost=64 MiB`), JWT HS256 con `sub`, `bid`, `iat`, `exp`.
- **Rate limit**: middleware en memoria por IP (general y auth). En despliegue multi-instancia debe moverse a Redis/API Gateway (limitación documentada).
- **Webhooks**: verificación de firma Standard Webhooks, tolerancia ±300 s, deduplicación por `webhook-id` y por `transactionId`.
- **CORS**: orígenes configurables por variable.
- **Errores**: validación Pydantic traducida a mensajes legibles; errores del proveedor con `error_type`/`request_id` en eventos, sin exponer secretos.
- **Producción**: `APP_ENV=production` obliga a secretos robustos, prohíbe `PEY_MOCK` y exige API Key y secreto de webhook. Caddy provee HTTPS automático con HSTS y cabeceras de seguridad.
- **Arranque**: `alembic upgrade head` y luego `uvicorn`; `create_all` es idempotente pero Alembic es la fuente de verdad del esquema.
