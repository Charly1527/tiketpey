# Guion de presentación · TikePay

Duración objetivo: **4–5 minutos** + preguntas. Preparar el backend (Docker local con `PEY_MOCK=true` o backend con Pey real si se autorizó la prueba) y la app abierta en Inicio con sesión iniciada.

## Antes de entrar (checklist)

- [ ] Backend responde `GET /api/health` (modo `pey` si hay API Key real; `mock` si es demo).
- [ ] Comercio de demo registrado con catálogo inicial.
- [ ] App en la pestaña **Inicio**, carrito vacío.
- [ ] Si se usa modo demo, decir con claridad “pagos simulados en modo demostración”; si se usa Pey real, tener configurada la cuenta y un monto pequeño autorizado.
- [ ] No afirmar ahorros, comisiones ni tiempos no medidos.

## 1. Gancho (30 s)

> “En México, miles de taquerías, fondas y tienditas siguen vendiendo con una nota de papel y una calculadora. Eso provoca errores, cuentas incompletas y poca adopción de pagos digitales. TikePay convierte esa nota en un punto de venta inteligente: **dicta, suma y cobra**.”

## 2. Problema y propuesta (30 s)

- Público: micro y pequeños comercios (taquerías, cafeterías, fondas, abarrotes, mercados).
- Diferenciador: lenguaje natural en español de México + nota digital + cobro CoDi real vía Pey + verificación del pago en el backend.
- No es una landing ni una simulación: app Flutter, backend FastAPI, base de datos, pruebas y despliegue.

## 3. Demo en vivo (2.5 min)

1. **Dictar (20 s).** Toca el micrófono o, si el ruido del lugar lo impide, toca **Probar ejemplo** y muestra la transcripción:
   > “Dos cafés, tres conchas y un agua.”
   Señala cómo aparecen los tres conceptos con cantidades y el total fijo **$115.00**.
2. **Corregir con voz (20 s).** Toca de nuevo el micrófono o usa el ejemplo de “Agrega cinco tacos y quita una torta” o “Cambia la cantidad de cafés a tres”. Si se dicta algo desconocido, muestra que TikePay pregunta antes de agregarlo como concepto libre y nunca inventa productos.
3. **Ajuste táctil (15 s).** Agrega un producto del catálogo, incrementa una cantidad y señala categorías, búsqueda y “Frecuentes”. Menciona que el catálogo de 9 productos es editable.
4. **Cobrar con CoDi (40 s).** Toca **Cobrar CoDi**:
   - Se crea la venta en el backend y se genera el QR CoDi con Pey.
   - Señala monto, referencia, vigencia y mensaje “Esperando pago…” con consulta cada 5 segundos.
   - En modo demo, pulsa **Simular pago (demo)** y aclara que es una simulación visible para la demo. En modo real, muestra el escaneo desde una app bancaria autorizada y espera la confirmación.
   - Al confirmarse: “¡Pago confirmado!”, comprobante con folio y botón **Compartir comprobante**.
5. **Ventas y dashboard (30 s).** Ve a **Ventas**: ingresos confirmados del día, ticket promedio, CoDi confirmados, productos más vendidos y evolución. Abre el detalle de la venta y muestra estado, referencia y comprobante compartible. Recuerda: solo las ventas `paid` suman; pendientes, canceladas y `review` no.
6. **Productos y configuración (15 s).** Muestra la creación/edición de un producto y en Configuración el modo de proveedor, la URL del backend y que la API Key de Pey nunca está en el teléfono.

## 4. Arquitectura y confianza (40 s)

- Flutter + Material 3 (Android prioritario, web adicional) y backend FastAPI + SQLAlchemy + Alembic + SQLite/PostgreSQL.
- La API Key de Pey vive **solo** en el backend; la app usa JWT y nunca ve credenciales del proveedor.
- Reglas financieras: importes en centavos enteros, validación de monto/moneda/método en servidor, idempotencia, detección de pagos duplicados, tardíos y discrepancias → estado `review` con historial auditable.
- Webhook firmado (Standard Webhooks) como complemento del polling.
- Pruebas: 30 del backend y 44 del frontend ejecutadas; compilación web verificada. Ser honesto: “la transferencia real con Pey requiere la API Key y una prueba autorizada; el APK se compila en CI/Android Studio”.

## 5. Cierre (20 s)

> “TikePay no pide al comerciante aprender un sistema administrativo: le permite hablar como ya habla con sus clientes. Dicta, suma y cobra. Digitalizar un negocio puede ser tan sencillo como hablar.”

## Preguntas frecuentes y respuestas sugeridas

- **¿Es un pago real?** En producción, sí: el backend llama a la API oficial de Pey y solo confirma con una transacción `PAID` válida. En la demo actual estamos en modo simulado claramente etiquetado (o mostrar el modo real si está configurado).
- **¿Qué pasa si el cliente paga dos veces o paga de más?** El backend marca `review`, registra el evento y no lo cuenta como ingreso confirmado hasta conciliarlo.
- **¿Qué pasa si se cae internet?** Se puede consultar catálogo, armar la nota y guardar borradores; cobrar y confirmar siempre requiere conexión.
- **¿Necesita IA de pago?** No para el prototipo: el intérprete de voz es un motor de reglas en Dart, probado localmente, que no autoriza pagos.
- **¿Es factura fiscal?** No; es un comprobante interno TikePay y así se indica. La integración fiscal es evolución futura.
- **¿Funciona en iPhone?** El foco es Android; la arquitectura Flutter es portable, pero iOS no está probado.
