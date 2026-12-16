import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/core/utils/money.dart';
import 'package:tikepay/core/utils/receipt_actions.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/providers/checkout_provider.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  int _remainingSeconds(PaymentRecord payment) {
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remaining = payment.expiresAt - now;
    return remaining < 0 ? 0 : remaining;
  }

  String _formatCountdown(int seconds) {
    final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
    final secs = (seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$secs';
  }

  void _goBack(CheckoutProvider checkout, {bool reset = false}) {
    if (reset) checkout.reset();
    Navigator.of(context).maybePop();
  }

  Future<void> _confirmCancel(CheckoutProvider checkout) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Cancelar cobro?'),
        content: const Text(
          'El cobro se marcará como cancelado en TikePay. El QR podría seguir siendo pagadero hasta su expiración; si llega un pago, quedará en revisión.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Seguir cobrando'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: TikeColors.danger,
              minimumSize: const Size(120, 44),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancelar cobro'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await checkout.cancelCheckout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final checkout = context.watch<CheckoutProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cobro CoDi', style: TextStyle(fontWeight: FontWeight.w800)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Center(child: _buildStage(checkout)),
          ),
        ),
      ),
    );
  }

  Widget _buildStage(CheckoutProvider checkout) {
    switch (checkout.stage) {
      case CheckoutStage.idle:
        return _messageView(
          icon: Icons.qr_code_2_rounded,
          color: TikeColors.slate,
          title: 'No hay un cobro activo',
          message: 'Regresa al punto de venta para iniciar un cobro CoDi.',
          actions: [
            ElevatedButton(
              onPressed: () => _goBack(checkout),
              child: const Text('Volver al punto de venta'),
            ),
          ],
        );
      case CheckoutStage.creatingSale:
        return _loadingView('Registrando la venta…', 'Validando productos y total en el servidor.');
      case CheckoutStage.creatingPayment:
        return _loadingView(
          'Generando QR CoDi…',
          'Solicitando el código QR a Pey de forma segura desde el backend.',
        );
      case CheckoutStage.waiting:
        return _buildWaiting(checkout);
      case CheckoutStage.paid:
        return _buildPaid(checkout);
      case CheckoutStage.expired:
        return _messageView(
          icon: Icons.timer_off_outlined,
          color: TikeColors.warning,
          title: 'Cobro expirado',
          message: 'El QR CoDi venció sin un pago confirmado. Puedes generar un nuevo QR para la misma venta.',
          actions: [
            ElevatedButton.icon(
              onPressed: checkout.isActive ? null : () => checkout.retry(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Generar nuevo QR'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _goBack(checkout, reset: true),
              child: const Text('Volver al punto de venta'),
            ),
          ],
        );
      case CheckoutStage.review:
        return _messageView(
          icon: Icons.rule_folder_outlined,
          color: const Color(0xFFB45309),
          title: 'Pago en revisión',
          message:
              'Detectamos una discrepancia en el cobro (importe distinto, pago tardío o pago duplicado). La venta no se cuenta como ingreso confirmado hasta conciliarla.',
          extra: _paymentReferenceCard(checkout),
          actions: [
            OutlinedButton(
              onPressed: () => _goBack(checkout, reset: true),
              child: const Text('Volver al punto de venta'),
            ),
          ],
        );
      case CheckoutStage.cancelled:
        return _messageView(
          icon: Icons.cancel_outlined,
          color: TikeColors.slate,
          title: 'Cobro cancelado',
          message:
              'El cobro se canceló en TikePay. Recuerda que el QR podría seguir siendo pagadero hasta expirar; un pago posterior quedaría en revisión.',
          actions: [
            ElevatedButton(
              onPressed: () => _goBack(checkout, reset: true),
              child: const Text('Volver al punto de venta'),
            ),
          ],
        );
      case CheckoutStage.failed:
        return _messageView(
          icon: Icons.error_outline_rounded,
          color: TikeColors.danger,
          title: 'No se pudo completar el cobro',
          message: checkout.error ?? 'Ocurrió un error al generar el cobro.',
          actions: [
            ElevatedButton.icon(
              onPressed: () => checkout.retry(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Reintentar'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _goBack(checkout, reset: true),
              child: const Text('Volver al punto de venta'),
            ),
          ],
        );
    }
  }

  Widget _loadingView(String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: [
          const SizedBox(
            width: 54,
            height: 54,
            child: CircularProgressIndicator(strokeWidth: 4),
          ),
          const SizedBox(height: 22),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: TikeColors.navy),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: TikeColors.slate, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _messageView({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    Widget? extra,
    required List<Widget> actions,
  }) {
    return Column(
      children: [
        const SizedBox(height: 18),
        Container(
          width: 84,
          height: 84,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: color, size: 44),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: TikeColors.navy),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, color: TikeColors.slate, height: 1.45),
        ),
        if (extra != null) ...[const SizedBox(height: 16), extra],
        const SizedBox(height: 22),
        ...actions,
      ],
    );
  }

  Widget _paymentReferenceCard(CheckoutProvider checkout) {
    final payment = checkout.payment;
    if (payment == null) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            _infoRow('Importe', formatCents(payment.expectedAmountCents)),
            _infoRow('Referencia', payment.reference),
            if (checkout.sale != null) _infoRow('Folio', checkout.sale!.folio),
            if (payment.providerTransactionId != null)
              _infoRow('Transacción', payment.providerTransactionId!),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: TikeColors.slate)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: TikeColors.navy),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaiting(CheckoutProvider checkout) {
    final payment = checkout.payment;
    if (payment == null || payment.qrString == null) {
      return _loadingView('Preparando cobro…', 'Esperando los datos del QR CoDi.');
    }
    final remaining = _remainingSeconds(payment);
    final expiresSoon = remaining <= 60;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        const Text(
          'Total a cobrar',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: TikeColors.slate, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 2),
        Text(
          formatCents(payment.expectedAmountCents),
          key: const Key('payment_total'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800, color: TikeColors.navy),
        ),
        if (checkout.sale != null) ...[
          const SizedBox(height: 2),
          Text(
            'Folio ${checkout.sale!.folio}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: TikeColors.slate),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Container(
                  key: const Key('payment_qr'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: TikeColors.border),
                  ),
                  child: QrImageView(
                    data: payment.qrString!,
                    version: QrVersions.auto,
                    size: 220,
                    backgroundColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Referencia: ',
                      style: TextStyle(fontSize: 13, color: TikeColors.slate),
                    ),
                    Text(
                      payment.reference,
                      key: const Key('payment_reference'),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: TikeColors.navy,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: (expiresSoon ? TikeColors.warning : TikeColors.emerald)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.timer_outlined,
                        size: 16,
                        color: expiresSoon ? const Color(0xFFB45309) : TikeColors.darkEmerald,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        remaining == 0
                            ? 'Vigencia agotada'
                            : 'Vigencia ${_formatCountdown(remaining)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: expiresSoon ? const Color(0xFFB45309) : TikeColors.darkEmerald,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Esperando pago…',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: TikeColors.navy),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Verificamos el pago automáticamente cada 5 segundos.',
                        style: TextStyle(fontSize: 12, color: TikeColors.slate),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (payment.isMock) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.science_outlined, size: 18, color: Color(0xFF92400E)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Modo demostración (PEY_MOCK): este QR es simulado y no representa un cobro real de Pey.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF92400E), height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            key: const Key('simulate_payment'),
            onPressed: checkout.simulating ? null : () => checkout.simulatePayment(),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: TikeColors.navy,
            ),
            icon: checkout.simulating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: TikeColors.navy),
                  )
                : const Icon(Icons.science_rounded),
            label: Text(checkout.simulating ? 'Simulando pago…' : 'Simular pago (demo)'),
          ),
        ],
        if (checkout.transientError != null) ...[
          const SizedBox(height: 10),
          Text(
            checkout.transientError!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: Color(0xFFB45309)),
          ),
        ],
        if (checkout.error != null) ...[
          const SizedBox(height: 10),
          Text(
            checkout.error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: TikeColors.danger),
          ),
        ],
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Instrucciones para el cliente',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: TikeColors.navy),
                ),
                const SizedBox(height: 10),
                _instructionRow('1', 'Abre su aplicación bancaria compatible con CoDi.'),
                _instructionRow('2', 'Escanea este código QR o usa la referencia.'),
                _instructionRow('3', 'Confirma el pago por el importe exacto.'),
                const SizedBox(height: 4),
                const Text(
                  'No cierres esta pantalla hasta ver el pago confirmado.',
                  style: TextStyle(fontSize: 11, color: TikeColors.slate),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          key: const Key('cancel_payment'),
          onPressed: checkout.cancelling ? null : () => _confirmCancel(checkout),
          icon: checkout.cancelling
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.close_rounded),
          label: const Text('Cancelar cobro'),
        ),
      ],
    );
  }

  Widget _instructionRow(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFD1FAE5),
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: TikeColors.darkEmerald,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: TikeColors.navy, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaid(CheckoutProvider checkout) {
    final payment = checkout.payment;
    final receipt = checkout.receipt;
    final sale = checkout.sale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Center(
          child: Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: TikeColors.emerald.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: TikeColors.darkEmerald,
              size: 64,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          '¡Pago confirmado!',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: TikeColors.navy),
        ),
        const SizedBox(height: 4),
        Text(
          payment != null ? formatCents(payment.expectedAmountCents) : '',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, color: TikeColors.darkEmerald),
        ),
        const SizedBox(height: 6),
        Text(
          'Pago CoDi verificado con evidencia válida del proveedor.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: TikeColors.slate),
        ),
        const SizedBox(height: 18),
        if (receipt != null) _buildReceiptCard(receipt),
        if (receipt == null) ...[
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 12),
                  Text('Generando comprobante…', style: TextStyle(fontSize: 13)),
                ],
              ),
            ),
          ),
        ],
        if (sale != null && receipt == null) ...[
          const SizedBox(height: 8),
          Text(
            'Folio ${sale.folio}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: TikeColors.slate),
          ),
        ],
        const SizedBox(height: 16),
        if (receipt != null)
          ElevatedButton.icon(
            key: const Key('share_receipt'),
            onPressed: () => shareReceipt(context, receipt),
            icon: const Icon(Icons.share_rounded),
            label: const Text('Compartir comprobante'),
          ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          key: const Key('new_sale'),
          onPressed: () {
            checkout.reset();
            Navigator.of(context).maybePop();
          },
          icon: const Icon(Icons.add_rounded),
          label: const Text('Nueva venta'),
        ),
      ],
    );
  }

  Widget _buildReceiptCard(Receipt receipt) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long_rounded, size: 18, color: TikeColors.navy),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Comprobante · ${receipt.folio}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: TikeColors.navy),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (final item in receipt.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${item.quantity} × ${item.concept}',
                        style: const TextStyle(fontSize: 13, color: TikeColors.navy),
                      ),
                    ),
                    Text(
                      formatCents(item.subtotalCents),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(height: 1),
            ),
            Row(
              children: [
                const Text(
                  'Total',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: TikeColors.slate),
                ),
                const Spacer(),
                Text(
                  formatCents(receipt.totalCents),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: TikeColors.navy),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (receipt.reference != null)
              Text(
                'Referencia: ${receipt.reference}',
                style: const TextStyle(fontSize: 12, color: TikeColors.slate),
              ),
            const SizedBox(height: 6),
            Text(
              receipt.disclaimer,
              style: const TextStyle(fontSize: 11, color: TikeColors.slate, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    );
  }
}
