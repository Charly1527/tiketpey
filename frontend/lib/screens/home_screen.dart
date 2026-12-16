import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/core/utils/money.dart';
import 'package:tikepay/core/voice/voice_parser.dart';
import 'package:tikepay/models/voice_parse_result.dart';
import 'package:tikepay/providers/catalog_provider.dart';
import 'package:tikepay/providers/checkout_provider.dart';
import 'package:tikepay/providers/dashboard_provider.dart';
import 'package:tikepay/providers/pos_provider.dart';
import 'package:tikepay/providers/sales_provider.dart';
import 'package:tikepay/providers/session_provider.dart';
import 'package:tikepay/screens/payment_screen.dart';
import 'package:tikepay/services/voice_service.dart';
import 'package:tikepay/services/vosk_voice_service.dart';
import 'package:tikepay/widgets/cart_item_tile.dart';
import 'package:tikepay/widgets/connectivity_chip.dart';
import 'package:tikepay/widgets/product_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final VoiceRecognitionService _voice = VoiceRecognitionService();
  final VoskVoiceService _vosk = VoskVoiceService();
  Timer? _voskTimer;
  bool _voskRecording = false;
  bool _voskBusy = false;
  final TextEditingController _searchController = TextEditingController();
  bool _listening = false;
  bool _startingVoice = false;
  bool _processedFinal = false;
  String _transcript = '';
  String? _voiceError;
  String? _lastFeedback;

  static const _examples = [
    'Dos cafés, tres conchas y un agua',
    'Agrega cinco tacos y quita una torta',
    'Dos refrescos y tres quesadillas',
    'Agrega un concepto de cincuenta pesos',
    'Cambia la cantidad de cafés a tres',
  ];
  int _exampleIndex = 0;

  @override
  void dispose() {
    _voskTimer?.cancel();
    unawaited(_vosk.dispose());
    _searchController.dispose();
    unawaited(_voice.cancel());
    super.dispose();
  }

  void _onVoiceError(String message) {
    if (!mounted) return;
    setState(() {
      _listening = false;
      _startingVoice = false;
      _voiceError = message;
    });
  }

  void _onVoiceStatus(String status) {
    if (!mounted) return;
    if (status == 'done' || status == 'notListening') {
      if (_listening) {
        setState(() => _listening = false);
      }
      if (!_processedFinal && _transcript.trim().isNotEmpty) {
        _processedFinal = true;
        _applyTranscript(_transcript);
      }
    }
  }

  void _onVoiceResult(String text, bool isFinal) {
    if (!mounted) return;
    setState(() => _transcript = text);
    if (isFinal && text.trim().isNotEmpty && !_processedFinal) {
      _processedFinal = true;
      _applyTranscript(text);
      unawaited(_voice.stop());
    }
  }

  // Iniciar o detener el reconocimiento de voz propio.
  Future<void> _toggleVosk() async {
    if (_voskBusy || _startingVoice || _listening) return;

    if (_voskRecording) {
      await _finishVosk();
      return;
    }

    setState(() {
      _voskBusy = true;
      _voiceError = null;
      _lastFeedback = null;
      _transcript = '';
    });

    try {
      await _vosk.start();

      if (!mounted) return;

      setState(() {
        _voskRecording = true;
      });

      _voskTimer?.cancel();

      _voskTimer = Timer(
        const Duration(seconds: 18),
        () => unawaited(_finishVosk()),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _voiceError = 'No se pudo grabar: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _voskBusy = false);
      }
    }
  }

  // Enviar el audio al VPS utilizando la sesion actual.
  Future<void> _finishVosk() async {
    if (!_voskRecording || _voskBusy) return;

    _voskTimer?.cancel();

    final api = context.read<SessionProvider>().api;

    setState(() {
      _voskRecording = false;
      _voskBusy = true;
    });

    try {
      final audio = await _vosk.stop();

      if (!mounted) return;

      final resultado = await api.transcribeAudio(audio);

      if (!mounted) return;

      final texto = (resultado['text'] as String? ?? '').trim();

      if (texto.isEmpty) {
        setState(() {
          _voiceError = 'No se reconoció la orden. Intenta nuevamente.';
        });
        return;
      }

      setState(() => _transcript = texto);

      await _reviewVoskOrder(texto);
    } catch (error) {
      if (mounted) {
        setState(() {
          _voiceError = 'No se pudo transcribir: $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _voskBusy = false);
      }
    }
  }

  // Revisar el texto antes de modificar el ticket.
  Future<void> _reviewVoskOrder(String texto) async {
    final controller = TextEditingController(text: texto);

    String? orden;

    try {
      orden = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Revisar orden reconocida'),
          content: TextField(
            controller: controller,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Orden reconocida',
              helperText: 'Puedes corregir el texto.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Aplicar orden'),
            ),
          ],
        ),
      );
    } finally {
      controller.dispose();
    }

    if (!mounted || orden == null || orden.isEmpty) return;

    setState(() {
      _transcript = orden!;
      _processedFinal = true;
    });

    await _applyTranscript(orden);
  }

  Future<void> _toggleListening() async {
    if (_listening) {
      await _voice.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (_startingVoice) return;
    setState(() {
      _startingVoice = true;
      _voiceError = null;
      _lastFeedback = null;
      _transcript = '';
      _processedFinal = false;
    });
    final result = await _voice.initialize(
      onError: _onVoiceError,
      onStatus: _onVoiceStatus,
    );
    if (!mounted) return;
    if (!result.available) {
      setState(() {
        _startingVoice = false;
        _voiceError =
            result.message ??
            'El reconocimiento de voz no está disponible aquí. '
                'Puedes usar “Escribir orden” o agregar productos manualmente.';
      });
      return;
    }
    final started = await _voice.startListening(
      onResult: _onVoiceResult,
      onError: _onVoiceError,
    );
    if (!mounted) return;
    setState(() {
      _startingVoice = false;
      _listening = started;
      if (!started && _voiceError == null) {
        _voiceError = 'No se pudo iniciar el micrófono. Revisa el permiso de voz o usa “Escribir orden”.';
      }
    });
  }

  Future<void> _openTypedOrderDialog() async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Escribir orden'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Escribe tu venta en español, igual que si la dictaras. Se interpreta con el mismo motor de reglas.',
              style: TextStyle(fontSize: 13, color: TikeColors.slate),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('typed_order_input'),
              controller: controller,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
              decoration: const InputDecoration(
                hintText: 'Dos cafés, tres conchas y un agua',
                prefixIcon: Icon(Icons.keyboard_alt_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            key: const Key('typed_order_apply'),
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
    controller.dispose();
    final phrase = text?.trim() ?? '';
    if (!mounted || phrase.isEmpty) return;
    if (_listening) {
      await _voice.cancel();
      if (!mounted) return;
      setState(() => _listening = false);
    }
    setState(() {
      _transcript = phrase;
      _voiceError = null;
      _lastFeedback = null;
      _processedFinal = true;
    });
    await _applyTranscript(phrase);
  }

  Future<void> _useExample() async {
    final phrase = _examples[_exampleIndex % _examples.length];
    setState(() {
      _exampleIndex++;
      _transcript = phrase;
      _voiceError = null;
      _lastFeedback = null;
      _listening = false;
    });
    await _applyTranscript(phrase);
  }

  Future<void> _applyTranscript(String text) async {
    if (!mounted) return;
    final catalog = context.read<CatalogProvider>();
    final pos = context.read<PosProvider>();
    if (catalog.products.isEmpty) {
      setState(() {
        _lastFeedback = 'Primero carga tu catálogo de productos.';
      });
      return;
    }
    final parser = VoiceParser(products: catalog.products);
    final result = parser.parse(text);
    final feedback = pos.applyVoiceResult(result);
    final lines = <String>[...feedback.messages, ...result.warnings];
    setState(() {
      _lastFeedback = lines.isEmpty
          ? 'No se detectaron cambios.'
          : lines.join(' · ');
    });
    if (feedback.unknownActions.isNotEmpty) {
      await _resolveUnknowns(feedback.unknownActions);
    }
    if (!mounted) return;
    if (feedback.showTotal) {
      final total = formatCents(context.read<PosProvider>().totalCents);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(
            Icons.calculate_outlined,
            color: TikeColors.emerald,
            size: 32,
          ),
          title: const Text('Total de la venta'),
          content: Text(
            total,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: TikeColors.navy,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _resolveUnknowns(List<VoiceAction> actions) async {
    for (final action in actions) {
      if (!mounted) return;
      if (action.ambiguous && action.candidates.isNotEmpty) {
        final chosen = await showDialog<dynamic>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('¿Cuál producto era?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '“${action.rawText ?? action.unknownTerm}” coincide con varios productos.',
                  style: const TextStyle(fontSize: 13, color: TikeColors.slate),
                ),
                const SizedBox(height: 12),
                for (final product in action.candidates)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.shopping_bag_outlined),
                    title: Text(product.name),
                    subtitle: Text(formatCents(product.priceCents)),
                    onTap: () => Navigator.of(dialogContext).pop(product),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Omitir'),
              ),
            ],
          ),
        );
        if (chosen != null && mounted) {
          context.read<PosProvider>().addProduct(
            chosen,
            quantity: action.quantity,
            unitPriceCents: action.explicitUnitPriceCents,
          );
        }
      } else {
        await _askFreeConcept(action);
      }
    }
  }

  Future<void> _askFreeConcept(VoiceAction action) async {
    if (!mounted) return;
    final term = (action.unknownTerm ?? 'producto').trim();
    final priceController = TextEditingController(
      text: action.explicitUnitPriceCents != null
          ? formatCentsPlain(action.explicitUnitPriceCents!)
          : '',
    );
    String? error;
    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('No reconocí “$term”'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Puedes agregarlo como concepto libre con cantidad ${action.quantity}.',
                style: const TextStyle(fontSize: 13, color: TikeColors.slate),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Precio unitario (\$)',
                  prefixIcon: const Icon(Icons.attach_money_rounded),
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Omitir'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
              onPressed: () {
                final cents = parsePesosToCents(priceController.text);
                if (cents == null || cents <= 0) {
                  setDialogState(() => error = 'Escribe un precio válido');
                  return;
                }
                final name = term.isEmpty
                    ? 'Concepto libre'
                    : '${term[0].toUpperCase()}${term.substring(1)}';
                context.read<PosProvider>().addFreeConcept(
                  name,
                  cents,
                  quantity: action.quantity,
                );
                Navigator.of(dialogContext).pop(true);
              },
              child: const Text('Agregar'),
            ),
          ],
        ),
      ),
    );
    priceController.dispose();
    if (added == true && mounted) {
      setState(() {
        _lastFeedback = '${_lastFeedback ?? ''} · Concepto libre agregado';
      });
    }
  }

  Future<void> _addFreeConceptDialog() async {
    final conceptController = TextEditingController();
    final priceController = TextEditingController();
    String? error;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Concepto libre'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: conceptController,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Concepto',
                  prefixIcon: Icon(Icons.edit_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: priceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Precio (\$)',
                  prefixIcon: const Icon(Icons.attach_money_rounded),
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
              onPressed: () {
                final concept = conceptController.text.trim();
                final cents = parsePesosToCents(priceController.text);
                if (concept.isEmpty) {
                  setDialogState(() => error = 'Escribe el concepto');
                  return;
                }
                if (cents == null || cents <= 0) {
                  setDialogState(() => error = 'Escribe un precio válido');
                  return;
                }
                context.read<PosProvider>().addFreeConcept(concept, cents);
                Navigator.of(dialogContext).pop();
              },
              child: const Text('Agregar'),
            ),
          ],
        ),
      ),
    );
    conceptController.dispose();
    priceController.dispose();
  }

  Future<void> _startCheckout() async {
    final pos = context.read<PosProvider>();
    final checkout = context.read<CheckoutProvider>();
    final dashboard = context.read<DashboardProvider>();
    final sales = context.read<SalesProvider>();
    final session = context.read<SessionProvider>();
    if (pos.isEmpty || checkout.isActive) return;
    if (!mounted) return;
    unawaited(
      checkout.startCheckout(
        List.of(pos.items),
        onConfirmed: () {
          pos.clearCart();
          unawaited(dashboard.load(silent: true));
          unawaited(sales.load(silent: true));
          unawaited(session.refreshHealth());
        },
      ),
    );
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PaymentScreen()));
  }

  void _openActivePayment() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const PaymentScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final catalog = context.watch<CatalogProvider>();
    final pos = context.watch<PosProvider>();
    final checkout = context.watch<CheckoutProvider>();
    final user = session.session?.user;
    final business = session.session?.business;
    final firstName = (user?.name ?? '').split(' ').first;
    final products = pos.filteredProducts;

    return Scaffold(
      backgroundColor: TikeColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hola, $firstName',
                          style: const TextStyle(
                            fontSize: 13,
                            color: TikeColors.slate,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          business?.name ?? 'TikePay',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: TikeColors.navy,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      ConnectivityChip(
                        online: session.online,
                        cached: catalog.fromCache || session.usingCachedSession,
                      ),
                      if (session.isMockProvider) ...[
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Text(
                            'Modo demo · pagos simulados',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF92400E),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: TikeColors.emerald,
                onRefresh: () async {
                  await catalog.load(silent: true);
                  await session.refreshHealth();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    if (checkout.isActive) ...[
                      _ActivePaymentBanner(onTap: _openActivePayment),
                      const SizedBox(height: 12),
                    ],
                    _buildVoiceCard(),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _searchController,
                      onChanged: pos.setSearch,
                      decoration: InputDecoration(
                        hintText: 'Buscar producto…',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: pos.search.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  pos.setSearch('');
                                },
                                icon: const Icon(Icons.close_rounded),
                              ),
                      ),
                    ),
                    if (pos.frequentProducts.isNotEmpty &&
                        pos.search.isEmpty &&
                        pos.selectedCategory == null) ...[
                      const SizedBox(height: 14),
                      const Text(
                        'Frecuentes',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: TikeColors.slate,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final product in pos.frequentProducts)
                            ActionChip(
                              avatar: const Icon(
                                Icons.bolt_rounded,
                                size: 16,
                                color: TikeColors.darkEmerald,
                              ),
                              backgroundColor: Colors.white,
                              side: const BorderSide(color: TikeColors.border),
                              label: Text(
                                '${product.name} · ${formatCents(product.priceCents)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () => pos.addProduct(product),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 12),
                    _buildCategoryChips(pos),
                    const SizedBox(height: 12),
                    if (catalog.loading && catalog.products.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 36),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (products.isEmpty)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            children: [
                              const Icon(
                                Icons.inventory_2_outlined,
                                size: 36,
                                color: TikeColors.slate,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                catalog.error ??
                                    (pos.search.isNotEmpty
                                        ? 'Sin resultados para “${pos.search}”.'
                                        : 'No hay productos en tu catálogo.'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: TikeColors.slate,
                                ),
                              ),
                              if (catalog.error != null)
                                TextButton(
                                  onPressed: () => catalog.load(),
                                  child: const Text('Reintentar'),
                                ),
                            ],
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final columns = constraints.maxWidth >= 720
                              ? 4
                              : constraints.maxWidth >= 480
                              ? 3
                              : 2;
                          return GridView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: products.length,
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisExtent: 112,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                ),
                            itemBuilder: (context, index) {
                              final product = products[index];
                              return ProductCard(
                                product: product,
                                quantityInCart: pos.quantityOf(product),
                                onAdd: () => pos.addProduct(product),
                              );
                            },
                          );
                        },
                      ),
                    const SizedBox(height: 14),
                    _buildNoteCard(pos),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildCheckoutBar(pos, checkout),
    );
  }

  Widget _buildVoiceCard() {
    final listening = _listening || _startingVoice || _voskRecording;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [TikeColors.navy, Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: TikeColors.navy.withValues(alpha: 0.18),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _toggleVosk,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 62,
                  height: 62,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: listening
                          ? [const Color(0xFFF59E0B), const Color(0xFFDC2626)]
                          : [TikeColors.emerald, TikeColors.darkEmerald],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color:
                            (listening
                                    ? TikeColors.warning
                                    : TikeColors.emerald)
                                .withValues(alpha: 0.45),
                        blurRadius: listening ? 22 : 12,
                        spreadRadius: listening ? 2 : 0,
                      ),
                    ],
                  ),
                  child: Icon(
                    listening ? Icons.stop_rounded : Icons.mic_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _voskBusy
                          ? 'Procesando voz…'
                          : listening
                          ? 'Escuchando…'
                          : 'Dicta tu venta',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      listening
                          ? 'Habla en español. Ej. “dos cafés y tres conchas”.'
                          : 'Toca el micrófono, escribe tu orden o prueba un ejemplo.',
                      style: const TextStyle(
                        color: Color(0xFFCBD5E1),
                        fontSize: 12,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_transcript.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.graphic_eq_rounded,
                    color: TikeColors.emerald,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '“$_transcript”',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_lastFeedback != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: TikeColors.emerald.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: TikeColors.emerald.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                _lastFeedback!,
                style: const TextStyle(
                  color: Color(0xFFD1FAE5),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ),
          ],
          if (_voiceError != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFDC2626).withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _voiceError!,
                style: const TextStyle(
                  color: Color(0xFFFECACA),
                  fontSize: 12,
                  height: 1.35,
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 2,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: (_startingVoice || _voskBusy || _voskRecording)
                    ? null
                    : _useExample,
                style: TextButton.styleFrom(
                  foregroundColor: TikeColors.emerald,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                label: const Text(
                  'Probar ejemplo',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              TextButton.icon(
                key: const Key('typed_order_button'),
                onPressed: (_startingVoice || _voskBusy || _voskRecording)
                    ? null
                    : _openTypedOrderDialog,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFD1FAE5),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.keyboard_alt_outlined, size: 16),
                label: const Text(
                  'Escribir orden',
                  style: TextStyle(fontSize: 12),
                ),
              ),
              TextButton.icon(
                onPressed: (_voskBusy || _voskRecording || _startingVoice)
                    ? null
                    : _toggleListening,
                icon: const Icon(Icons.mic_none, size: 16),
                label: const Text('Voz nativa'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFD1FAE5),
                ),
              ),
              if (_voskRecording)
                TextButton(
                  onPressed: _finishVosk,
                  child: const Text(
                    'Terminar grabación',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              if (_listening)
                TextButton(
                  onPressed: _toggleListening,
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFFFECACA),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Detener', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryChips(PosProvider pos) {
    final categories = pos.categories;
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('Todos'),
              selected: pos.selectedCategory == null,
              onSelected: (_) => pos.setCategory(null),
              selectedColor: const Color(0xFFD1FAE5),
              backgroundColor: Colors.white,
              side: const BorderSide(color: TikeColors.border),
              labelStyle: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: pos.selectedCategory == null
                    ? TikeColors.darkEmerald
                    : TikeColors.navy,
              ),
              showCheckmark: false,
            ),
          ),
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(category),
                selected: pos.selectedCategory == category,
                onSelected: (_) => pos.setCategory(category),
                selectedColor: const Color(0xFFD1FAE5),
                backgroundColor: Colors.white,
                side: const BorderSide(color: TikeColors.border),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: pos.selectedCategory == category
                      ? TikeColors.darkEmerald
                      : TikeColors.navy,
                ),
                showCheckmark: false,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNoteCard(PosProvider pos) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.receipt_long_rounded,
                  size: 20,
                  color: TikeColors.navy,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Nota digital',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: TikeColors.navy,
                  ),
                ),
                const SizedBox(width: 8),
                if (!pos.isEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFD1FAE5),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${pos.totalItems} art.',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: TikeColors.darkEmerald,
                      ),
                    ),
                  ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _addFreeConceptDialog,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                  label: const Text(
                    'Concepto libre',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 6),
              ],
            ),
            if (pos.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(0, 10, 8, 8),
                child: Column(
                  children: [
                    Icon(
                      Icons.edit_note_rounded,
                      size: 38,
                      color: Color(0xFFCBD5E1),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Tu nota está vacía.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: TikeColors.navy,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Toca un producto, dicta tu venta o agrega un concepto libre.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: TikeColors.slate),
                    ),
                  ],
                ),
              )
            else ...[
              const SizedBox(height: 4),
              for (var i = 0; i < pos.items.length; i++) ...[
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: CartItemTile(
                    item: pos.items[i],
                    onIncrement: () => pos.increment(pos.items[i].key),
                    onDecrement: () => pos.decrement(pos.items[i].key),
                    onRemove: () => pos.removeItem(pos.items[i].key),
                  ),
                ),
                if (i < pos.items.length - 1)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Divider(height: 1),
                  ),
              ],
              const Padding(
                padding: EdgeInsets.only(right: 8, top: 8),
                child: Divider(height: 1),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 8, top: 10),
                child: Row(
                  children: [
                    const Text(
                      'Total de la nota',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: TikeColors.slate,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      formatCents(pos.totalCents),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: TikeColors.navy,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCheckoutBar(PosProvider pos, CheckoutProvider checkout) {
    final disabled = pos.isEmpty || checkout.isActive;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: TikeColors.border)),
        boxShadow: [
          BoxShadow(
            color: TikeColors.navy.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 11,
                    color: TikeColors.slate,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  formatCents(pos.totalCents),
                  key: const Key('pos_total'),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: TikeColors.navy,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: ElevatedButton.icon(
                key: const Key('charge_button'),
                onPressed: disabled ? null : _startCheckout,
                icon: Icon(
                  checkout.isActive
                      ? Icons.hourglass_top_rounded
                      : Icons.qr_code_2_rounded,
                ),
                label: Text(
                  checkout.isActive ? 'Cobro en curso' : 'Cobrar CoDi',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivePaymentBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _ActivePaymentBanner({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final checkout = context.watch<CheckoutProvider>();
    final payment = checkout.payment;
    final amount = payment?.expectedAmountCents;
    return Material(
      color: const Color(0xFFFEF3C7),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.qr_code_2_rounded, color: Color(0xFF92400E)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  checkout.stage == CheckoutStage.waiting
                      ? 'Cobro CoDi en curso${amount != null ? ' por ${formatCents(amount)}' : ''}'
                      : 'Preparando cobro CoDi…',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
              const Text(
                'Ver cobro',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF92400E),
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF92400E)),
            ],
          ),
        ),
      ),
    );
  }
}
