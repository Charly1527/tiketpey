class TopProduct {
  final String name;
  final int quantity;
  final int revenueCents;

  const TopProduct({
    required this.name,
    required this.quantity,
    required this.revenueCents,
  });

  factory TopProduct.fromJson(Map<String, dynamic> json) => TopProduct(
        name: json['name'] as String? ?? '',
        quantity: json['quantity'] as int? ?? 0,
        revenueCents: json['revenue_cents'] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'quantity': quantity,
        'revenue_cents': revenueCents,
      };
}

class EvolutionPoint {
  final String date;
  final int revenueCents;
  final int salesCount;

  const EvolutionPoint({
    required this.date,
    required this.revenueCents,
    required this.salesCount,
  });

  factory EvolutionPoint.fromJson(Map<String, dynamic> json) => EvolutionPoint(
        date: json['date'] as String? ?? '',
        revenueCents: json['revenue_cents'] as int? ?? 0,
        salesCount: json['sales_count'] as int? ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'revenue_cents': revenueCents,
        'sales_count': salesCount,
      };
}

class DashboardData {
  final String date;
  final int confirmedRevenueCents;
  final int salesCount;
  final int avgTicketCents;
  final List<TopProduct> topProducts;
  final int codiConfirmedCount;
  final int pendingPaymentsCount;
  final List<EvolutionPoint> salesEvolution;

  const DashboardData({
    required this.date,
    required this.confirmedRevenueCents,
    required this.salesCount,
    required this.avgTicketCents,
    required this.topProducts,
    required this.codiConfirmedCount,
    required this.pendingPaymentsCount,
    required this.salesEvolution,
  });

  factory DashboardData.empty() => const DashboardData(
        date: '',
        confirmedRevenueCents: 0,
        salesCount: 0,
        avgTicketCents: 0,
        topProducts: [],
        codiConfirmedCount: 0,
        pendingPaymentsCount: 0,
        salesEvolution: [],
      );

  factory DashboardData.fromJson(Map<String, dynamic> json) => DashboardData(
        date: json['date'] as String? ?? '',
        confirmedRevenueCents: json['confirmed_revenue_cents'] as int? ?? 0,
        salesCount: json['sales_count'] as int? ?? 0,
        avgTicketCents: json['avg_ticket_cents'] as int? ?? 0,
        topProducts: (json['top_products'] as List? ?? [])
            .whereType<Map>()
            .map((e) => TopProduct.fromJson(e.cast<String, dynamic>()))
            .toList(),
        codiConfirmedCount: json['codi_confirmed_count'] as int? ?? 0,
        pendingPaymentsCount: json['pending_payments_count'] as int? ?? 0,
        salesEvolution: (json['sales_evolution'] as List? ?? [])
            .whereType<Map>()
            .map((e) => EvolutionPoint.fromJson(e.cast<String, dynamic>()))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'date': date,
        'confirmed_revenue_cents': confirmedRevenueCents,
        'sales_count': salesCount,
        'avg_ticket_cents': avgTicketCents,
        'top_products': topProducts.map((e) => e.toJson()).toList(),
        'codi_confirmed_count': codiConfirmedCount,
        'pending_payments_count': pendingPaymentsCount,
        'sales_evolution': salesEvolution.map((e) => e.toJson()).toList(),
      };
}
