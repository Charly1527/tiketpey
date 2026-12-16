import 'package:tikepay/models/product.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';

class CatalogResult {
  final List<Product> products;
  final bool fromCache;
  const CatalogResult({required this.products, required this.fromCache});
}

class CatalogRepository {
  final ApiClient api;
  final LocalCache cache;

  CatalogRepository({required this.api, required this.cache});

  Future<CatalogResult> fetchProducts() async {
    try {
      final products = await api.fetchProducts();
      await cache.saveProducts(products);
      return CatalogResult(products: products, fromCache: false);
    } on AppException catch (e) {
      if (e.statusCode == 0) {
        final cached = await cache.loadProducts();
        if (cached.isNotEmpty) {
          return CatalogResult(products: cached, fromCache: true);
        }
      }
      rethrow;
    }
  }

  Future<Product> createProduct({
    required String name,
    required String category,
    required int priceCents,
  }) async {
    final product = await api.createProduct(
      name: name,
      category: category,
      priceCents: priceCents,
    );
    await _refreshCache();
    return product;
  }

  Future<Product> updateProduct(
    int id, {
    String? name,
    String? category,
    int? priceCents,
    bool? active,
  }) async {
    final product = await api.updateProduct(
      id,
      name: name,
      category: category,
      priceCents: priceCents,
      active: active,
    );
    await _refreshCache();
    return product;
  }

  Future<void> deleteProduct(int id) async {
    await api.deleteProduct(id);
    await _refreshCache();
  }

  Future<void> _refreshCache() async {
    try {
      final fresh = await api.fetchProducts();
      await cache.saveProducts(fresh);
    } catch (_) {
      // Cache refresh is best-effort.
    }
  }
}
