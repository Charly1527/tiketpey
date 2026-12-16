import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/core/utils/money.dart';
import 'package:tikepay/core/utils/receipt_actions.dart';
import 'package:tikepay/models/dashboard.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/providers/dashboard_provider.dart';
import 'package:tikepay/providers/sales_provider.dart';
import 'package:tikepay/widgets/empty_state.dart';
import 'package:tikepay/widgets/metric_card.dart';
import 'package:tikepay/widgets/sales_evolution_chart.dart';
import 'package:tikepay/widgets/status_badge.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  final TextEditingController _folioController = TextEditingController();

  static const _statusFilters = <(String?, String)>[
    (null, 'Todas'),
    ('paid', 'Pagadas'),
    ('pending', 'Pendientes'),
    ('expired', 'Expiradas'),
    ('review', 'Revisión'),
    ('cancelled', 'Canceladas'),
  ];

  @override
  void dispose() {
    _folioController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final dashboard = context.read<DashboardProvider>();
    final sales = context.read<SalesProvider>();
    await Future.wait([dashboard.load(silent: true), sales.load(silent: true)]);
  }

  Future<void> _pickDateRange() async {
    final sales = context.read<SalesProvider>();
    final now = DateTime.now();
    DateTime? initialStart;
    DateTime? initialEnd;
    try {
      if (sales.dateFrom != null) initialStart = DateTime.parse(sales.dateFrom!);
      if (sales.dateTo != null) initialEnd = DateTime.parse(sales.dateTo!);
    } catch (_) {}
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: initialStart != null && initialEnd != null
          ? DateTimeRange(start: initialStart, end: initialEnd)
          : null,
      helpText: 'Filtrar ventas por fecha',
      saveText: 'Aplicar',
    );
    if (range == null) return;
    await sales.applyFilters(
      dateFrom: formatYmd(range.start),
      dateTo: formatYmd(range.end),
      updateDates: true,
    );
  }

  Future<void> _clearFilters() async {
    _folioController.clear();
    await context.read<SalesProvider>().clearFilters();
  }

  void _showDetail(Sale sale) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _SaleDetailSheet(sale: sale),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = context.watch<DashboardProvider>();
    final sales = context.watch<SalesProvider>();
    return Scaffold(
      backgroundColor: TikeColors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: TikeColors.emerald,
          onRefresh: _refresh,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Ventas',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: TikeColors.navy,
                          ),
                        ),
                        Text(
                          'Resumen del día e historial de tu negocio.',
                          style: TextStyle(fontSize: 12, color: TikeColors.slate),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Actualizar',
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (dashboard.fromCache || sales.fromCache) _cachedBanner(),
              if (dashboard.error != null && !dashboard.loaded) _errorBanner(dashboard.error!, _refresh),
              if (dashboard.loading && !dashboard.loaded)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                _buildDashboard(dashboard.data),
              const SizedBox(height: 22),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Historial de ventas',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: TikeColors.navy,
                      ),
                    ),
                  ),
                  if (sales.hasFilters)
                    TextButton(
                      onPressed: _clearFilters,
                      child: const Text('Limpiar filtros', style: TextStyle(fontSize: 12)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _folioController,
                textInputAction: TextInputAction.search,
                onSubmitted: (value) => sales.applyFilters(folio: value.trim()),
                decoration: InputDecoration(
                  hintText: 'Buscar por folio…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded),
                    onPressed: () => sales.applyFilters(folio: _folioController.text.trim()),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final entry in _statusFilters)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(entry.$2),
                          selected: sales.status == entry.$1,
                          showCheckmark: false,
                          selectedColor: const Color(0xFFD1FAE5),
                          backgroundColor: Colors.white,
                          side: const BorderSide(color: TikeColors.border),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: sales.status == entry.$1
                                ? TikeColors.darkEmerald
                                : TikeColors.navy,
                          ),
                          onSelected: (_) =>
                              sales.applyFilters(status: entry.$1, updateStatus: true),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(42)),
                      onPressed: _pickDateRange,
                      icon: const Icon(Icons.date_range_outlined, size: 18),
                      label: Text(
                        sales.dateFrom != null && sales.dateTo != null
                            ? '${sales.dateFrom}  →  ${sales.dateTo}'
                            : 'Filtrar por fechas',
                        style: const TextStyle(fontSize: 12),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (sales.loading && !sales.loaded)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 30),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (sales.error != null && sales.sales.isEmpty)
                _errorBanner(sales.error!, () => sales.load())
              else if (sales.sales.isEmpty && sales.loaded)
                Card(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: sales.hasFilters ? 'Sin ventas con estos filtros' : 'Aún no hay ventas',
                    message: sales.hasFilters
                        ? 'Prueba con otro estado, fecha o folio.'
                        : 'Cuando cobres tu primera venta con CoDi aparecerá aquí.',
                  ),
                )
              else
                for (final sale in sales.sales) ...[
                  _SaleCard(sale: sale, onTap: () => _showDetail(sale)),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _cachedBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: Color(0xFF92400E)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Sin conexión: mostrando datos guardados en caché.',
              style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorBanner(String message, VoidCallback onRetry) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: TikeColors.danger, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: TikeColors.danger),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Reintentar')),
        ],
      ),
    );
  }

  Widget _buildDashboard(DashboardData data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [TikeColors.navy, Color(0xFF1E293B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.trending_up_rounded, color: TikeColors.emerald, size: 20),
                  const SizedBox(width: 8),
                  const Text(
                    'Ingresos confirmados hoy',
                    style: TextStyle(fontSize: 13, color: Color(0xFFCBD5E1), fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  if (data.date.isNotEmpty)
                    Text(
                      data.date,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                formatCents(data.confirmedRevenueCents),
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Solo ventas con pago confirmado. Pendientes y canceladas no se cuentan.',
                style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: MetricCard(
                title: 'Ventas',
                value: '${data.salesCount}',
                icon: Icons.receipt_long_rounded,
                subtitle: 'Confirmadas hoy',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MetricCard(
                title: 'Ticket promedio',
                value: formatCents(data.avgTicketCents),
                icon: Icons.analytics_outlined,
                accent: TikeColors.navy,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: MetricCard(
                title: 'CoDi confirmados',
                value: '${data.codiConfirmedCount}',
                icon: Icons.qr_code_2_rounded,
                accent: TikeColors.darkEmerald,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: MetricCard(
                title: 'Cobros pendientes',
                value: '${data.pendingPaymentsCount}',
                icon: Icons.hourglass_bottom_rounded,
                accent: TikeColors.warning,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Evolución de ventas',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: TikeColors.navy),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Ingresos confirmados de los últimos días',
                  style: TextStyle(fontSize: 11, color: TikeColors.slate),
                ),
                const SizedBox(height: 14),
                SalesEvolutionChart(points: data.salesEvolution),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Productos más vendidos hoy',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: TikeColors.navy),
                ),
                const SizedBox(height: 10),
                if (data.topProducts.isEmpty)
                  const Text(
                    'Aún no hay productos vendidos con pago confirmado hoy.',
                    style: TextStyle(fontSize: 12, color: TikeColors.slate),
                  )
                else
                  for (var i = 0; i < data.topProducts.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: TikeColors.slate,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              data.topProducts[i].name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            'x${data.topProducts[i].quantity}',
                            style: const TextStyle(fontSize: 12, color: TikeColors.slate),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 76,
                            child: Text(
                              formatCents(data.topProducts[i].revenueCents),
                              textAlign: TextAlign.right,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SaleCard extends StatelessWidget {
  final Sale sale;
  final VoidCallback onTap;

  const _SaleCard({required this.sale, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final itemCount = sale.items.fold<int>(0, (sum, item) => sum + item.quantity);
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  sale.paymentMethod == 'codi'
                      ? Icons.qr_code_2_rounded
                      : Icons.receipt_long_rounded,
                  size: 20,
                  color: TikeColors.navy,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sale.folio,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: TikeColors.navy,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatEpochDateTime(sale.createdAt)} · $itemCount art.',
                      style: const TextStyle(fontSize: 11, color: TikeColors.slate),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatCents(sale.totalCents),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: TikeColors.navy,
                    ),
                  ),
                  const SizedBox(height: 4),
                  StatusBadge(status: sale.status),
                ],
              ),
              const SizedBox(width: 4),
              const Icon(Icons.chevron_right_rounded, color: TikeColors.slate, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaleDetailSheet extends StatefulWidget {
  final Sale sale;
  const _SaleDetailSheet({required this.sale});

  @override
  State<_SaleDetailSheet> createState() => _SaleDetailSheetState();
}

class _SaleDetailSheetState extends State<_SaleDetailSheet> {
  bool _sharing = false;
  bool _refreshing = false;
  String? _error;

  Future<void> _share() async {
    setState(() {
      _sharing = true;
      _error = null;
    });
    try {
      final receipt = await context.read<SalesProvider>().fetchReceipt(widget.sale.id);
      if (!mounted) return;
      await shareReceipt(context, receipt);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo generar el comprobante.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  Future<void> _refreshStatus() async {
    final sale = widget.sale;
    final payment = sale.payment;
    if (payment == null) return;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    final salesProvider = context.read<SalesProvider>();
    final dashboardProvider = context.read<DashboardProvider>();
    try {
      await salesProvider.refreshPayment(payment.id);
      if (!mounted) return;
      unawaited(salesProvider.load(silent: true));
      unawaited(dashboardProvider.load(silent: true));
      Navigator.of(context).pop();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo consultar el cobro.');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sale = widget.sale;
    final payment = sale.payment;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    sale.folio,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: TikeColors.navy,
                    ),
                  ),
                ),
                StatusBadge(status: sale.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              formatEpochDateTime(sale.createdAt),
              style: const TextStyle(fontSize: 12, color: TikeColors.slate),
            ),
            const SizedBox(height: 14),
            for (final item in sale.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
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
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: TikeColors.slate),
                ),
                const Spacer(),
                Text(
                  formatCents(sale.totalCents),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: TikeColors.navy),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    _detailRow(
                      'Método de pago',
                      sale.paymentMethod == 'codi' ? 'CoDi' : 'Pendiente',
                    ),
                    if (sale.confirmedAt != null)
                      _detailRow('Confirmado', formatEpochDateTime(sale.confirmedAt!)),
                    if (payment != null) ...[
                      _detailRow('Cobro', StatusBadge.labelFor(payment.status)),
                      _detailRow('Referencia', payment.reference),
                      if (payment.providerTransactionId != null)
                        _detailRow('Transacción', payment.providerTransactionId!),
                      if (payment.providerMode == 'mock')
                        _detailRow('Proveedor', 'Simulado (modo demo)'),
                    ],
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12, color: TikeColors.danger),
              ),
            ],
            const SizedBox(height: 14),
            if (payment != null && payment.status == 'pending') ...[
              OutlinedButton.icon(
                onPressed: _refreshing ? null : _refreshStatus,
                icon: _refreshing
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync_rounded),
                label: const Text('Consultar estado del cobro'),
              ),
              const SizedBox(height: 10),
            ],
            if (sale.status == 'paid')
              ElevatedButton.icon(
                onPressed: _sharing ? null : _share,
                icon: _sharing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.share_rounded),
                label: const Text('Compartir comprobante'),
              )
            else
              const Text(
                'El comprobante compartible está disponible cuando la venta tiene pago confirmado.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: TikeColors.slate),
              ),
            const SizedBox(height: 12),
            const Text(
              'Comprobante interno TikePay. No es una factura fiscal (CFDI).',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: TikeColors.slate, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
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
}
