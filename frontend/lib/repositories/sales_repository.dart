import 'package:tikepay/models/cart_item.dart';
import 'package:tikepay/models/dashboard.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';

class SalesRepository {
  final ApiClient api;
  final LocalCache cache;

  SalesRepository({required this.api, required this.cache});

  Future<Sale> createSale(List<CartItem> items) => api.createSale(items);

  Future<PaymentRecord> createPayment(int saleId, {String? idempotencyKey}) =>
      api.createPayment(saleId, idempotencyKey: idempotencyKey);

  Future<PaymentRecord> fetchPayment(int id) => api.fetchPayment(id);

  Future<PaymentRecord> cancelPayment(int id) => api.cancelPayment(id);

  Future<PaymentRecord> simulatePaid(int id) => api.simulatePaid(id);

  Future<Receipt> fetchReceipt(int saleId) => api.fetchReceipt(saleId);

  Future<({List<Sale> sales, bool fromCache})> fetchSales({
    String? status,
    String? dateFrom,
    String? dateTo,
    String? folio,
  }) async {
    final hasFilters = (status != null && status.isNotEmpty) ||
        (dateFrom != null && dateFrom.isNotEmpty) ||
        (dateTo != null && dateTo.isNotEmpty) ||
        (folio != null && folio.isNotEmpty);
    try {
      final sales = await api.fetchSales(
        status: status,
        dateFrom: dateFrom,
        dateTo: dateTo,
        folio: folio,
      );
      if (!hasFilters) await cache.saveSales(sales);
      return (sales: sales, fromCache: false);
    } on AppException catch (e) {
      if (e.statusCode == 0 && !hasFilters) {
        final cached = await cache.loadSales();
        if (cached.isNotEmpty) return (sales: cached, fromCache: true);
      }
      rethrow;
    }
  }

  Future<({DashboardData data, bool fromCache})> fetchDashboard({int days = 7}) async {
    try {
      final data = await api.fetchDashboardSummary(days: days);
      await cache.saveDashboard(data);
      return (data: data, fromCache: false);
    } on AppException catch (e) {
      if (e.statusCode == 0) {
        final cached = await cache.loadDashboard();
        if (cached != null) return (data: cached, fromCache: true);
      }
      rethrow;
    }
  }
}
