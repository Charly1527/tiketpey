import 'package:tikepay/models/cart_item.dart';

class SaleItem {
  final int id;
  final int? productId;
  final String concept;
  final int quantity;
  final int unitPriceCents;
  final int subtotalCents;

  const SaleItem({
    required this.id,
    required this.productId,
    required this.concept,
    required this.quantity,
    required this.unitPriceCents,
    required this.subtotalCents,
  });

  factory SaleItem.fromJson(Map<String, dynamic> json) => SaleItem(
        id: json['id'] as int? ?? 0,
        productId: json['product_id'] as int?,
        concept: json['concept'] as String,
        quantity: json['quantity'] as int,
        unitPriceCents: json['unit_price_cents'] as int,
        subtotalCents: json['subtotal_cents'] as int,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'product_id': productId,
        'concept': concept,
        'quantity': quantity,
        'unit_price_cents': unitPriceCents,
        'subtotal_cents': subtotalCents,
      };
}

class Sale {
  final int id;
  final String folio;
  final int createdAt;
  final int totalCents;
  final String status;
  final String? paymentMethod;
  final int? confirmedAt;
  final List<SaleItem> items;
  final PaymentRecord? payment;

  const Sale({
    required this.id,
    required this.folio,
    required this.createdAt,
    required this.totalCents,
    required this.status,
    required this.paymentMethod,
    required this.confirmedAt,
    required this.items,
    this.payment,
  });

  factory Sale.fromJson(Map<String, dynamic> json) => Sale(
        id: json['id'] as int,
        folio: json['folio'] as String,
        createdAt: json['created_at'] as int? ?? 0,
        totalCents: json['total_cents'] as int? ?? 0,
        status: json['status'] as String? ?? 'draft',
        paymentMethod: json['payment_method'] as String?,
        confirmedAt: json['confirmed_at'] as int?,
        items: (json['items'] as List? ?? [])
            .whereType<Map>()
            .map((e) => SaleItem.fromJson(e.cast<String, dynamic>()))
            .toList(),
        payment: json['payment'] is Map
            ? PaymentRecord.fromJson(
                (json['payment'] as Map).cast<String, dynamic>())
            : null,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'folio': folio,
        'created_at': createdAt,
        'total_cents': totalCents,
        'status': status,
        'payment_method': paymentMethod,
        'confirmed_at': confirmedAt,
        'items': items.map((e) => e.toJson()).toList(),
        'payment': payment?.toJson(),
      };
}

class PaymentRecord {
  final int id;
  final int saleId;
  final String status;
  final int expectedAmountCents;
  final String currency;
  final String reference;
  final String? qrString;
  final String? peyQrId;
  final String providerMode;
  final String? providerTransactionId;
  final String? lastError;
  final int createdAt;
  final int expiresAt;
  final int? confirmedAt;
  final int? lastCheckedAt;

  const PaymentRecord({
    required this.id,
    required this.saleId,
    required this.status,
    required this.expectedAmountCents,
    required this.currency,
    required this.reference,
    required this.qrString,
    required this.peyQrId,
    required this.providerMode,
    required this.providerTransactionId,
    required this.lastError,
    required this.createdAt,
    required this.expiresAt,
    required this.confirmedAt,
    required this.lastCheckedAt,
  });

  factory PaymentRecord.fromJson(Map<String, dynamic> json) => PaymentRecord(
        id: json['id'] as int,
        saleId: json['sale_id'] as int,
        status: json['status'] as String,
        expectedAmountCents: json['expected_amount_cents'] as int,
        currency: json['currency'] as String? ?? 'MXN',
        reference: json['reference'] as String? ?? '',
        qrString: json['qr_string'] as String?,
        peyQrId: json['pey_qr_id'] as String?,
        providerMode: json['provider_mode'] as String? ?? 'pey',
        providerTransactionId: json['provider_transaction_id'] as String?,
        lastError: json['last_error'] as String?,
        createdAt: json['created_at'] as int? ?? 0,
        expiresAt: json['expires_at'] as int? ?? 0,
        confirmedAt: json['confirmed_at'] as int?,
        lastCheckedAt: json['last_checked_at'] as int?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'sale_id': saleId,
        'status': status,
        'expected_amount_cents': expectedAmountCents,
        'currency': currency,
        'reference': reference,
        'qr_string': qrString,
        'pey_qr_id': peyQrId,
        'provider_mode': providerMode,
        'provider_transaction_id': providerTransactionId,
        'last_error': lastError,
        'created_at': createdAt,
        'expires_at': expiresAt,
        'confirmed_at': confirmedAt,
        'last_checked_at': lastCheckedAt,
      };

  bool get isPending => status == 'pending';
  bool get isPaid => status == 'paid';
  bool get isMock => providerMode == 'mock';
}

class Receipt {
  final String businessName;
  final String businessType;
  final String folio;
  final int date;
  final List<SaleItem> items;
  final int totalCents;
  final String? paymentMethod;
  final String status;
  final bool confirmed;
  final String? reference;
  final String disclaimer;
  final String receiptText;

  const Receipt({
    required this.businessName,
    required this.businessType,
    required this.folio,
    required this.date,
    required this.items,
    required this.totalCents,
    required this.paymentMethod,
    required this.status,
    required this.confirmed,
    required this.reference,
    required this.disclaimer,
    required this.receiptText,
  });

  factory Receipt.fromJson(Map<String, dynamic> json) => Receipt(
        businessName: json['business_name'] as String? ?? '',
        businessType: json['business_type'] as String? ?? '',
        folio: json['folio'] as String? ?? '',
        date: json['date'] as int? ?? 0,
        items: (json['items'] as List? ?? [])
            .whereType<Map>()
            .map((e) => SaleItem.fromJson(e.cast<String, dynamic>()))
            .toList(),
        totalCents: json['total_cents'] as int? ?? 0,
        paymentMethod: json['payment_method'] as String?,
        status: json['status'] as String? ?? '',
        confirmed: json['confirmed'] as bool? ?? false,
        reference: json['reference'] as String?,
        disclaimer: json['disclaimer'] as String? ?? '',
        receiptText: json['receipt_text'] as String? ?? '',
      );
}

class HealthInfo {
  final String status;
  final String appName;
  final String appVersion;
  final String appEnv;
  final String providerMode;
  final bool providerReady;
  final int time;

  const HealthInfo({
    required this.status,
    required this.appName,
    required this.appVersion,
    required this.appEnv,
    required this.providerMode,
    required this.providerReady,
    required this.time,
  });

  factory HealthInfo.fromJson(Map<String, dynamic> json) => HealthInfo(
        status: json['status'] as String? ?? 'unknown',
        appName: json['app_name'] as String? ?? 'TikePay API',
        appVersion: json['app_version'] as String? ?? '',
        appEnv: json['app_env'] as String? ?? '',
        providerMode: json['provider_mode'] as String? ?? 'pey',
        providerReady: json['provider_ready'] as bool? ?? false,
        time: json['time'] as int? ?? 0,
      );

  bool get isMock => providerMode == 'mock';
}

class AppException implements Exception {
  final int statusCode;
  final String message;
  AppException(this.statusCode, this.message);

  @override
  String toString() => message;
}

/// Converts API errors and cart items to/from shared representations.
Map<String, dynamic> cartItemToSaleJson(CartItem item) => item.toSaleItemJson();
