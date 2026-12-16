import 'package:flutter/foundation.dart';
import 'package:tikepay/models/product.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/repositories/catalog_repository.dart';

class CatalogProvider extends ChangeNotifier {
  final CatalogRepository repository;

  List<Product> _products = [];
  bool _loading = false;
  bool _loaded = false;
  bool _fromCache = false;
  String? _error;

  CatalogProvider({required this.repository});

  List<Product> get products => List.unmodifiable(_products);
  bool get loading => _loading;
  bool get loaded => _loaded;
  bool get fromCache => _fromCache;
  String? get error => _error;

  List<String> get categories {
    final set = <String>{};
    for (final product in _products) {
      if (product.category.trim().isNotEmpty) set.add(product.category);
    }
    final list = set.toList()..sort();
    return list;
  }

  Product? byId(int id) {
    for (final product in _products) {
      if (product.id == id) return product;
    }
    return null;
  }

  Future<void> load({bool silent = false}) async {
    if (_loading) return;
    _loading = true;
    if (!silent) notifyListeners();
    try {
      final result = await repository.fetchProducts();
      _products = result.products;
      _fromCache = result.fromCache;
      _error = null;
      _loaded = true;
    } on AppException catch (e) {
      _error = e.message;
      if (!_loaded) _products = [];
    } catch (_) {
      _error = 'No se pudieron cargar los productos.';
      if (!_loaded) _products = [];
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> createProduct({
    required String name,
    required String category,
    required int priceCents,
  }) async {
    await repository.createProduct(
      name: name,
      category: category,
      priceCents: priceCents,
    );
    await load(silent: true);
  }

  Future<void> updateProduct(
    int id, {
    String? name,
    String? category,
    int? priceCents,
    bool? active,
  }) async {
    await repository.updateProduct(
      id,
      name: name,
      category: category,
      priceCents: priceCents,
      active: active,
    );
    await load(silent: true);
  }

  Future<void> deleteProduct(int id) async {
    await repository.deleteProduct(id);
    await load(silent: true);
  }

  void clear() {
    _products = [];
    _loading = false;
    _loaded = false;
    _fromCache = false;
    _error = null;
    notifyListeners();
  }
}
