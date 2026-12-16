import 'package:flutter_test/flutter_test.dart';
import 'package:tikepay/core/voice/voice_parser.dart';
import 'package:tikepay/models/product.dart';
import 'package:tikepay/models/voice_parse_result.dart';

List<Product> catalog() => const [
      Product(id: 1, businessId: 1, name: 'Café', category: 'Bebidas', priceCents: 2500),
      Product(id: 2, businessId: 1, name: 'Concha', category: 'Panadería', priceCents: 1500),
      Product(id: 3, businessId: 1, name: 'Agua', category: 'Bebidas', priceCents: 2000),
      Product(id: 4, businessId: 1, name: 'Taco', category: 'Comida', priceCents: 1800),
      Product(id: 5, businessId: 1, name: 'Torta', category: 'Comida', priceCents: 4500),
      Product(id: 6, businessId: 1, name: 'Refresco', category: 'Bebidas', priceCents: 2500),
      Product(id: 7, businessId: 1, name: 'Flauta', category: 'Comida', priceCents: 2000),
      Product(id: 8, businessId: 1, name: 'Quesadilla', category: 'Comida', priceCents: 3000),
      Product(id: 9, businessId: 1, name: 'Hamburguesa', category: 'Comida', priceCents: 6500),
    ];

VoiceParseResult parse(String text, {List<Product>? products}) {
  return VoiceParser(products: products ?? catalog()).parse(text);
}

void main() {
  test('normalizes accents, case and punctuation', () {
    expect(VoiceParser.normalize('¿Cuánto es el TOTAL?'), 'cuanto es el total');
    expect(VoiceParser.normalize('Café, Concha y Agua.'), 'cafe , concha y agua');
    expect(VoiceParser.tokenize('Dos cafés y tres conchas'), ['dos', 'cafes', 'y', 'tres', 'conchas']);
  });

  test('parses the flagship phrase: dos cafés, tres conchas y un agua', () {
    final result = parse('Dos cafés, tres conchas y un agua.');
    expect(result.warnings, isEmpty);
    expect(result.actions.length, 3);
    expect(result.actions[0].type, VoiceActionType.add);
    expect(result.actions[0].product!.name, 'Café');
    expect(result.actions[0].quantity, 2);
    expect(result.actions[1].product!.name, 'Concha');
    expect(result.actions[1].quantity, 3);
    expect(result.actions[2].product!.name, 'Agua');
    expect(result.actions[2].quantity, 1);
  });

  test('parses agrega cinco tacos', () {
    final result = parse('Agrega cinco tacos.');
    expect(result.actions.single.type, VoiceActionType.add);
    expect(result.actions.single.product!.name, 'Taco');
    expect(result.actions.single.quantity, 5);
  });

  test('parses quita una torta', () {
    final result = parse('Quita una torta.');
    expect(result.actions.single.type, VoiceActionType.remove);
    expect(result.actions.single.product!.name, 'Torta');
    expect(result.actions.single.quantity, 1);
  });

  test('parses quita dos cafés', () {
    final result = parse('Quita dos cafés');
    expect(result.actions.single.type, VoiceActionType.remove);
    expect(result.actions.single.product!.name, 'Café');
    expect(result.actions.single.quantity, 2);
  });

  test('parses multiple products with y connector', () {
    final result = parse('Dos refrescos y tres quesadillas.');
    expect(result.actions.length, 2);
    expect(result.actions[0].product!.name, 'Refresco');
    expect(result.actions[0].quantity, 2);
    expect(result.actions[1].product!.name, 'Quesadilla');
    expect(result.actions[1].quantity, 3);
  });

  test('parses explicit price for a catalog product', () {
    final result = parse('Agrega una flauta de veinte pesos.');
    final action = result.actions.single;
    expect(action.type, VoiceActionType.add);
    expect(action.product!.name, 'Flauta');
    expect(action.quantity, 1);
    expect(action.explicitUnitPriceCents, 2000);
  });

  test('parses free concept with price', () {
    final result = parse('Agrega un concepto de cincuenta pesos.');
    final action = result.actions.single;
    expect(action.type, VoiceActionType.add);
    expect(action.product, isNull);
    expect(action.freeConcept, 'Concepto libre');
    expect(action.explicitUnitPriceCents, 5000);
    expect(action.quantity, 1);
  });

  test('parses unknown product with explicit price as free concept', () {
    final result = parse('Agrega un pastel de ciento veinte pesos');
    final action = result.actions.single;
    expect(action.type, VoiceActionType.add);
    expect(action.freeConcept, 'Pastel');
    expect(action.explicitUnitPriceCents, 12000);
  });

  test('parses total query', () {
    final result = parse('¿Cuánto es el total?');
    expect(result.actions.single.type, VoiceActionType.queryTotal);
  });

  test('parses set quantity instruction', () {
    final result = parse('Cambia la cantidad de cafés a tres.');
    final action = result.actions.single;
    expect(action.type, VoiceActionType.setQuantity);
    expect(action.product!.name, 'Café');
    expect(action.quantity, 3);
  });

  test('parses large Spanish numbers', () {
    expect(parse('Agrega treinta y cinco tacos').actions.single.quantity, 35);
    expect(parse('Agrega veintiún refrescos').actions.single.quantity, 21);
    expect(parse('Agrega doscientos cincuenta pesos de pastel').actions.single.freeConcept, 'Pastel');
  });

  test('parses digits and dollar sign price', () {
    final result = parse('Agrega 3 tacos');
    expect(result.actions.single.product!.name, 'Taco');
    expect(result.actions.single.quantity, 3);
    final withPrice = parse('Agrega un pastel \$45.50');
    expect(withPrice.actions.single.explicitUnitPriceCents, 4550);
  });

  test('understands synonyms', () {
    expect(parse('Dos cafecitos').actions.single.product!.name, 'Café');
    expect(parse('Una coca cola').actions.single.product!.name, 'Refresco');
    expect(parse('Tres taquitos').actions.single.product!.name, 'Taco');
    expect(parse('Una tortita').actions.single.product!.name, 'Torta');
  });

  test('handles fuzzy typos', () {
    final result = parse('Una hamburgesa');
    expect(result.actions.single.product!.name, 'Hamburguesa');
  });

  test('reports unknown products without inventing them', () {
    final result = parse('Dos pizzas');
    expect(result.actions.single.type, VoiceActionType.unknown);
    expect(result.actions.single.unknownTerm, 'pizzas');
    expect(result.unknownActions.length, 1);
    expect(result.warnings, isNotEmpty);
  });

  test('warns when removing unknown product', () {
    final result = parse('Quita una pizza');
    expect(result.actions, isEmpty);
    expect(result.warnings.single, contains('pizza'));
  });

  test('detects ambiguity when two catalog products match equally', () {
    final products = [
      ...catalog(),
      const Product(id: 20, businessId: 1, name: 'Agua fresca', category: 'Bebidas', priceCents: 2500),
    ];
    final ambiguous = parse('Agua fresca', products: products);
    expect(ambiguous.actions.single.product!.name, 'Agua fresca');
    final single = parse('Agua', products: products);
    expect(single.actions.single.product!.name, 'Agua');
  });

  test('handles empty transcript gracefully', () {
    final result = parse('   ');
    expect(result.actions, isEmpty);
    expect(result.warnings, isNotEmpty);
  });

  test('supports multiword custom product', () {
    final products = [
      ...catalog(),
      const Product(id: 30, businessId: 1, name: 'Café de olla', category: 'Bebidas', priceCents: 3500),
    ];
    final result = parse('Dos cafés de olla', products: products);
    expect(result.actions.single.product!.name, 'Café de olla');
    expect(result.actions.single.quantity, 2);
  });
}
