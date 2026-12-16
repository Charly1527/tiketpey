# Registro de limitaciones conocidas

Este documento separa con claridad lo que está implementado y probado de lo que no pudo comprobarse en el entorno de construcción. No se presentan resultados de ejecución que no se hayan obtenido realmente.

## 1. Integración Pey y dinero real

- **Sin transferencia real verificada.** El cliente HTTP de Pey se implementó contra la especificación oficial (`https://docs.pey.mx/openapi.json`, versión `2026-10-20`) y se probó con `httpx.MockTransport`. El 2026-12-16 se probó con una API Key real proporcionada para pruebas: la autenticación funcionó (`GET /transaction/api-key` → `200`) y el intento de crear un QR de **$0.01 MXN** (`POST /codi/qr`) fue rechazado por Pey con `400 INVALID_STATE · "API key does not have CoDi enabled"`. El backend devolvió `502` con el mensaje sanitizado, dejó venta y cobro en `failed` y no filtró la API Key en respuestas ni logs. Para completar la verificación con QR real hay que habilitar CoDi en esa API Key en el portal de Pey y ejecutar la prueba opt-in `tests/test_pey_real_integration.py` (`PEY_REAL_TEST=1 PEY_API_KEY=... pytest tests/test_pey_real_integration.py -s`). La recepción efectiva de una transferencia real (pago del cliente desde su banca) sigue pendiente de autorización y prueba controlada.
- **Webhook no probado con Pey real.** La verificación de firma Standard Webhooks y el procesamiento de `codi.qr.payment_received` se probaron con eventos firmados localmente en tests, no con entregas reales de Pey. El polling de 5 s funciona como respaldo si el webhook no está configurado.
- **Modo demo (`PEY_MOCK=true`)**: el proveedor simulado genera QR con prefijo `MOCK` y los pagos se disparan con `POST /api/payments/{id}/simulate-paid`. La app muestra un aviso visible “Modo demo · pagos simulados”. Este modo no sustituye la integración real y el backend se niega a arrancar con `PEY_MOCK=true` en `APP_ENV=production`.
- La cuenta receptora de pruebas publicada por Pey recibe transferencias reales no reembolsables; no debe usarse como cuenta comercial definitiva ni ejecutar transferencias sin autorización.
- No se implementó cancelación remota del QR (la API pública de Pey consultada no expone un endpoint de cancelación). Cancelar en TikePay es local; un pago posterior queda en `review`.
- La conciliación en estado `review` es manual: el prototipo registra el evento, no cuenta el monto como ingreso confirmado y no ofrece todavía una pantalla de resolución administrativa.

## 2. Compilación y ejecución

- **APK Android no generado en este entorno.** `flutter build apk --debug` falló porque el entorno usa JDK 27 con Gradle 9.5 (incompatibilidad reportada por Flutter) y solo tiene Android SDK 35 mientras Flutter 3.50 requiere SDK 36. El código Android (manifiesto, permisos, network security config, Gradle) y el workflow CI con JDK 17 están listos; el APK debe compilarse en Android Studio o en GitHub Actions.
- **Docker no ejecutado aquí.** `Dockerfile`, `docker-compose.yml`, `docker-compose.prod.yml` y `deploy/Caddyfile` están escritos pero no se ejecutaron en el entorno de generación porque Docker no estaba instalado. No hay evidencia de ejecución de contenedores.
- **Flutter Web** sí compiló (`flutter build web --release`). No se probó visualmente en Chrome porque no estaba instalado en el entorno. El reconocimiento de voz web depende del navegador y de HTTPS; el parser de reglas y el resto de flujos están probados con tests.
- **Micrófono físico no probado.** La integración `speech_to_text` (locale `es_MX`, permisos Android, parciales/finales, manejo de errores) está implementada; las pruebas cubren el parser de reglas (20 casos) y el diagnóstico de disponibilidad/errores (8 casos), pero no la captura real de audio en un dispositivo. El reconocimiento depende del motor de voz del sistema: en Web requiere Chrome/Edge y contexto seguro (HTTPS o localhost); en Android requiere permiso de micrófono y un servicio de reconocimiento (por ejemplo “Servicios de voz de Google”); un emulador sin Google Play suele no tenerlo. Como alternativa siempre disponible está “Escribir orden”, que usa el mismo parser.
- **Sin validación visual en dispositivo físico.** El diseño Material 3 se verificó con análisis estático, build web y una prueba de widget; no se recorrió toda la UI en un teléfono real.

## 3. Alcance del producto

- **Un solo usuario/rol activo en la UI.** El backend tiene `role` y restringe la edición del negocio a `owner`; no existe todavía gestión de empleados ni múltiples usuarios por comercio desde la app (P2).
- **Sin inventario, predicción de ventas, sucursales, integraciones fiscales ni analítica avanzada** (P2). Tampoco se genera CFDI: los comprobantes son internos y así se indica en el texto compartido.
- **Comprobante sin PDF/imagen.** Se comparte texto formateado con la hoja nativa de Android (`share_plus`) o se copia al portapapeles como respaldo. No se genera un PDF con logotipo gráfico.
- **Voz basada en reglas.** El parser cubre las frases del brief y variaciones razonables (números hablados, sinónimos, plurales, errores leves). Frases muy coloquiales, regionalismos no listados, varios productos dentro de una misma cláusula sin comas ni “y”, o precios con centavos hablados (“veinte con cincuenta”) pueden no interpretarse y se reportan como desconocidos para corrección manual. No usa modelos de lenguaje ni APIs de IA de pago.
- **Sin autenticación biométrica, refresh tokens ni recuperación de contraseña.** El JWT dura 7 días por defecto y se guarda en almacenamiento seguro del dispositivo.
- **Rate limiting en memoria.** Adecuado para una instancia; en despliegue multi-instancia debe usarse Redis o gateway.
- **CORS abierto por defecto (`*`) en desarrollo.** Debe restringirse en producción vía `CORS_ORIGINS`.
- **Sesión offline de solo lectura.** Con la sesión cacheada se puede consultar catálogo, borradores y datos sincronizados, pero no se encolan ventas/cobros offline. Los cobros requieren conexión y evidencia del backend.
- **No se probó PostgreSQL en ejecución.** El backend usa SQLAlchemy y la URL de conexión soporta `postgresql+psycopg`, pero todas las pruebas se ejecutaron con SQLite.
- **`flutter_secure_storage_web`** usa librerías legacy (`dart:html`/`dart:js`) y produce advertencias de compilación WASM; el build JavaScript estándar funciona.

## 4. Seguridad

- No se realizó un pentest ni auditoría externa de seguridad.
- La sesión no implementa revocación de tokens (JWT stateless) ni rotación de refresh tokens.
- Los logs usan logging estándar; se evita registrar secretos, pero no hay un pipeline de sanitización centralizado para todos los mensajes de error de entrada.
- Las claves de firma de producción y la API Key de Pey no están incluidas en el repositorio; deben configrarse como secretos del entorno.

## 5. Pruebas

- Las pruebas del backend usan `PEY_MOCK=true` y `httpx.MockTransport`; están aisladas de producción y no realizan llamadas de red reales.
- No hay pruebas instrumentadas en dispositivo/emulador (integración de plugins de micrófono, cifrado seguro y compartir nativo).
- El resultado exacto de las pruebas ejecutadas en este entorno fue: backend **30 passed**, frontend **52 passed**, `flutter analyze` sin issues, `flutter build web --release` exitoso, humo HTTP backend exitoso.
