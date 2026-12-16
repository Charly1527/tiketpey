/// A line in the digital note (cart). All amounts are integer cents.
class CartItem {
  final String key;
  final int? productId;
  final String concept;
  final int unitPriceCents;
  final int quantity;

  /// True when the price differs from the catalog price (custom/free concept).
  final bool customPrice;

  const CartItem({
    required this.key,
    required this.productId,
    required this.concept,
    required this.unitPriceCents,
    required this.quantity,
    this.customPrice = false,
  });

  int get subtotalCents => unitPriceCents * quantity;

  CartItem copyWith({int? quantity, int? unitPriceCents}) => CartItem(
        key: key,
        productId: productId,
        concept: concept,
        unitPriceCents: unitPriceCents ?? this.unitPriceCents,
        quantity: quantity ?? this.quantity,
        customPrice: customPrice,
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'product_id': productId,
        'concept': concept,
        'unit_price_cents': unitPriceCents,
        'quantity': quantity,
        'custom_price': customPrice,
      };

  factory CartItem.fromJson(Map<String, dynamic> json) => CartItem(
        key: json['key'] as String? ??
            (json['product_id'] != null
                ? 'p${json['product_id']}'
                : 'f:${json['concept']}:${json['unit_price_cents']}'),
        productId: json['product_id'] as int?,
        concept: json['concept'] as String,
        unitPriceCents: json['unit_price_cents'] as int,
        quantity: json['quantity'] as int,
        customPrice: json['custom_price'] as bool? ?? false,
      );

  /// Payload for POST /api/sales. Catalog items are priced by the backend;
  /// custom/free concepts send their explicit price.
  Map<String, dynamic> toSaleItemJson() {
    if (productId != null && !customPrice) {
      return {'product_id': productId, 'quantity': quantity};
    }
    return {
      'concept': concept,
      'quantity': quantity,
      'unit_price_cents': unitPriceCents,
    };
  }
}
