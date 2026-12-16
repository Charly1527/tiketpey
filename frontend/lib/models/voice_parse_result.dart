import 'package:tikepay/models/product.dart';

enum VoiceActionType { add, remove, setQuantity, queryTotal, unknown }

/// One interpreted instruction from a voice transcript.
class VoiceAction {
  final VoiceActionType type;
  final Product? product;
  final String? freeConcept;
  final int quantity;

  /// Explicit unit price in cents spoken by the user, if any.
  final int? explicitUnitPriceCents;

  /// Human readable unknown term when [type] == unknown.
  final String? unknownTerm;
  final String? rawText;
  final List<Product> candidates;
  final bool ambiguous;

  const VoiceAction({
    required this.type,
    this.product,
    this.freeConcept,
    this.quantity = 1,
    this.explicitUnitPriceCents,
    this.unknownTerm,
    this.rawText,
    this.candidates = const [],
    this.ambiguous = false,
  });

  bool get isAdd => type == VoiceActionType.add;
  bool get isRemove => type == VoiceActionType.remove;
}

/// Result of parsing a Spanish (Mexico) voice command against a catalog.
class VoiceParseResult {
  final String transcript;
  final List<VoiceAction> actions;
  final List<String> warnings;

  const VoiceParseResult({
    required this.transcript,
    required this.actions,
    required this.warnings,
  });

  List<VoiceAction> get unknownActions =>
      actions.where((a) => a.type == VoiceActionType.unknown).toList();

  List<VoiceAction> get recognizedActions =>
      actions.where((a) => a.type != VoiceActionType.unknown).toList();

  bool get hasQueryTotal =>
      actions.any((a) => a.type == VoiceActionType.queryTotal);

  bool get isEmpty => actions.isEmpty && warnings.isEmpty;
}
