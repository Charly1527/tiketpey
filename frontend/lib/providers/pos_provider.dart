import 'package:flutter/foundation.dart';
import 'package:tikepay/core/utils/money.dart';
import 'package:tikepay/core/voice/voice_parser.dart';
import 'package:tikepay/models/cart_item.dart';
import 'package:tikepay/models/product.dart';
import 'package:tikepay/models/voice_parse_result.dart';
import 'package:tikepay/providers/catalog_provider.dart';
import 'package:tikepay/services/local_cache.dart';

class PosFeedback {
  final List<String> messages;
  final List<VoiceAction> unknownActions;
  final bool showTotal;

  const PosFeedback({
    required this.messages,
    required this.unknownActions,
    required this.showTotal,
  });
}

/// Point-of-sale cart state with local draft persistence and voice actions.
class PosProvider extends ChangeNotifier {
  final CatalogProvider catalog;
  final LocalCache cache;

  List<CartItem> _items = [];
  Map<int, int> _usage = {};
  String _search = '';
  String? _category;
  bool _draftLoaded = false;

  PosProvider({required this.catalog, required this.cache});

  List<CartItem> get items => List.unmodifiable(_items);
  int get totalCents => _items.fold(0, (sum, item) => sum + item.subtotalCents);
  int get totalItems => _items.fold(0, (sum, item) => sum + item.quantity);
  bool get isEmpty => _items.isEmpty;
  String get search => _search;
  String? get selectedCategory => _category;

  int quantityOf(Product product) {
    var quantity = 0;
    for (final item in _items) {
      if (item.productId == product.id && !item.customPrice) {
        quantity += item.quantity;
      }
    }
    return quantity;
  }

  List<Product> get filteredProducts {
    final needle = _search.trim().toLowerCase();
    final result = catalog.products.where((product) {
      if (!product.active) return false;
      if (_category != null && product.category != _category) return false;
      if (needle.isNotEmpty &&
          !product.name.toLowerCase().contains(needle) &&
          !product.category.toLowerCase().contains(needle)) {
        return false;
      }
      return true;
    }).toList();
    if (needle.isEmpty && _category == null) {
      result.sort((a, b) {
        final usageCompare = (_usage[b.id] ?? 0).compareTo(_usage[a.id] ?? 0);
        if (usageCompare != 0) return usageCompare;
        return a.name.compareTo(b.name);
      });
    } else {
      result.sort((a, b) => a.name.compareTo(b.name));
    }
    return result;
  }

  List<String> get categories => catalog.categories;

  /// Up to 4 frequent products (based on locally recorded usage, then catalog).
  List<Product> get frequentProducts {
    final products = catalog.products.where((p) => p.active).toList();
    if (products.isEmpty) return [];
    final used = products.where((p) => (_usage[p.id] ?? 0) > 0).toList()
      ..sort((a, b) => (_usage[b.id] ?? 0).compareTo(_usage[a.id] ?? 0));
    final result = <Product>[...used];
    for (final product in products) {
      if (result.length >= 4) break;
      if (!result.any((p) => p.id == product.id)) result.add(product);
    }
    return result.take(4).toList();
  }

  Future<void> restoreDraft() async {
    if (_draftLoaded) return;
    _draftLoaded = true;
    try {
      _items = await cache.loadDraft();
      _usage = await cache.loadUsage();
      if (_items.isNotEmpty) notifyListeners();
    } catch (_) {
      // Ignore corrupt cache.
    }
  }

  void setSearch(String value) {
    _search = value;
    notifyListeners();
  }

  void setCategory(String? category) {
    _category = category;
    notifyListeners();
  }

  void _persistDraft() {
    cache.saveDraft(_items).catchError((_) {});
  }

  void _persistUsage() {
    cache.saveUsage(_usage).catchError((_) {});
  }

  void _notifyAndPersist() {
    _persistDraft();
    notifyListeners();
  }

  static String _customKey(String concept, int priceCents) =>
      'f:${VoiceParser.normalize(concept)}:$priceCents';

  void addProduct(Product product, {int quantity = 1, int? unitPriceCents}) {
    if (quantity <= 0 || !product.active) return;
    final price = unitPriceCents ?? product.priceCents;
    final isCustom = price != product.priceCents;
    final key = isCustom
        ? _customKey(product.name, price)
        : 'p${product.id}';
    final index = _items.indexWhere((item) => item.key == key);
    if (index >= 0) {
      _items[index] = _items[index].copyWith(quantity: _items[index].quantity + quantity);
    } else {
      _items.add(
        CartItem(
          key: key,
          productId: product.id,
          concept: product.name,
          unitPriceCents: price,
          quantity: quantity,
          customPrice: isCustom,
        ),
      );
    }
    if (!isCustom) {
      _usage[product.id] = (_usage[product.id] ?? 0) + quantity;
      _persistUsage();
    }
    _notifyAndPersist();
  }

  void addFreeConcept(String concept, int unitPriceCents, {int quantity = 1}) {
    final clean = concept.trim();
    if (clean.isEmpty || unitPriceCents <= 0 || quantity <= 0) return;
    final key = _customKey(clean, unitPriceCents);
    final index = _items.indexWhere((item) => item.key == key);
    if (index >= 0) {
      _items[index] = _items[index].copyWith(quantity: _items[index].quantity + quantity);
    } else {
      _items.add(
        CartItem(
          key: key,
          productId: null,
          concept: clean,
          unitPriceCents: unitPriceCents,
          quantity: quantity,
          customPrice: true,
        ),
      );
    }
    _notifyAndPersist();
  }

  void increment(String key) {
    final index = _items.indexWhere((item) => item.key == key);
    if (index < 0) return;
    _items[index] = _items[index].copyWith(quantity: _items[index].quantity + 1);
    _notifyAndPersist();
  }

  void decrement(String key) {
    final index = _items.indexWhere((item) => item.key == key);
    if (index < 0) return;
    final newQuantity = _items[index].quantity - 1;
    if (newQuantity <= 0) {
      _items.removeAt(index);
    } else {
      _items[index] = _items[index].copyWith(quantity: newQuantity);
    }
    _notifyAndPersist();
  }

  void updateQuantity(String key, int quantity) {
    final index = _items.indexWhere((item) => item.key == key);
    if (index < 0) return;
    if (quantity <= 0) {
      _items.removeAt(index);
    } else {
      _items[index] = _items[index].copyWith(quantity: quantity);
    }
    _notifyAndPersist();
  }

  void removeItem(String key) {
    final before = _items.length;
    _items.removeWhere((item) => item.key == key);
    if (_items.length != before) _notifyAndPersist();
  }

  bool removeProduct(Product product, {int quantity = 1}) {
    final index = _items.indexWhere(
      (item) => item.productId == product.id && !item.customPrice,
    );
    if (index < 0) return false;
    final newQuantity = _items[index].quantity - quantity;
    if (newQuantity <= 0) {
      _items.removeAt(index);
    } else {
      _items[index] = _items[index].copyWith(quantity: newQuantity);
    }
    _notifyAndPersist();
    return true;
  }

  bool setProductQuantity(Product product, int quantity, {int? unitPriceCents}) {
    final price = unitPriceCents ?? product.priceCents;
    final isCustom = price != product.priceCents;
    final key = isCustom ? _customKey(product.name, price) : 'p${product.id}';
    final index = _items.indexWhere((item) => item.key == key);
    if (quantity <= 0) {
      if (index >= 0) _items.removeAt(index);
      _notifyAndPersist();
      return true;
    }
    if (index >= 0) {
      _items[index] = _items[index].copyWith(quantity: quantity);
    } else {
      _items.add(
        CartItem(
          key: key,
          productId: product.id,
          concept: product.name,
          unitPriceCents: price,
          quantity: quantity,
          customPrice: isCustom,
        ),
      );
    }
    if (!isCustom) {
      _usage[product.id] = (_usage[product.id] ?? 0) + quantity;
      _persistUsage();
    }
    _notifyAndPersist();
    return true;
  }

  PosFeedback applyVoiceResult(VoiceParseResult result) {
    final messages = <String>[];
    final unknown = <VoiceAction>[];
    var showTotal = false;

    for (final action in result.actions) {
      switch (action.type) {
        case VoiceActionType.add:
          if (action.product != null) {
            final product = action.product!;
            final explicit = action.explicitUnitPriceCents;
            addProduct(
              product,
              quantity: action.quantity,
              unitPriceCents: explicit != null && explicit > 0 ? explicit : null,
            );
            final price = explicit != null && explicit > 0 ? explicit : product.priceCents;
            messages.add(
              '${action.quantity} × ${product.name} (${formatCents(price)})',
            );
          } else if (action.freeConcept != null &&
              action.explicitUnitPriceCents != null) {
            addFreeConcept(
              action.freeConcept!,
              action.explicitUnitPriceCents!,
              quantity: action.quantity,
            );
            messages.add(
              '${action.quantity} × ${action.freeConcept} (${formatCents(action.explicitUnitPriceCents!)})',
            );
          }
          break;
        case VoiceActionType.remove:
          if (action.product != null) {
            final ok = removeProduct(action.product!, quantity: action.quantity);
            if (ok) {
              messages.add('Se quitó ${action.quantity} × ${action.product!.name}');
            } else {
              messages.add('${action.product!.name} no estaba en la nota');
            }
          }
          break;
        case VoiceActionType.setQuantity:
          if (action.product != null) {
            setProductQuantity(action.product!, action.quantity);
            messages.add('${action.product!.name}: cantidad ${action.quantity}');
          }
          break;
        case VoiceActionType.queryTotal:
          showTotal = true;
          messages.add('El total es ${formatCents(totalCents)}');
          break;
        case VoiceActionType.unknown:
          unknown.add(action);
          break;
      }
    }
    return PosFeedback(
      messages: messages,
      unknownActions: unknown,
      showTotal: showTotal || result.actions.any((a) => a.type == VoiceActionType.queryTotal),
    );
  }

  void clearCart() {
    _items = [];
    _persistDraft();
    notifyListeners();
  }

  void clear() {
    _items = [];
    _usage = {};
    _search = '';
    _category = null;
    _draftLoaded = false;
    notifyListeners();
  }
}
