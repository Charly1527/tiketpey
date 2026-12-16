import 'package:flutter/foundation.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/repositories/sales_repository.dart';

class SalesProvider extends ChangeNotifier {
  final SalesRepository repository;

  List<Sale> _sales = [];
  bool _loading = false;
  bool _loaded = false;
  bool _fromCache = false;
  String? _error;

  String? _status;
  String? _dateFrom;
  String? _dateTo;
  String _folio = '';

  SalesProvider({required this.repository});

  List<Sale> get sales => List.unmodifiable(_sales);
  bool get loading => _loading;
  bool get loaded => _loaded;
  bool get fromCache => _fromCache;
  String? get error => _error;
  String? get status => _status;
  String? get dateFrom => _dateFrom;
  String? get dateTo => _dateTo;
  String get folio => _folio;
  bool get hasFilters =>
      (_status != null && _status!.isNotEmpty) ||
      _dateFrom != null ||
      _dateTo != null ||
      _folio.trim().isNotEmpty;

  Future<void> load({bool silent = false}) async {
    if (_loading) return;
    _loading = true;
    if (!silent) notifyListeners();
    try {
      final result = await repository.fetchSales(
        status: _status,
        dateFrom: _dateFrom,
        dateTo: _dateTo,
        folio: _folio.trim().isEmpty ? null : _folio.trim(),
      );
      _sales = result.sales;
      _fromCache = result.fromCache;
      _error = null;
      _loaded = true;
    } on AppException catch (e) {
      _error = e.message;
      if (!_loaded) _sales = [];
    } catch (_) {
      _error = 'No se pudo cargar el historial de ventas.';
      if (!_loaded) _sales = [];
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> applyFilters({
    String? status,
    bool updateStatus = false,
    String? dateFrom,
    String? dateTo,
    bool updateDates = false,
    String? folio,
  }) async {
    if (updateStatus) _status = status;
    if (updateDates) {
      _dateFrom = dateFrom;
      _dateTo = dateTo;
    }
    if (folio != null) _folio = folio;
    await load();
  }

  Future<void> clearFilters() async {
    _status = null;
    _dateFrom = null;
    _dateTo = null;
    _folio = '';
    await load();
  }

  Future<Receipt> fetchReceipt(int saleId) => repository.fetchReceipt(saleId);

  Future<PaymentRecord> refreshPayment(int paymentId) => repository.fetchPayment(paymentId);

  void clear() {
    _sales = [];
    _loading = false;
    _loaded = false;
    _fromCache = false;
    _error = null;
    _status = null;
    _dateFrom = null;
    _dateTo = null;
    _folio = '';
    notifyListeners();
  }
}
