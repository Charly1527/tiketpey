import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:tikepay/models/cart_item.dart';
import 'package:tikepay/models/dashboard.dart';
import 'package:tikepay/models/product.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/models/user.dart';

export 'package:tikepay/models/sale.dart' show AppException;

/// HTTP client for the TikePay backend. All amounts are integer cents.
class ApiClient {
  String baseUrl;
  String? token;
  final http.Client _http;

  ApiClient({required String baseUrl, this.token, http.Client? httpClient})
      : baseUrl = baseUrl,
        _http = httpClient ?? http.Client();

  Map<String, String> _headers({bool hasBody = false, Map<String, String>? extra}) {
    return {
      'Accept': 'application/json',
      if (hasBody) 'Content-Type': 'application/json',
      if (token != null && token!.isNotEmpty) 'Authorization': 'Bearer $token',
      ...?extra,
    };
  }

  Future<dynamic> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    List<int>? rawBody,
    Map<String, String>? query,
    Map<String, String>? headers,
    int timeoutSeconds = 20,
  }) async {
    Uri uri;
    try {
      uri = Uri.parse('$baseUrl$path');
      if (query != null) {
        query.removeWhere((_, value) => value.isEmpty);
        if (query.isNotEmpty) uri = uri.replace(queryParameters: query);
      }
    } catch (_) {
      throw AppException(0, 'La URL del backend no es válida: $baseUrl');
    }

    http.Response response;
    try {
      final requestHeaders = _headers(hasBody: body != null, extra: headers);
      final encoded = rawBody ?? (body != null ? jsonEncode(body) : null);
      final Future<http.Response> future;
      switch (method) {
        case 'GET':
          future = _http.get(uri, headers: requestHeaders);
          break;
        case 'POST':
          future = _http.post(uri, headers: requestHeaders, body: encoded);
          break;
        case 'PUT':
          future = _http.put(uri, headers: requestHeaders, body: encoded);
          break;
        case 'DELETE':
          future = _http.delete(uri, headers: requestHeaders, body: encoded);
          break;
        default:
          throw ArgumentError('Método HTTP no soportado: $method');
      }
      response = await future.timeout(Duration(seconds: timeoutSeconds));
    } on TimeoutException {
      throw AppException(0, 'El servidor tardó demasiado en responder. Intenta de nuevo.');
    } on http.ClientException {
      throw AppException(
        0,
        'No se pudo conectar con el servidor ($baseUrl). Verifica tu conexión y la URL del backend.',
      );
    } on AppException {
      rethrow;
    } catch (_) {
      throw AppException(
        0,
        'No se pudo conectar con el servidor ($baseUrl). Verifica tu conexión y la URL del backend.',
      );
    }

    dynamic decoded;
    if (response.bodyBytes.isNotEmpty) {
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } catch (_) {
        decoded = null;
      }
    }

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded;
    }

    var message = 'Error del servidor (${response.statusCode})';
    if (decoded is Map && decoded['detail'] != null) {
      final detail = decoded['detail'];
      if (detail is String) {
        message = detail;
      } else if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] != null) {
          message = first['msg'].toString();
        }
      }
    }
    throw AppException(response.statusCode, message);
  }


  // ---------- Reconocimiento de voz Vosk ----------

  Future<Map<String, dynamic>> transcribeAudio(
    List<int> audio,
  ) async {
    final data = await _request(
      'POST',
      '/api/voice/transcribe',
      rawBody: audio,
      headers: {
        'Content-Type': 'audio/wav',
      },
      timeoutSeconds: 35,
    );

    return (data as Map).cast<String, dynamic>();
  }

  // ---------- Health / auth ----------

  Future<HealthInfo> fetchHealth() async {
    final data = await _request('GET', '/api/health', timeoutSeconds: 8);
    return HealthInfo.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<AuthSession> register({
    required String businessName,
    required String businessType,
    required String name,
    required String email,
    required String password,
  }) async {
    final data = await _request('POST', '/api/auth/register', body: {
      'business_name': businessName,
      'business_type': businessType,
      'name': name,
      'email': email,
      'password': password,
    });
    return AuthSession.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<AuthSession> login({required String email, required String password}) async {
    final data = await _request('POST', '/api/auth/login', body: {
      'email': email,
      'password': password,
    });
    return AuthSession.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<AuthSession> fetchMe() async {
    final data = await _request('GET', '/api/auth/me', timeoutSeconds: 12);
    return AuthSession.fromJson((data as Map).cast<String, dynamic>());
  }

  // ---------- Business ----------

  Future<Business> updateBusiness({String? name, String? businessType}) async {
    final data = await _request('PUT', '/api/business', body: {
      if (name != null) 'name': name,
      if (businessType != null) 'business_type': businessType,
    });
    return Business.fromJson((data as Map).cast<String, dynamic>());
  }

  // ---------- Products ----------

  Future<List<Product>> fetchProducts({bool includeInactive = false}) async {
    final data = await _request('GET', '/api/products', query: {
      if (includeInactive) 'include_inactive': 'true',
    });
    return (data as List)
        .whereType<Map>()
        .map((e) => Product.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<Product> createProduct({
    required String name,
    required String category,
    required int priceCents,
  }) async {
    final data = await _request('POST', '/api/products', body: {
      'name': name,
      'category': category,
      'price_cents': priceCents,
    });
    return Product.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<Product> updateProduct(
    int id, {
    String? name,
    String? category,
    int? priceCents,
    bool? active,
  }) async {
    final data = await _request('PUT', '/api/products/$id', body: {
      if (name != null) 'name': name,
      if (category != null) 'category': category,
      if (priceCents != null) 'price_cents': priceCents,
      if (active != null) 'active': active,
    });
    return Product.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<void> deleteProduct(int id) async {
    await _request('DELETE', '/api/products/$id');
  }

  // ---------- Sales ----------

  Future<Sale> createSale(List<CartItem> items, {String? idempotencyKey}) async {
    final data = await _request(
      'POST',
      '/api/sales',
      body: {'items': items.map((item) => item.toSaleItemJson()).toList()},
      headers: {
        if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
      },
    );
    return Sale.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<List<Sale>> fetchSales({
    String? status,
    String? dateFrom,
    String? dateTo,
    String? folio,
    int limit = 50,
  }) async {
    final data = await _request('GET', '/api/sales', query: {
      if (status != null) 'status': status,
      if (dateFrom != null) 'date_from': dateFrom,
      if (dateTo != null) 'date_to': dateTo,
      if (folio != null) 'folio': folio,
      'limit': '$limit',
    });
    return (data as List)
        .whereType<Map>()
        .map((e) => Sale.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<Sale> fetchSale(int id) async {
    final data = await _request('GET', '/api/sales/$id');
    return Sale.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<Receipt> fetchReceipt(int saleId) async {
    final data = await _request('GET', '/api/sales/$saleId/receipt');
    return Receipt.fromJson((data as Map).cast<String, dynamic>());
  }

  // ---------- Payments / CoDi ----------

  Future<PaymentRecord> createPayment(int saleId, {String? idempotencyKey}) async {
    final data = await _request(
      'POST',
      '/api/payments',
      body: {'sale_id': saleId},
      headers: {
        if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
      },
      timeoutSeconds: 30,
    );
    return PaymentRecord.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<PaymentRecord> fetchPayment(int id) async {
    final data = await _request('GET', '/api/payments/$id', timeoutSeconds: 25);
    return PaymentRecord.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<PaymentRecord> cancelPayment(int id) async {
    final data = await _request('POST', '/api/payments/$id/cancel');
    return PaymentRecord.fromJson((data as Map).cast<String, dynamic>());
  }

  /// Only works when the backend runs with PEY_MOCK=true.
  Future<PaymentRecord> simulatePaid(
    int id, {
    int? amountCents,
    String currency = 'MXN',
  }) async {
    final data = await _request('POST', '/api/payments/$id/simulate-paid', body: {
      if (amountCents != null) 'amount_cents': amountCents,
      'currency': currency,
      'status': 'PAID',
    });
    return PaymentRecord.fromJson((data as Map).cast<String, dynamic>());
  }

  // ---------- Dashboard ----------

  Future<DashboardData> fetchDashboardToday() async {
    final data = await _request('GET', '/api/dashboard/today');
    return DashboardData.fromJson((data as Map).cast<String, dynamic>());
  }

  Future<DashboardData> fetchDashboardSummary({int days = 7}) async {
    final data = await _request('GET', '/api/dashboard/summary', query: {'days': '$days'});
    return DashboardData.fromJson((data as Map).cast<String, dynamic>());
  }
}
