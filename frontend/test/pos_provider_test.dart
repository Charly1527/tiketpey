import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tikepay/core/voice/voice_parser.dart';
import 'package:tikepay/models/product.dart';
import 'package:tikepay/models/voice_parse_result.dart';
import 'package:tikepay/providers/catalog_provider.dart';
import 'package:tikepay/providers/pos_provider.dart';
import 'package:tikepay/repositories/catalog_repository.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';

const _catalogJson = [
  {'id': 1, 'business_id': 1, 'name': 'Café', 'category': 'Bebidas', 'price_cents': 2500, 'active': true},
  {'id': 2, 'business_id': 1, 'name': 'Concha', 'category': 'Panadería', 'price_cents': 1500, 'active': true},
  {'id': 3, 'business_id': 1, 'name': 'Agua', 'category': 'Bebidas', 'price_cents': 2000, 'active': true},
  {'id': 4, 'business_id': 1, 'name': 'Taco', 'category': 'Comida', 'price_cents': 1800, 'active': true},
  {'id': 5, 'business_id': 1, 'name': 'Torta', 'category': 'Comida', 'price_cents': 4500, 'active': true},
  {'id': 6, 'business_id': 1, 'name': 'Refresco', 'category': 'Bebidas', 'price_cents': 2500, 'active': true},
  {'id': 7, 'business_id': 1, 'name': 'Flauta', 'category': 'Comida', 'price_cents': 2000, 'active': true},
  {'id': 8, 'business_id': 1, 'name': 'Quesadilla', 'category': 'Comida', 'price_cents': 3000, 'active': true},
  {'id': 9, 'business_id': 1, 'name': 'Hamburguesa', 'category': 'Comida', 'price_cents': 6500, 'active': true},
];

Future<(PosProvider, CatalogProvider, LocalCache)> buildPos() async {
  SharedPreferences.setMockInitialValues({});
  final cache = LocalCache();
  final httpClient = MockClient((request) async {
    return http.Response(jsonEncode(_catalogJson), 200, headers: {'content-type': 'application/json; charset=utf-8'});
  });
  final api = ApiClient(baseUrl: 'http://test', httpClient: httpClient);
  final catalog = CatalogProvider(repository: CatalogRepository(api: api, cache: cache));
  await catalog.load();
  final pos = PosProvider(catalog: catalog, cache: cache);
  await pos.restoreDraft();
  return (pos, catalog, cache);
}

void main() {
  test('adds products, merges quantities and calculates integer cents', () async {
    final (pos, catalog, _) = await buildPos();
    final cafe = catalog.products.firstWhere((p) => p.name == 'Café');
    final concha = catalog.products.firstWhere((p) => p.name == 'Concha');
    pos.addProduct(cafe);
    pos.addProduct(cafe, quantity: 2);
    pos.addProduct(concha, quantity: 3);
    expect(pos.items.length, 2);
    expect(pos.items.first.quantity, 3);
    expect(pos.totalItems, 6);
    expect(pos.totalCents, 3 * 2500 + 3 * 1500);
    expect(pos.quantityOf(cafe), 3);
  });

  test('increment, decrement and remove update the note', () async {
    final (pos, catalog, _) = await buildPos();
    final taco = catalog.products.firstWhere((p) => p.name == 'Taco');
    pos.addProduct(taco, quantity: 2);
    final key = pos.items.single.key;
    pos.increment(key);
    expect(pos.totalCents, 3 * 1800);
    pos.decrement(key);
    expect(pos.totalCents, 2 * 1800);
    pos.decrement(key);
    expect(pos.totalCents, 1800);
    pos.decrement(key);
    expect(pos.isEmpty, isTrue);
  });

  test('free concept with custom price is separate and can be removed', () async {
    final (pos, catalog, _) = await buildPos();
    final cafe = catalog.products.firstWhere((p) => p.name == 'Café');
    pos.addProduct(cafe);
    pos.addProduct(cafe, unitPriceCents: 3000);
    pos.addFreeConcept('Propina', 500, quantity: 2);
    expect(pos.items.length, 3);
    expect(pos.totalCents, 2500 + 3000 + 1000);
    expect(pos.items[1].customPrice, isTrue);
    expect(pos.items[1].toSaleItemJson(), {
      'concept': 'Café',
      'quantity': 1,
      'unit_price_cents': 3000,
    });
    expect(pos.items[0].toSaleItemJson(), {'product_id': 1, 'quantity': 1});
    expect(pos.items[2].toSaleItemJson(), {
      'concept': 'Propina',
      'quantity': 2,
      'unit_price_cents': 500,
    });
  });

  test('draft is persisted locally and restored', () async {
    final (pos, catalog, cache) = await buildPos();
    final agua = catalog.products.firstWhere((p) => p.name == 'Agua');
    pos.addProduct(agua, quantity: 2);
    pos.addFreeConcept('Servicio', 300);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final restored = PosProvider(catalog: catalog, cache: cache);
    await restored.restoreDraft();
    expect(restored.items.length, 2);
    expect(restored.totalCents, 2 * 2000 + 300);
  });

  test('voice flagship phrase builds the expected note total', () async {
    final (pos, catalog, _) = await buildPos();
    final result = VoiceParser(products: catalog.products)
        .parse('Dos cafés, tres conchas y un agua');
    final feedback = pos.applyVoiceResult(result);
    expect(feedback.unknownActions, isEmpty);
    expect(pos.totalCents, 11500);
    expect(pos.totalItems, 6);
    expect(feedback.messages.length, 3);
  });

  test('voice remove and set quantity actions mutate the note', () async {
    final (pos, catalog, _) = await buildPos();
    final parser = VoiceParser(products: catalog.products);
    pos.applyVoiceResult(parser.parse('Dos cafés, tres conchas y un agua'));
    pos.applyVoiceResult(parser.parse('Quita una torta')); // not in note
    expect(pos.totalCents, 11500);
    pos.applyVoiceResult(parser.parse('Quita dos cafés'));
    expect(pos.totalCents, 6500);
    pos.applyVoiceResult(parser.parse('Cambia la cantidad de conchas a cinco'));
    expect(pos.totalCents, 5 * 1500 + 2000);
  });

  test('voice query total reports total and unknown returns unknown actions', () async {
    final (pos, catalog, _) = await buildPos();
    final parser = VoiceParser(products: catalog.products);
    pos.applyVoiceResult(parser.parse('Un café'));
    final query = pos.applyVoiceResult(parser.parse('¿Cuánto es el total?'));
    expect(query.showTotal, isTrue);
    expect(query.messages.single, contains('\$25.00'));

    final unknownResult = parser.parse('Dos pizzas');
    final feedback = pos.applyVoiceResult(unknownResult);
    expect(feedback.unknownActions.length, 1);
    expect(pos.totalCents, 2500);
  });

  test('voice explicit price creates custom-priced product line', () async {
    final (pos, catalog, _) = await buildPos();
    final parser = VoiceParser(products: catalog.products);
    pos.applyVoiceResult(parser.parse('Agrega una flauta de veinte pesos'));
    expect(pos.totalCents, 2000);
    expect(pos.items.single.productId, 7);
    expect(pos.items.single.customPrice, isFalse); // equals catalog price
  });

  test('search and category filters narrow the catalog', () async {
    final (pos, catalog, _) = await buildPos();
    pos.setCategory('Bebidas');
    expect(pos.filteredProducts.every((p) => p.category == 'Bebidas'), isTrue);
    pos.setSearch('agua');
    expect(pos.filteredProducts.map((p) => p.name).toList(), ['Agua']);
    pos.setCategory(null);
    pos.setSearch('');
    expect(pos.filteredProducts.length, 9);
    expect(catalog.categories, contains('Comida'));
  });

  test('clear resets pos state', () async {
    final (pos, catalog, _) = await buildPos();
    final cafe = catalog.products.firstWhere((p) => p.name == 'Café');
    pos.addProduct(cafe);
    pos.setSearch('caf');
    pos.clear();
    expect(pos.isEmpty, isTrue);
    expect(pos.search, isEmpty);
    expect(pos.totalCents, 0);
  });

  test('unknown product quantity is preserved in action', () {
    final result = VoiceParser(products: const <Product>[]).parse('Dos pasteles');
    expect(result.actions.single.type, VoiceActionType.unknown);
    expect(result.actions.single.quantity, 2);
  });
}
