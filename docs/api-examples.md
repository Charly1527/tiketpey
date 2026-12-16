# Ejemplos de la API TikePay

Base local: `http://localhost:8000`. Todos los importes monetarios están en **centavos enteros**. El esquema completo está en [`openapi.json`](openapi.json) y en `/docs`.

## 1. Salud

```bash
curl -s http://localhost:8000/api/health
```

```json
{
  "status": "ok",
  "app_name": "TikePay API",
  "app_version": "1.0.0",
  "app_env": "development",
  "provider_mode": "mock",
  "provider_ready": true,
  "time": 1797398734
}
```

## 2. Registro de comercio y propietario

```bash
curl -s -X POST http://localhost:8000/api/auth/register \
  -H 'Content-Type: application/json' \
  -d '{
    "business_name": "Taquería Doña Rosa",
    "business_type": "Taquería",
    "name": "Rosa",
    "email": "rosa@tikepay.mx",
    "password": "secreto123"
  }'
```

Respuesta `201`:

```json
{
  "access_token": "<jwt>",
  "token_type": "bearer",
  "user": {"id": 1, "business_id": 1, "name": "Rosa", "email": "rosa@tikepay.mx", "role": "owner", "created_at": 1797398734},
  "business": {"id": 1, "name": "Taquería Doña Rosa", "business_type": "Taquería", "configuration": {"currency": "MXN", "country": "MX", "locale": "es_MX"}, "created_at": 1797398734}
}
```

Guarda el token:

```bash
TOKEN="<access_token>"
```

Login: `POST /api/auth/login` con `{"email": "...", "password": "..."}`.
Sesión actual: `GET /api/auth/me` con `Authorization: Bearer $TOKEN`.

## 3. Productos

```bash
# Catálogo inicial (9 productos sembrados al registrarse)
curl -s http://localhost:8000/api/products -H "Authorization: Bearer $TOKEN"

# Crear
curl -s -X POST http://localhost:8000/api/products \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"name":"Pastel","category":"Postres","price_cents":3500}'

# Editar
curl -s -X PUT http://localhost:8000/api/products/10 \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"price_cents":4000,"category":"Postres"}'

# Desactivar (soft-delete)
curl -s -X DELETE http://localhost:8000/api/products/10 -H "Authorization: Bearer $TOKEN"
```

Filtros: `?search=past&category=postres&include_inactive=true`.

## 4. Venta con productos de catálogo y concepto libre

Los precios de productos con `product_id` los toma el servidor del catálogo (cualquier `unit_price_cents` enviado se ignora). Los conceptos libres requieren `concept` y `unit_price_cents` > 0.

```bash
curl -s -X POST http://localhost:8000/api/sales \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{
    "items": [
      {"product_id": 1, "quantity": 2},
      {"product_id": 2, "quantity": 3},
      {"product_id": 3, "quantity": 1}
    ]
  }'
```

Respuesta `201` (extracto):

```json
{
  "id": 1,
  "folio": "T20261215-001-0001",
  "total_cents": 11500,
  "status": "draft",
  "payment_method": null,
  "confirmed_at": null,
  "items": [
    {"id": 1, "product_id": 1, "concept": "Café", "quantity": 2, "unit_price_cents": 2500, "subtotal_cents": 5000},
    {"id": 2, "product_id": 2, "concept": "Concha", "quantity": 3, "unit_price_cents": 1500, "subtotal_cents": 4500},
    {"id": 3, "product_id": 3, "concept": "Agua", "quantity": 1, "unit_price_cents": 2000, "subtotal_cents": 2000}
  ],
  "payment": null
}
```

## 5. Crear cobro CoDi

```bash
curl -s -X POST http://localhost:8000/api/payments \
  -H "Authorization: Bearer $TOKEN" \
  -H 'Idempotency-Key: venta-1-cobro-1' \
  -H 'Content-Type: application/json' \
  -d '{"sale_id": 1}'
```

Respuesta `201` (nuevo) o `200` (idempotente/reutilizado):

```json
{
  "id": 1,
  "sale_id": 1,
  "business_id": 1,
  "status": "pending",
  "expected_amount_cents": 11500,
  "currency": "MXN",
  "reference": "9016866",
  "qr_string": "{\"TYP\":1,\"v\":\"01\",\"ic\":0,\"IDC\":\"...\"}",
  "pey_qr_id": "...",
  "provider_mode": "pey",
  "provider_transaction_id": null,
  "last_error": null,
  "created_at": 1797398734,
  "expires_at": 1797399334,
  "confirmed_at": null,
  "last_checked_at": null
}
```

Con `PEY_MOCK=true`, el QR contiene `"mock": true` y `provider_mode` es `"mock"`.

## 6. Consultar / simular / cancelar / reintentar

```bash
# Polling: consulta a Pey si está pendiente y concilia
curl -s http://localhost:8000/api/payments/1 -H "Authorization: Bearer $TOKEN"

# Solo modo demo: simula un pago PAID
curl -s -X POST http://localhost:8000/api/payments/1/simulate-paid \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{}'
# Opcional para probar revisión: {"amount_cents": 100} o {"currency": "USD"}

# Cancelar (local)
curl -s -X POST http://localhost:8000/api/payments/1/cancel -H "Authorization: Bearer $TOKEN"

# Reintentar cobro de una venta failed/expired
curl -s -X POST http://localhost:8000/api/payments \
  -H "Authorization: Bearer $TOKEN" -H 'Idempotency-Key: venta-1-reintento-2' \
  -H 'Content-Type: application/json' -d '{"sale_id": 1}'
```

Estados posibles del cobro: `pending`, `paid`, `expired`, `cancelled`, `failed`, `review`.

## 7. Historial, recibo y dashboard

```bash
curl -s "http://localhost:8000/api/sales?status=paid&date_from=2026-12-01&date_to=2026-12-31&folio=T2026" \
  -H "Authorization: Bearer $TOKEN"

curl -s http://localhost:8000/api/sales/1 -H "Authorization: Bearer $TOKEN"
curl -s http://localhost:8000/api/sales/1/receipt -H "Authorization: Bearer $TOKEN"

curl -s http://localhost:8000/api/dashboard/today -H "Authorization: Bearer $TOKEN"
curl -s "http://localhost:8000/api/dashboard/summary?days=30" -H "Authorization: Bearer $TOKEN"
```

Respuesta de dashboard (extracto):

```json
{
  "date": "2026-12-15",
  "confirmed_revenue_cents": 11500,
  "sales_count": 1,
  "avg_ticket_cents": 11500,
  "top_products": [{"name": "Café", "quantity": 2, "revenue_cents": 5000}],
  "codi_confirmed_count": 1,
  "pending_payments_count": 0,
  "sales_evolution": [{"date": "2026-12-09", "revenue_cents": 0, "sales_count": 0}]
}
```

El recibo incluye `receipt_text` listo para compartir y `disclaimer`: “Comprobante interno TikePay. No es una factura fiscal (CFDI).”.

## 8. Webhook de Pey (firma Standard Webhooks)

```http
POST /api/webhooks/pey
webhook-id: msg_123
webhook-timestamp: 1797398734
webhook-signature: v1,<base64(hmac-sha256(secret, "{id}.{timestamp}.{raw_body}"))>
Content-Type: application/json

{
  "amount": 115,
  "codiQrId": "<pey_qr_id>",
  "concept": "TikePay T20261215-001-0001",
  "datePaid": 1797398734,
  "numRef": "9016866",
  "transactionId": "01...",
  "type": "codi.qr.payment_received"
}
```

- Firma inválida o timestamp fuera de ±300 s → `401`.
- `PEY_WEBHOOK_SECRET` vacío → `503`.
- Mismo `webhook-id` → `200 {"status":"duplicate"}`.
- Evento procesado → `200 {"status":"processed","payment_status":"paid"}` (o `"review"` si hay discrepancia).

## 9. Negocio

```bash
curl -s http://localhost:8000/api/business -H "Authorization: Bearer $TOKEN"

curl -s -X PUT http://localhost:8000/api/business \
  -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' \
  -d '{"name":"Taquería Doña Rosa","business_type":"Taquería"}'
```

## 10. Errores comunes

| HTTP | Significado |
|---|---|
| 401 | Token ausente/expirado o firma de webhook inválida |
| 403 | Simulación solicitada sin `PEY_MOCK=true` o rol sin permiso |
| 404 | Recurso inexistente o de otro comercio |
| 409 | Correo duplicado, producto duplicado, venta ya pagada/cancelada, llave de idempotencia usada en otra venta |
| 422 | Validación de datos (precio negativo, concepto libre sin precio, etc.) |
| 429 | Límite de solicitudes alcanzado |
| 502/503 | Error del proveedor Pey, límite de llamadas o conexión |
