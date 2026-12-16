# Guion de video demostrativo · TikePay

Duración objetivo: **2:30–3:00 min**. Resolución recomendada: grabación vertical de teléfono o ventana móvil (1080×1920 / 9:16) con audio claro. Si se graba con `PEY_MOCK=true`, mostrar el aviso “Modo demo · pagos simulados” y decirlo en voz alta.

## Escena 1 · Apertura (0:00–0:15)

- **Visual:** logo TikePay y eslogan sobre fondo azul oscuro; corte a la pantalla de bienvenida de la app.
- **Voz en off:** “Así se cobra hoy en muchos pequeños negocios: una nota de papel, una calculadora y prisa. Así se cobra con TikePay: dicta, suma y cobra.”

## Escena 2 · Bienvenida y registro (0:15–0:35)

- **Visual:** pantalla de bienvenida con las tarjetas DICTA / SUMA / COBRA. Tocar “Crear mi negocio”, llenar nombre del negocio, tipo, nombre, correo y contraseña. Entrar a la pantalla principal.
- **Voz en off:** “TikePay es una app para micro y pequeños comercios de México. Al crear el negocio se carga un catálogo inicial editable de nueve productos.”

## Escena 3 · Dictado por voz (0:35–1:10)

- **Visual:** pantalla Inicio. Tocar el micrófono; mostrar el indicador de escucha y la transcripción. Decir claramente: “Dos cafés, tres conchas y un agua.” La nota digital muestra 2×Café, 3×Concha, 1×Agua y el total fijo $115.00.
  - *Plan B si no hay micrófono disponible en la grabación:* tocar “Probar ejemplo” y mostrar la misma frase.
- **Voz en off:** “Con reconocimiento de voz en español de México, TikePay interpreta productos, cantidades y sinónimos. El motor de reglas funciona sin APIs de inteligencia artificial de pago. La voz nunca confirma pagos: solo arma la nota.”

## Escena 4 · Ajustes y catálogo (1:10–1:35)

- **Visual:** tocar “Probar ejemplo” con “Agrega cinco tacos y quita una torta” o “Cambia la cantidad de cafés a tres”. Luego agregar un producto tocando el catálogo, ajustar cantidad con +/− y eliminar una línea. Mostrar búsqueda y categorías.
- **Voz en off:** “También puedes corregir todo de forma táctil. Si TikePay no reconoce un producto, pregunta antes de agregarlo como concepto libre: nunca inventa productos ni precios.”

## Escena 5 · Cobro CoDi con Pey (1:35–2:20)

- **Visual:** tocar “Cobrar CoDi”. Mostrar “Generando QR CoDi…”, luego la pantalla con monto $115.00, QR, referencia y vigencia en cuenta regresiva.
  - **Si es modo demo:** mostrar el aviso amarillo de modo demostración, tocar “Simular pago (demo)” y aclarar en voz alta: “En esta grabación el pago es simulado”.
  - **Si es Pey real autorizado:** grabar el escaneo desde otra app bancaria y esperar la confirmación.
- **Voz en off:** “TikePay registra la venta en el backend y genera un QR CoDi real con la API oficial de Pey. La aplicación consulta el estado cada cinco segundos. Solo cuando el backend valida una transacción pagada, con el monto y la moneda exactos, muestra la confirmación.”

## Escena 6 · Confirmación y comprobante (2:20–2:40)

- **Visual:** pantalla verde “¡Pago confirmado!”, comprobante con folio, ítems y total; tocar “Compartir comprobante” y mostrar la hoja nativa de compartir de Android (o el texto del comprobante). Volver a Inicio con la nota vacía.
- **Voz en off:** “Al confirmarse se genera un comprobante interno compartible. No es una factura fiscal CFDI. Un pago con importe incorrecto, tardío o duplicado quedaría en revisión y no se contaría como ingreso.”

## Escena 7 · Historial y dashboard (2:40–2:55)

- **Visual:** pestaña Ventas: ingresos confirmados del día, ticket promedio, Cobros CoDi confirmados, productos más vendidos y barras de evolución. Abrir el detalle de la venta y mostrar estado Pagado y referencia.
- **Voz en off:** “El dashboard usa datos reales del negocio: solo las ventas con pago confirmado cuentan como ingreso.”

## Escena 8 · Cierre (2:55–3:05)

- **Visual:** pantalla Configuración mostrando modo de proveedor y URL del backend; corte final a logo TikePay y eslogan.
- **Voz en off:** “La API Key de Pey vive solo en el backend. TikePay: dicta, suma y cobra. Digitalizar un negocio puede ser tan sencillo como hablar.”

## Notas de producción

- Grabar con buena iluminación y audio; usar micrófono de diadema si hay ruido.
- No mostrar secretos, correos reales sensibles ni la API Key.
- Si se usa backend local en emulador, la URL es `http://10.0.2.2:8000`; si se usa backend HTTPS público, configurar `--dart-define=BACKEND_URL=https://...`.
- Si el simulador de voz falla en la grabación, usar el botón “Probar ejemplo” (es parte de la app) y mantener la honestidad sobre lo que se muestra.
- No incluir afirmaciones de ahorro, comisiones o velocidad sin medición verificable.
