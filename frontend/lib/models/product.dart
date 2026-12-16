class Product {
  final int id;
  final int businessId;
  final String name;
  final String category;
  final int priceCents;
  final bool active;
  final int createdAt;
  final int updatedAt;

  const Product({
    required this.id,
    required this.businessId,
    required this.name,
    required this.category,
    required this.priceCents,
    this.active = true,
    this.createdAt = 0,
    this.updatedAt = 0,
  });

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        id: json['id'] as int,
        businessId: json['business_id'] as int? ?? 0,
        name: json['name'] as String,
        category: json['category'] as String? ?? 'General',
        priceCents: json['price_cents'] as int,
        active: json['active'] as bool? ?? true,
        createdAt: json['created_at'] as int? ?? 0,
        updatedAt: json['updated_at'] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'business_id': businessId,
        'name': name,
        'category': category,
        'price_cents': priceCents,
        'active': active,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  Product copyWith({
    String? name,
    String? category,
    int? priceCents,
    bool? active,
  }) =>
      Product(
        id: id,
        businessId: businessId,
        name: name ?? this.name,
        category: category ?? this.category,
        priceCents: priceCents ?? this.priceCents,
        active: active ?? this.active,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
}
