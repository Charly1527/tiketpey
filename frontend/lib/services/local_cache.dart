import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tikepay/models/cart_item.dart';
import 'package:tikepay/models/dashboard.dart';
import 'package:tikepay/models/product.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/models/user.dart';

/// Local cache for offline product lookup, drafts and previously synced data.
/// Sensitive tokens are NEVER stored here (see TokenStore).
class LocalCache {
  static const _kBackendUrl = 'tikepay_backend_url';
  static const _kProducts = 'tikepay_cache_products';
  static const _kDraft = 'tikepay_cache_draft';
  static const _kUsage = 'tikepay_usage_counts';
  static const _kSessionMeta = 'tikepay_cache_session_meta';
  static const _kDashboard = 'tikepay_cache_dashboard';
  static const _kSales = 'tikepay_cache_sales';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<String?> loadBackendUrl() async {
    final prefs = await _prefs;
    return prefs.getString(_kBackendUrl);
  }

  Future<void> saveBackendUrl(String url) async {
    final prefs = await _prefs;
    await prefs.setString(_kBackendUrl, url);
  }

  Future<void> saveProducts(List<Product> products) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kProducts,
      jsonEncode(products.map((p) => p.toJson()).toList()),
    );
  }

  Future<List<Product>> loadProducts() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kProducts);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map>()
          .map((e) => Product.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDraft(List<CartItem> items) async {
    final prefs = await _prefs;
    if (items.isEmpty) {
      await prefs.remove(_kDraft);
      return;
    }
    await prefs.setString(
      _kDraft,
      jsonEncode(items.map((e) => e.toJson()).toList()),
    );
  }

  Future<List<CartItem>> loadDraft() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kDraft);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map>()
          .map((e) => CartItem.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<int, int>> loadUsage() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kUsage);
    if (raw == null) return {};
    try {
      final decoded = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return decoded.map((key, value) => MapEntry(int.tryParse(key) ?? 0, value as int));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveUsage(Map<int, int> usage) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kUsage,
      jsonEncode(usage.map((key, value) => MapEntry('$key', value))),
    );
  }

  Future<void> saveSessionMeta(AppUser user, Business business) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kSessionMeta,
      jsonEncode({'user': user.toJson(), 'business': business.toJson()}),
    );
  }

  Future<({AppUser user, Business business})?> loadSessionMeta() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kSessionMeta);
    if (raw == null) return null;
    try {
      final decoded = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return (
        user: AppUser.fromJson((decoded['user'] as Map).cast<String, dynamic>()),
        business: Business.fromJson((decoded['business'] as Map).cast<String, dynamic>()),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveDashboard(DashboardData data) async {
    final prefs = await _prefs;
    await prefs.setString(_kDashboard, jsonEncode(data.toJson()));
  }

  Future<DashboardData?> loadDashboard() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kDashboard);
    if (raw == null) return null;
    try {
      return DashboardData.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSales(List<Sale> sales) async {
    final prefs = await _prefs;
    await prefs.setString(
      _kSales,
      jsonEncode(sales.map((s) => s.toJson()).toList()),
    );
  }

  Future<List<Sale>> loadSales() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_kSales);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded
          .whereType<Map>()
          .map((e) => Sale.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> clearBusinessData() async {
    final prefs = await _prefs;
    for (final key in [_kProducts, _kDraft, _kUsage, _kSessionMeta, _kDashboard, _kSales]) {
      await prefs.remove(key);
    }
  }

  Future<void> clearDraft() async {
    final prefs = await _prefs;
    await prefs.remove(_kDraft);
  }
}
