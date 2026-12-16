import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:tikepay/models/cart_item.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/repositories/sales_repository.dart';

enum CheckoutStage {
  idle,
  creatingSale,
  creatingPayment,
  waiting,
  paid,
  expired,
  cancelled,
  failed,
  review,
}

/// Coordinates sale creation, CoDi QR generation and 5-second polling.
class CheckoutProvider extends ChangeNotifier {
  final SalesRepository repository;

  CheckoutStage _stage = CheckoutStage.idle;
  Sale? _sale;
  PaymentRecord? _payment;
  Receipt? _receipt;
  String? _error;
  String? _transientError;
  bool _simulating = false;
  bool _cancelling = false;
  bool _disposed = false;
  bool _confirmationHandled = false;
  bool _pollInFlight = false;
  Timer? _timer;

  List<CartItem> _lastItems = [];
  VoidCallback? _onConfirmed;

  CheckoutProvider({required this.repository});

  CheckoutStage get stage => _stage;
  Sale? get sale => _sale;
  PaymentRecord? get payment => _payment;
  Receipt? get receipt => _receipt;
  String? get error => _error;
  String? get transientError => _transientError;
  bool get simulating => _simulating;
  bool get cancelling => _cancelling;

  bool get isActive =>
      _stage == CheckoutStage.creatingSale ||
      _stage == CheckoutStage.creatingPayment ||
      _stage == CheckoutStage.waiting;

  bool get isWaiting => _stage == CheckoutStage.waiting;
  bool get canSimulate =>
      _stage == CheckoutStage.waiting && (_payment?.isMock ?? false);
  bool get isTerminal =>
      _stage == CheckoutStage.paid ||
      _stage == CheckoutStage.expired ||
      _stage == CheckoutStage.cancelled ||
      _stage == CheckoutStage.failed ||
      _stage == CheckoutStage.review;

  String _newIdempotencyKey() {
    final random = Random.secure();
    final suffix = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return 'checkout-${DateTime.now().microsecondsSinceEpoch}-$suffix';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _startTimer() {
    _stopTimer();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _poll());
  }

  /// Creates a sale and its CoDi payment, then starts polling every 5 seconds.
  Future<void> startCheckout(
    List<CartItem> items, {
    required VoidCallback onConfirmed,
  }) async {
    if (items.isEmpty) return;
    _stopTimer();
    _lastItems = List<CartItem>.from(items);
    _onConfirmed = onConfirmed;
    _confirmationHandled = false;
    _sale = null;
    _payment = null;
    _receipt = null;
    _error = null;
    _transientError = null;
    _stage = CheckoutStage.creatingSale;
    _notify();

    try {
      final key = _newIdempotencyKey();
      final sale = await repository.createSale(items);
      _sale = sale;
      _stage = CheckoutStage.creatingPayment;
      _notify();
      await _createPayment(sale.id, key);
    } on AppException catch (e) {
      _error = e.message;
      _stage = CheckoutStage.failed;
      _notify();
    } catch (_) {
      _error = 'No se pudo iniciar el cobro. Intenta de nuevo.';
      _stage = CheckoutStage.failed;
      _notify();
    }
  }

  Future<void> _createPayment(int saleId, String key) async {
    try {
      final payment = await repository.createPayment(saleId, idempotencyKey: key);
      _handlePayment(payment);
    } on AppException catch (e) {
      _error = e.message;
      _stage = CheckoutStage.failed;
      _notify();
    } catch (_) {
      _error = 'No se pudo generar el QR CoDi. Intenta de nuevo.';
      _stage = CheckoutStage.failed;
      _notify();
    }
  }

  void _handlePayment(PaymentRecord payment) {
    _payment = payment;
    _transientError = null;
    switch (payment.status) {
      case 'pending':
        _stage = CheckoutStage.waiting;
        _error = null;
        _startTimer();
        break;
      case 'paid':
        _stage = CheckoutStage.paid;
        _error = null;
        _stopTimer();
        _handleConfirmed();
        unawaited(_loadReceipt(payment.saleId));
        break;
      case 'expired':
        _stage = CheckoutStage.expired;
        _stopTimer();
        break;
      case 'cancelled':
        _stage = CheckoutStage.cancelled;
        _stopTimer();
        break;
      case 'review':
        _stage = CheckoutStage.review;
        _stopTimer();
        break;
      case 'failed':
        _stage = CheckoutStage.failed;
        _error = payment.lastError ?? 'El cobro no pudo generarse.';
        _stopTimer();
        break;
      default:
        _stage = CheckoutStage.waiting;
        _startTimer();
    }
    _notify();
  }

  void _handleConfirmed() {
    if (_confirmationHandled) return;
    _confirmationHandled = true;
    final callback = _onConfirmed;
    if (callback != null) {
      try {
        callback();
      } catch (_) {
        // Confirmation callback failures must not break the payment flow.
      }
    }
  }

  Future<void> _loadReceipt(int saleId) async {
    try {
      final receipt = await repository.fetchReceipt(saleId);
      _receipt = receipt;
      _notify();
    } catch (_) {
      // Receipt can be retried from history; payment remains confirmed.
    }
  }

  Future<void> _poll() async {
    final current = _payment;
    if (_pollInFlight || current == null || _stage != CheckoutStage.waiting) return;
    _pollInFlight = true;
    try {
      final payment = await repository.fetchPayment(current.id);
      if (_disposed) return;
      _handlePayment(payment);
    } on AppException catch (e) {
      _transientError = e.message;
      _notify();
    } catch (_) {
      _transientError = 'No se pudo consultar el estado del cobro. Reintentando…';
      _notify();
    } finally {
      _pollInFlight = false;
    }
  }

  Future<void> simulatePayment() async {
    final current = _payment;
    if (current == null || _simulating) return;
    _simulating = true;
    _error = null;
    _notify();
    try {
      final payment = await repository.simulatePaid(current.id);
      _handlePayment(payment);
    } on AppException catch (e) {
      _error = e.message;
      _notify();
    } catch (_) {
      _error = 'No se pudo simular el pago.';
      _notify();
    } finally {
      _simulating = false;
      _notify();
    }
  }

  Future<void> cancelCheckout() async {
    final current = _payment;
    if (current == null || _cancelling) return;
    if (_stage != CheckoutStage.waiting && _stage != CheckoutStage.creatingPayment) {
      reset();
      return;
    }
    _cancelling = true;
    _notify();
    try {
      final payment = await repository.cancelPayment(current.id);
      _handlePayment(payment);
    } on AppException catch (e) {
      _error = e.message;
      _notify();
    } catch (_) {
      _error = 'No se pudo cancelar el cobro.';
      _notify();
    } finally {
      _cancelling = false;
      _notify();
    }
  }

  /// Retries a failed/expired payment, reusing the sale unless it was cancelled.
  Future<void> retry() async {
    _error = null;
    _transientError = null;
    final sale = _sale;
    if (sale != null &&
        _stage != CheckoutStage.cancelled &&
        sale.status != 'paid' &&
        sale.status != 'cancelled') {
      _confirmationHandled = false;
      _stage = CheckoutStage.creatingPayment;
      _notify();
      await _createPayment(sale.id, _newIdempotencyKey());
      return;
    }
    final items = List<CartItem>.from(_lastItems);
    final callback = _onConfirmed;
    if (items.isEmpty || callback == null) {
      reset();
      return;
    }
    await startCheckout(items, onConfirmed: callback);
  }

  void reset() {
    _stopTimer();
    _stage = CheckoutStage.idle;
    _sale = null;
    _payment = null;
    _receipt = null;
    _error = null;
    _transientError = null;
    _simulating = false;
    _cancelling = false;
    _confirmationHandled = false;
    _lastItems = [];
    _onConfirmed = null;
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTimer();
    super.dispose();
  }
}
