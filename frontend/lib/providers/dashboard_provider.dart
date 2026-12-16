import 'package:flutter/foundation.dart';
import 'package:tikepay/models/dashboard.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/repositories/sales_repository.dart';

class DashboardProvider extends ChangeNotifier {
  final SalesRepository repository;

  DashboardData _data = DashboardData.empty();
  bool _loading = false;
  bool _loaded = false;
  bool _fromCache = false;
  String? _error;

  DashboardProvider({required this.repository});

  DashboardData get data => _data;
  bool get loading => _loading;
  bool get loaded => _loaded;
  bool get fromCache => _fromCache;
  String? get error => _error;

  Future<void> load({int days = 7, bool silent = false}) async {
    if (_loading) return;
    _loading = true;
    if (!silent) notifyListeners();
    try {
      final result = await repository.fetchDashboard(days: days);
      _data = result.data;
      _fromCache = result.fromCache;
      _error = null;
      _loaded = true;
    } on AppException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'No se pudo cargar el dashboard.';
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void clear() {
    _data = DashboardData.empty();
    _loading = false;
    _loaded = false;
    _fromCache = false;
    _error = null;
    notifyListeners();
  }
}
