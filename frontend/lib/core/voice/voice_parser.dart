import 'dart:math' as math;

import 'package:tikepay/models/product.dart';
import 'package:tikepay/models/voice_parse_result.dart';

/// Rule-based Spanish (Mexico) voice command interpreter.
///
/// It is intentionally pure Dart (no plugins, no paid AI APIs) so it can be
/// unit-tested and used offline. It never authorizes or confirms payments.
class VoiceParser {
  final List<Product> products;

  VoiceParser({required this.products});

  static const Map<String, int> _smallNumbers = {
    'cero': 0,
    'uno': 1,
    'un': 1,
    'una': 1,
    'dos': 2,
    'tres': 3,
    'cuatro': 4,
    'cinco': 5,
    'seis': 6,
    'siete': 7,
    'ocho': 8,
    'nueve': 9,
    'diez': 10,
    'once': 11,
    'doce': 12,
    'trece': 13,
    'catorce': 14,
    'quince': 15,
    'dieciseis': 16,
    'diecisiete': 17,
    'dieciocho': 18,
    'diecinueve': 19,
    'veinte': 20,
    'veintiuno': 21,
    'veintiun': 21,
    'veintiuna': 21,
    'veintidos': 22,
    'veintitres': 23,
    'veinticuatro': 24,
    'veinticinco': 25,
    'veintiseis': 26,
    'veintisiete': 27,
    'veintiocho': 28,
    'veintinueve': 29,
    'treinta': 30,
    'cuarenta': 40,
    'cincuenta': 50,
    'sesenta': 60,
    'setenta': 70,
    'ochenta': 80,
    'noventa': 90,
    'cien': 100,
    'ciento': 100,
    'doscientos': 200,
    'doscientas': 200,
    'trescientos': 300,
    'trescientas': 300,
    'cuatrocientos': 400,
    'cuatrocientas': 400,
    'quinientos': 500,
    'quinientas': 500,
    'seiscientos': 600,
    'seiscientas': 600,
    'setecientos': 700,
    'setecientas': 700,
    'ochocientos': 800,
    'ochocientas': 800,
    'novecientos': 900,
    'novecientas': 900,
  };

  static const Set<String> _tensWords = {
    'treinta',
    'cuarenta',
    'cincuenta',
    'sesenta',
    'setenta',
    'ochenta',
    'noventa',
  };

  static const Set<String> _articles = {
    'un',
    'una',
    'unos',
    'unas',
    'el',
    'la',
    'los',
    'las',
  };

  static const Set<String> _removeVerbs = {
    'quita',
    'quitar',
    'elimina',
    'eliminar',
    'borra',
    'borrar',
    'remueve',
    'remover',
    'saca',
    'sacar',
  };

  static const Set<String> _addVerbs = {
    'agrega',
    'agregar',
    'anade',
    'anadir',
    'suma',
    'sumar',
    'sumale',
    'pon',
    'poner',
    'registra',
    'registrar',
    'carga',
    'cargar',
    'dame',
  };

  static const Set<String> _setVerbs = {
    'cambia',
    'cambiar',
    'corrige',
    'corregir',
    'modifica',
    'modificar',
    'actualiza',
    'actualizar',
  };

  static const Set<String> _leadingFillers = {
    'por',
    'favor',
    'me',
    'quiero',
    'necesito',
    'puedes',
    'podrias',
    'de',
    'del',
    'a',
  };

  static const Set<String> _stopWords = {
    'de',
    'del',
    'la',
    'el',
    'los',
    'las',
    'un',
    'una',
    'unos',
    'unas',
    'con',
    'para',
    'al',
    'y',
    'e',
    'que',
    'por',
    'favor',
    'me',
    'a',
    'en',
    'mi',
    'su',
  };

  static const Map<String, List<String>> _synonyms = {
    'cafe': ['cafe', 'cafeito', 'cafecito', 'cafesito', 'cafes'],
    'concha': ['concha', 'conchita', 'conchitas'],
    'agua': [
      'agua',
      'aguita',
      'botella de agua',
      'agua natural',
      'agua embotellada',
      'agua simple',
    ],
    'taco': ['taco', 'taquito', 'taquitos'],
    'torta': ['torta', 'tortita', 'tortitas'],
    'refresco': [
      'refresco',
      'soda',
      'cola',
      'coca',
      'coca cola',
      'refresco de cola',
      'bebida',
    ],
    'flauta': ['flauta', 'flautita', 'flautitas'],
    'quesadilla': ['quesadilla', 'quesadillas'],
    'hamburguesa': ['hamburguesa', 'burger', 'hamburgesa', 'hamburguesita'],
  };

  /// Removes accents, lowercases and normalizes punctuation/dollar signs.
  static String normalize(String input) {
    final buffer = StringBuffer();
    for (final rune in input.toLowerCase().runes) {
      final ch = String.fromCharCode(rune);
      const replacements = {
        'á': 'a',
        'à': 'a',
        'ä': 'a',
        'é': 'e',
        'è': 'e',
        'ë': 'e',
        'í': 'i',
        'ì': 'i',
        'ï': 'i',
        'ó': 'o',
        'ò': 'o',
        'ö': 'o',
        'ú': 'u',
        'ù': 'u',
        'ü': 'u',
        'ñ': 'n',
        'ç': 'c',
      };
      buffer.write(replacements[ch] ?? ch);
    }
    var text = buffer.toString();
    text = text.replaceAll('¿', ' ').replaceAll('?', ' ').replaceAll('¡', ' ');
    text = text.replaceAll('!', ' ').replaceAll(';', ' ; ').replaceAll(',', ' , ');
    text = text.replaceAll('\$', ' \$ ');
    // Keep decimal points between digits (20.50); drop sentence periods.
    text = text.replaceAll(RegExp(r'(?<!\d)\.|\.(?!\d)'), ' ');
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static List<String> tokenize(String input) {
    final normalized = normalize(input);
    if (normalized.isEmpty) return [];
    return normalized.split(' ').where((t) => t.isNotEmpty).toList();
  }

  VoiceParseResult parse(String transcript) {
    final tokens = tokenize(transcript);
    if (tokens.isEmpty) {
      return VoiceParseResult(
        transcript: transcript,
        actions: const [],
        warnings: const ['No escuché ninguna instrucción.'],
      );
    }
    final actions = <VoiceAction>[];
    final warnings = <String>[];
    final matcher = _ProductMatcher(products);

    final clauses = _splitClauses(tokens);
    for (final clauseTokens in clauses) {
      if (clauseTokens.isEmpty) continue;
      _parseClause(
        clauseTokens,
        rawClause: clauseTokens.join(' '),
        matcher: matcher,
        actions: actions,
        warnings: warnings,
      );
    }

    return VoiceParseResult(
      transcript: transcript,
      actions: actions,
      warnings: warnings,
    );
  }

  static List<List<String>> _splitClauses(List<String> tokens) {
    final clauses = <List<String>>[];
    var current = <String>[];
    void flush() {
      if (current.isNotEmpty) {
        clauses.add(current);
        current = <String>[];
      }
    }

    for (var i = 0; i < tokens.length; i++) {
      final token = tokens[i];
      if (token == ',' || token == ';') {
        flush();
        continue;
      }
      if (token == 'y' || token == 'e') {
        final prev = current.isNotEmpty ? current.last : null;
        final next = i + 1 < tokens.length ? tokens[i + 1] : null;
        final connectorForNumber = prev != null &&
            _tensWords.contains(prev) &&
            next != null &&
            _numberTokenValue(next) != null;
        if (!connectorForNumber) {
          flush();
          continue;
        }
      }
      current.add(token);
    }
    flush();
    return clauses;
  }

  void _parseClause(
    List<String> originalTokens, {
    required String rawClause,
    required _ProductMatcher matcher,
    required List<VoiceAction> actions,
    required List<String> warnings,
  }) {
    var tokens = List<String>.from(originalTokens);
    while (tokens.isNotEmpty && _leadingFillers.contains(tokens.first)) {
      // Never strip "un/una" (articles) or product words; only leading fillers.
      if (tokens.first == 'a' && tokens.length == 1) break;
      tokens.removeAt(0);
    }
    if (tokens.isEmpty) return;
    final joined = tokens.join(' ');

    // Query total: "¿Cuánto es el total?", "¿Cuánto llevo?"
    final isTotalQuery = RegExp(
      r'^(cuanto (es|va|sale|seria|llevo)|que total|el total|total|cuanto tengo)',
    ).hasMatch(joined) ||
        RegExp(r'\bcuanto\b.*\b(total|cuenta|llevo)\b').hasMatch(joined);
    if (isTotalQuery) {
      actions.add(VoiceAction(type: VoiceActionType.queryTotal, rawText: rawClause));
      return;
    }

    final first = tokens.first;

    if (_setVerbs.contains(first)) {
      _parseSetQuantity(tokens, rawClause, matcher, actions, warnings);
      return;
    }

    if (_removeVerbs.contains(first)) {
      var rest = tokens.sublist(1);
      if (rest.isNotEmpty && rest.first == 'me') rest = rest.sublist(1);
      final parsed = _parseItem(rest);
      if (parsed == null) {
        warnings.add('No entendí qué quitar: «$rawClause».');
        return;
      }
      final match = matcher.match(parsed.descriptionTokens);
      if (match.product == null) {
        warnings.add(
          'No reconocí «${parsed.description}» en el catálogo para quitar.',
        );
        return;
      }
      actions.add(
        VoiceAction(
          type: VoiceActionType.remove,
          product: match.product,
          quantity: parsed.quantity,
          rawText: rawClause,
        ),
      );
      return;
    }

    if (_addVerbs.contains(first)) {
      var rest = tokens.sublist(1);
      if (rest.isNotEmpty && rest.first == 'me') rest = rest.sublist(1);
      _parseAdd(rest, rawClause, matcher, actions, warnings);
      return;
    }

    // Implicit add: "dos cafés, tres conchas y un agua"
    _parseAdd(tokens, rawClause, matcher, actions, warnings);
  }

  void _parseSetQuantity(
    List<String> tokens,
    String rawClause,
    _ProductMatcher matcher,
    List<VoiceAction> actions,
    List<String> warnings,
  ) {
    // "cambia la cantidad de cafés a tres"
    var separator = -1;
    for (var i = tokens.length - 1; i >= 1; i--) {
      if (tokens[i] == 'a') {
        separator = i;
        break;
      }
    }
    if (separator == -1) {
      warnings.add('Para cambiar la cantidad di, por ejemplo: «cambia la cantidad de cafés a tres».');
      return;
    }
    final left = tokens.sublist(1, separator);
    final right = tokens.sublist(separator + 1);
    final parsedQty = right.isEmpty ? null : _parseNumber(right, 0);
    if (parsedQty == null || parsedQty.consumed != right.length || parsedQty.value < 1) {
      warnings.add('No entendí la nueva cantidad en «$rawClause».');
      return;
    }
    if (left.contains('precio')) {
      warnings.add('Por ahora solo puedo cambiar cantidades, no precios.');
      return;
    }
    final desc = left
        .where((t) =>
            !_stopWords.contains(t) &&
            !_leadingFillers.contains(t) &&
            t != 'cantidad' &&
            t != 'producto' &&
            t != 'productos' &&
            t != 'de' &&
            !RegExp(r'^\d+$').hasMatch(t))
        .toList();
    final match = matcher.match(desc);
    if (match.product == null) {
      warnings.add(
        'No reconocí «${desc.join(' ')}» en el catálogo para cambiar la cantidad.',
      );
      return;
    }
    actions.add(
      VoiceAction(
        type: VoiceActionType.setQuantity,
        product: match.product,
        quantity: parsedQty.value,
        rawText: rawClause,
      ),
    );
  }

  void _parseAdd(
    List<String> tokens,
    String rawClause,
    _ProductMatcher matcher,
    List<VoiceAction> actions,
    List<String> warnings,
  ) {
    final parsed = _parseItem(tokens);
    if (parsed == null || parsed.description.isEmpty) {
      warnings.add('No entendí qué agregar en «$rawClause».');
      return;
    }
    final match = matcher.match(parsed.descriptionTokens);
    if (match.ambiguous) {
      actions.add(
        VoiceAction(
          type: VoiceActionType.unknown,
          quantity: parsed.quantity,
          explicitUnitPriceCents: parsed.priceCents,
          unknownTerm: parsed.description,
          rawText: rawClause,
          candidates: match.candidates,
          ambiguous: true,
        ),
      );
      return;
    }
    if (match.product != null) {
      actions.add(
        VoiceAction(
          type: VoiceActionType.add,
          product: match.product,
          quantity: parsed.quantity,
          explicitUnitPriceCents: parsed.priceCents,
          rawText: rawClause,
        ),
      );
      return;
    }

    final conceptWords = parsed.descriptionTokens;
    final looksLikeConcept = conceptWords.contains('concepto') ||
        conceptWords.contains('libre') ||
        conceptWords.contains('articulo') ||
        conceptWords.contains('producto');
    if (parsed.priceCents != null && parsed.priceCents! > 0) {
      final concept = looksLikeConcept
          ? 'Concepto libre'
          : _capitalize(parsed.description);
      actions.add(
        VoiceAction(
          type: VoiceActionType.add,
          freeConcept: concept,
          quantity: parsed.quantity,
          explicitUnitPriceCents: parsed.priceCents,
          rawText: rawClause,
        ),
      );
      return;
    }
    actions.add(
      VoiceAction(
        type: VoiceActionType.unknown,
        quantity: parsed.quantity,
        explicitUnitPriceCents: parsed.priceCents,
        unknownTerm: parsed.description,
        rawText: rawClause,
      ),
    );
    warnings.add('No reconocí «${parsed.description}» en el catálogo.');
  }

  /// Extracts quantity, product description tokens and explicit price.
  _ParsedItem? _parseItem(List<String> inputTokens) {
    var tokens = List<String>.from(inputTokens);
    if (tokens.isEmpty) return null;

    // Strip leading conversational filler before extracting price/quantity.
    while (tokens.isNotEmpty && _leadingFillers.contains(tokens.first)) {
      tokens.removeAt(0);
    }
    if (tokens.isEmpty) return null;

    // Extract an explicit price such as "$20", "de veinte pesos",
    // "por 50 pesos" or "cincuenta pesos".
    int? priceCents;
    for (var i = 0; i < tokens.length && priceCents == null; i++) {
      final token = tokens[i];
      if (token == '\$' && i + 1 < tokens.length) {
        final amount = _parseAmount(tokens, i + 1);
        if (amount != null) {
          priceCents = amount.cents;
          tokens.removeRange(i, i + 2);
          break;
        }
      }
      if ((token == 'de' || token == 'por') && i + 1 < tokens.length) {
        final amount = _parseAmount(tokens, i + 1);
        if (amount != null) {
          var end = i + 1 + amount.consumed;
          if (end < tokens.length &&
              (tokens[end] == 'pesos' || tokens[end] == 'peso' || tokens[end] == 'mxn')) {
            end += 1;
          }
          priceCents = amount.cents;
          tokens.removeRange(i, end);
          break;
        }
      }
      final amount = _parseAmount(tokens, i);
      if (amount != null) {
        final end = i + amount.consumed;
        if (end < tokens.length &&
            (tokens[end] == 'pesos' || tokens[end] == 'peso' || tokens[end] == 'mxn')) {
          priceCents = amount.cents;
          tokens.removeRange(i, end + 1);
          break;
        }
      }
    }

    // Extract quantity at the beginning (digits or Spanish number words).
    int quantity = 1;
    tokens = _stripLeadingArticlesAndFillers(tokens);
    if (tokens.isNotEmpty) {
      final parsedQty = _parseNumber(tokens, 0);
      if (parsedQty != null && parsedQty.value > 0) {
        quantity = parsedQty.value;
        tokens = tokens.sublist(parsedQty.consumed);
      }
    }
    tokens = _stripLeadingArticlesAndFillers(tokens);

    final descriptionTokens = tokens
        .where((t) =>
            !_stopWords.contains(t) &&
            !_addVerbs.contains(t) &&
            !_removeVerbs.contains(t) &&
            !_setVerbs.contains(t) &&
            t != 'cantidad' &&
            t != 'favor' &&
            t != 'quiero')
        .toList();
    if (descriptionTokens.isEmpty && priceCents == null) {
      // Maybe only a quantity was said ("dos").
      return null;
    }
    return _ParsedItem(
      quantity: quantity,
      descriptionTokens: descriptionTokens,
      priceCents: priceCents,
    );
  }

  static List<String> _stripLeadingArticlesAndFillers(List<String> tokens) {
    var result = List<String>.from(tokens);
    while (result.isNotEmpty &&
        (_leadingFillers.contains(result.first) ||
            _articles.contains(result.first) ||
            result.first == 'unos' ||
            result.first == 'unas')) {
      final first = result.first;
      if (first == 'unos' || first == 'unas') {
        result.removeAt(0);
        continue;
      }
      if (_leadingFillers.contains(first) && first != 'de' && first != 'del') {
        result.removeAt(0);
        continue;
      }
      if (_articles.contains(first)) {
        result.removeAt(0);
        continue;
      }
      break;
    }
    return result;
  }

  static _AmountParse? _parseAmount(List<String> tokens, int start) {
    if (start >= tokens.length) return null;
    final token = tokens[start];
    if (RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(token)) {
      if (token.contains('.')) {
        final parts = token.split('.');
        final pesos = int.tryParse(parts[0]);
        if (pesos == null) return null;
        final frac = parts[1].padRight(2, '0').substring(0, 2);
        final cents = int.tryParse(frac) ?? 0;
        return _AmountParse(pesos * 100 + cents, 1);
      }
      final value = int.tryParse(token);
      if (value == null) return null;
      return _AmountParse(value * 100, 1);
    }
    final parsed = _parseNumber(tokens, start);
    if (parsed == null) return null;
    return _AmountParse(parsed.value * 100, parsed.consumed);
  }

  /// Parses a Spanish number starting at [start] (e.g. "treinta y cinco").
  static _NumberParse? _parseNumber(List<String> tokens, int start) {
    var i = start;
    var total = 0;
    var current = 0;
    var consumedAny = false;
    while (i < tokens.length) {
      final token = tokens[i];
      if (token == 'y') {
        if (!consumedAny || i + 1 >= tokens.length) break;
        if (_numberTokenValue(tokens[i + 1]) == null) break;
        i += 1;
        continue;
      }
      final value = _numberTokenValue(token);
      if (value == null) break;
      consumedAny = true;
      if (value == 1000) {
        total += (current == 0 ? 1 : current) * 1000;
        current = 0;
      } else {
        current += value;
      }
      i += 1;
    }
    if (!consumedAny) return null;
    return _NumberParse(total + current, i - start);
  }

  static int? _numberTokenValue(String token) {
    if (RegExp(r'^\d+$').hasMatch(token)) return int.tryParse(token);
    if (token == 'mil') return 1000;
    return _smallNumbers[token];
  }

  static String _capitalize(String value) {
    if (value.isEmpty) return value;
    return value
        .split(' ')
        .map((word) => word.isEmpty
            ? word
            : '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }
}

class _NumberParse {
  final int value;
  final int consumed;
  const _NumberParse(this.value, this.consumed);
}

class _AmountParse {
  final int cents;
  final int consumed;
  const _AmountParse(this.cents, this.consumed);
}

class _ParsedItem {
  final int quantity;
  final List<String> descriptionTokens;
  final int? priceCents;

  const _ParsedItem({
    required this.quantity,
    required this.descriptionTokens,
    required this.priceCents,
  });

  String get description => descriptionTokens.join(' ');
}

class _MatchResult {
  final Product? product;
  final List<Product> candidates;
  final bool ambiguous;
  const _MatchResult({this.product, this.candidates = const [], this.ambiguous = false});
}

class _ProductMatcher {
  final List<Product> products;

  _ProductMatcher(this.products);

  static String canonicalToken(String token) {
    var normalized = VoiceParser.normalize(token).replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (normalized.length > 3 && normalized.endsWith('s')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return normalized;
  }

  static List<String> _tokensOf(String phrase) {
    return VoiceParser.normalize(phrase)
        .split(' ')
        .where((t) => t.isNotEmpty)
        .map(canonicalToken)
        .where((t) => t.isNotEmpty)
        .toList();
  }

  List<List<String>> _variantsFor(Product product) {
    final nameTokens = _tokensOf(product.name);
    final variants = <List<String>>{};
    if (nameTokens.isNotEmpty) {
      variants.add(nameTokens);
      if (nameTokens.length == 1) {
        final base = nameTokens.first;
        variants.add(['${base}s']);
        final group = VoiceParser._synonyms[base];
        if (group != null) {
          for (final synonym in group) {
            final tokens = _tokensOf(synonym);
            if (tokens.isNotEmpty) variants.add(tokens);
          }
        }
      }
    }
    return variants.toList();
  }

  _MatchResult match(List<String> descriptionTokens) {
    if (products.isEmpty) {
      return const _MatchResult();
    }
    final descTokens = descriptionTokens
        .map(canonicalToken)
        .where((t) => t.isNotEmpty && !VoiceParser._stopWords.contains(t))
        .toList();
    if (descTokens.isEmpty) return const _MatchResult();

    final scores = <Product, int>{};
    for (final product in products) {
      var best = 0;
      for (final variant in _variantsFor(product)) {
        final v = variant.where((t) => !VoiceParser._stopWords.contains(t)).toList();
        if (v.isEmpty) continue;
        if (_containsSequence(descTokens, v)) {
          var score = v.length * 10;
          if (v.length == descTokens.length) score += 5;
          if (score > best) best = score;
        }
      }
      if (best > 0) scores[product] = best;
    }

    if (scores.isNotEmpty) {
      final maxScore = scores.values.reduce(math.max);
      final winners = scores.entries
          .where((e) => e.value == maxScore)
          .map((e) => e.key)
          .toList();
      if (winners.length == 1) {
        return _MatchResult(product: winners.first);
      }
      return _MatchResult(ambiguous: true, candidates: winners);
    }

    // Fuzzy match for typos (Levenshtein distance) on descriptive tokens.
    final fuzzy = <Product, int>{};
    for (final product in products) {
      for (final variant in _variantsFor(product)) {
        final v = variant.where((t) => !VoiceParser._stopWords.contains(t)).toList();
        if (v.isEmpty) continue;
        final target = v.first;
        if (target.length < 4) continue;
        var bestDistance = 999;
        for (final token in descTokens) {
          if (token.length < 4) continue;
          final distance = _levenshtein(token, target);
          if (distance < bestDistance) bestDistance = distance;
        }
        final allowed = target.length >= 7 ? 2 : 1;
        if (bestDistance <= allowed) {
          final score = 100 - bestDistance;
          if (score > (fuzzy[product] ?? 0)) fuzzy[product] = score;
        }
      }
    }
    if (fuzzy.isNotEmpty) {
      final maxScore = fuzzy.values.reduce(math.max);
      final winners = fuzzy.entries
          .where((e) => e.value == maxScore)
          .map((e) => e.key)
          .toList();
      if (winners.length == 1) return _MatchResult(product: winners.first);
      return _MatchResult(ambiguous: true, candidates: winners);
    }
    return const _MatchResult();
  }

  static bool _containsSequence(List<String> haystack, List<String> needle) {
    if (needle.isEmpty || needle.length > haystack.length) return false;
    for (var i = 0; i <= haystack.length - needle.length; i++) {
      var ok = true;
      for (var j = 0; j < needle.length; j++) {
        if (haystack[i + j] != needle[j]) {
          ok = false;
          break;
        }
      }
      if (ok) return true;
    }
    return false;
  }

  static int _levenshtein(String a, String b) {
    final m = a.length;
    final n = b.length;
    if (m == 0) return n;
    if (n == 0) return m;
    var prev = List<int>.generate(n + 1, (i) => i);
    for (var i = 1; i <= m; i++) {
      final curr = List<int>.filled(n + 1, 0);
      curr[0] = i;
      for (var j = 1; j <= n; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        curr[j] = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
      }
      prev = curr;
    }
    return prev[n];
  }
}
