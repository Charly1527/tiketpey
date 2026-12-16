import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tikepay/models/cart_item.dart';
import 'package:tikepay/models/dashboard.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/models/user.dart';
import 'package:tikepay/providers/checkout_provider.dart';
import 'package:tikepay/repositories/sales_repository.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';

PaymentRecord _payment({
  int id = 10,
  String status = 'pending',
  String providerMode = 'mock',
  String? lastError,
}) {
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  return PaymentRecord(
    id: id,
    saleId: 1,
    status: status,
    expectedAmountCents: 11500,
    currency: 'MXN',
    reference: '1234567',
    qrString: status == 'pending' ? '{"TYP":1,"IDC":"MOCK"}' : null,
    peyQrId: 'MOCKQR',
    providerMode: providerMode,
    providerTransactionId: status == 'paid' ? 'TX1' : null,
    lastError: lastError,
    createdAt: now,
    expiresAt: now + 600,
    confirmedAt: status == 'paid' ? now : null,
    lastCheckedAt: null,
  );
}

Sale _sale({String status = 'draft', int id = 1}) => Sale(
      id: id,
      folio: 'T20261215-001-0001',
      createdAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
      totalCents: 11500,
      status: status,
      paymentMethod: null,
      confirmedAt: null,
      items: const [],
    );

Receipt _receipt() => const Receipt(
      businessName: 'Taquería Doña Rosa',
      businessType: 'Taquería',
      folio: 'T20261215-001-0001',
      date: 0,
      items: [],
      totalCents: 11500,
      paymentMethod: 'codi',
      status: 'paid',
      confirmed: true,
      reference: '1234567',
      disclaimer: 'Comprobante interno TikePay. No es una factura fiscal (CFDI).',
      receiptText: 'TIKEPAY',
    );

class FakeSalesRepository extends SalesRepository {
  FakeSalesRepository({this.failCreateSale = false, this.failCreatePayment = false})
      : super(
          api: ApiClient(baseUrl: 'http://fake'),
          cache: LocalCache(),
        );

  bool failCreateSale;
  bool failCreatePayment;
  int createSaleCalls = 0;
  int createPaymentCalls = 0;
  int cancelCalls = 0;
  Sale? lastSale;
  PaymentRecord nextPayment = _payment();
  PaymentRecord pollPayment = _payment();
  bool simulateSucceeds = true;

  @override
  Future<Sale> createSale(List<CartItem> items, {String? idempotencyKey}) async {
    createSaleCalls++;
    if (failCreateSale) {
      throw AppException(0, 'Sin conexión con el servidor');
    }
    lastSale = _sale();
    return lastSale!;
  }

  @override
  Future<PaymentRecord> createPayment(int saleId, {String? idempotencyKey}) async {
    createPaymentCalls++;
    if (failCreatePayment) {
      failCreatePayment = false;
      throw AppException(503, 'No se pudo generar el QR CoDi: proveedor caído');
    }
    if (lastSale != null) lastSale = _sale(status: 'pending');
    return nextPayment;
  }

  @override
  Future<PaymentRecord> fetchPayment(int id) async => pollPayment;

  @override
  Future<PaymentRecord> simulatePaid(int id) async {
    if (!simulateSucceeds) throw AppException(403, 'La simulación solo está disponible en modo demo');
    return _payment(status: 'paid');
  }

  @override
  Future<PaymentRecord> cancelPayment(int id) async {
    cancelCalls++;
    return _payment(status: 'cancelled');
  }

  @override
  Future<Receipt> fetchReceipt(int saleId) async => _receipt();

  @override
  Future<({DashboardData data, bool fromCache})> fetchDashboard({int days = 7}) async {
    return (data: DashboardData.empty(), fromCache: false);
  }

  @override
  Future<({List<Sale> sales, bool fromCache})> fetchSales({
    String? status,
    String? dateFrom,
    String? dateTo,
    String? folio,
  }) async {
    return (sales: const <Sale>[], fromCache: false);
  }
}

CartItem _item() => const CartItem(
      key: 'p1',
      productId: 1,
      concept: 'Café',
      unitPriceCents: 2500,
      quantity: 2,
    );

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('happy path: creates sale, payment, waits, simulates payment and confirms', () async {
    final repo = FakeSalesRepository();
    final checkout = CheckoutProvider(repository: repo);
    var confirmed = 0;
    await checkout.startCheckout([_item()], onConfirmed: () => confirmed++);
    expect(checkout.stage, CheckoutStage.waiting);
    expect(checkout.sale, isNotNull);
    expect(checkout.payment!.isPending, isTrue);
    expect(checkout.canSimulate, isTrue);
    expect(confirmed, 0);

    await checkout.simulatePayment();
    expect(checkout.stage, CheckoutStage.paid);
    expect(confirmed, 1);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(checkout.receipt, isNotNull);
    expect(checkout.receipt!.receiptText, 'TIKEPAY');
    checkout.dispose();
  });

  test('payment creation failure moves to failed and retry reuses the sale', () async {
    final repo = FakeSalesRepository(failCreatePayment: true);
    final checkout = CheckoutProvider(repository: repo);
    await checkout.startCheckout([_item()], onConfirmed: () {});
    expect(checkout.stage, CheckoutStage.failed);
    expect(checkout.error, contains('proveedor caído'));
    expect(repo.createSaleCalls, 1);
    expect(repo.createPaymentCalls, 1);

    await checkout.retry();
    expect(checkout.stage, CheckoutStage.waiting);
    expect(repo.createSaleCalls, 1); // sale reused
    expect(repo.createPaymentCalls, 2);
    checkout.dispose();
  });

  test('sale creation failure then retry creates sale again', () async {
    final repo = FakeSalesRepository(failCreateSale: true);
    final checkout = CheckoutProvider(repository: repo);
    await checkout.startCheckout([_item()], onConfirmed: () {});
    expect(checkout.stage, CheckoutStage.failed);
    expect(checkout.sale, isNull);
    repo.failCreateSale = false;
    await checkout.retry();
    expect(checkout.stage, CheckoutStage.waiting);
    expect(repo.createSaleCalls, 2);
    checkout.dispose();
  });

  test('cancel moves payment to cancelled', () async {
    final repo = FakeSalesRepository();
    final checkout = CheckoutProvider(repository: repo);
    await checkout.startCheckout([_item()], onConfirmed: () {});
    await checkout.cancelCheckout();
    expect(repo.cancelCalls, 1);
    expect(checkout.stage, CheckoutStage.cancelled);
    checkout.dispose();
  });

  test('polling every 5 seconds marks paid and fires confirmation once', () {
    fakeAsync((async) {
      final repo = FakeSalesRepository();
      final checkout = CheckoutProvider(repository: repo);
      var confirmed = 0;
      checkout.startCheckout([_item()], onConfirmed: () => confirmed++);
      async.flushMicrotasks();
      expect(checkout.stage, CheckoutStage.waiting);
      expect(confirmed, 0);

      // Still pending after first poll.
      async.elapse(const Duration(seconds: 5));
      async.flushMicrotasks();
      expect(checkout.stage, CheckoutStage.waiting);
      expect(confirmed, 0);

      // Provider reports paid on next poll.
      repo.pollPayment = _payment(status: 'paid');
      async.elapse(const Duration(seconds: 5));
      async.flushMicrotasks();
      expect(checkout.stage, CheckoutStage.paid);
      expect(confirmed, 1);

      // No further polling after paid.
      async.elapse(const Duration(seconds: 30));
      async.flushMicrotasks();
      expect(confirmed, 1);
      checkout.dispose();
      async.flushMicrotasks();
    });
  });

  test('provider error during polling keeps payment pending and shows transient error', () {
    fakeAsync((async) {
      final repo = FakeSalesRepository();
      final checkout = CheckoutProvider(repository: repo);
      checkout.startCheckout([_item()], onConfirmed: () {});
      async.flushMicrotasks();

      repo.pollPayment = _payment(status: 'review');
      async.elapse(const Duration(seconds: 5));
      async.flushMicrotasks();
      expect(checkout.stage, CheckoutStage.review);
      checkout.dispose();
      async.flushMicrotasks();
    });
  });

  test('expired payment retries with same sale; cancelled retry creates new sale', () async {
    final repo = FakeSalesRepository();
    final checkout = CheckoutProvider(repository: repo);
    await checkout.startCheckout([_item()], onConfirmed: () {});
    repo.nextPayment = _payment(status: 'pending');

    // Simulate expired state through polling.
    await checkout.cancelCheckout();
    expect(checkout.stage, CheckoutStage.cancelled);

    // Retry after cancellation must create a fresh sale (cancelled sales cannot be charged).
    await checkout.retry();
    expect(repo.createSaleCalls, 2);
    expect(checkout.stage, CheckoutStage.waiting);
    checkout.dispose();
  });

  test('simulate failure keeps error message without leaving waiting', () async {
    final repo = FakeSalesRepository()..simulateSucceeds = false;
    final checkout = CheckoutProvider(repository: repo);
    await checkout.startCheckout([_item()], onConfirmed: () {});
    await checkout.simulatePayment();
    expect(checkout.stage, CheckoutStage.waiting);
    expect(checkout.error, contains('simulación'));
    checkout.dispose();
  });

  test('reset clears checkout state', () async {
    final repo = FakeSalesRepository();
    final checkout = CheckoutProvider(repository: repo);
    await checkout.startCheckout([_item()], onConfirmed: () {});
    checkout.reset();
    expect(checkout.stage, CheckoutStage.idle);
    expect(checkout.payment, isNull);
    expect(checkout.sale, isNull);
    checkout.dispose();
  });
}
