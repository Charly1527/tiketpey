import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tikepay/core/config.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/models/user.dart';
import 'package:tikepay/repositories/auth_repository.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';
import 'package:tikepay/services/token_store.dart';

enum SessionStatus { loading, unauthenticated, authenticated }

class SessionProvider extends ChangeNotifier {
  final ApiClient api;
  final LocalCache cache;
  final TokenStore tokenStore;
  late final AuthRepository _repository;

  SessionStatus _status = SessionStatus.loading;
  AuthSession? _session;
  HealthInfo? _health;
  bool _online = false;
  bool _checkingHealth = false;
  bool _usingCachedSession = false;
  bool _refreshing = false;
  final List<VoidCallback> _resetCallbacks = [];

  SessionProvider({
    required this.api,
    required this.cache,
    required this.tokenStore,
  }) {
    _repository = AuthRepository(api: api, cache: cache, tokenStore: tokenStore);
  }

  SessionStatus get status => _status;
  AuthSession? get session => _session;
  HealthInfo? get health => _health;
  bool get online => _online;
  bool get checkingHealth => _checkingHealth;
  bool get usingCachedSession => _usingCachedSession;
  String get backendUrl => api.baseUrl;
  bool get isMockProvider => _health?.isMock ?? false;

  void addResetCallback(VoidCallback callback) => _resetCallbacks.add(callback);

  void _notifyReset() {
    for (final callback in List<VoidCallback>.of(_resetCallbacks)) {
      callback();
    }
  }

  /// Loads local session metadata without blocking on the network.
  Future<void> initialize() async {
    try {
      final savedUrl = await cache.loadBackendUrl();
      if (savedUrl != null && savedUrl.trim().isNotEmpty) {
        api.baseUrl = AppConfig.normalizeBackendUrl(savedUrl);
      }
      final cached = await _repository.loadCachedSession();
      if (cached != null) {
        _session = cached;
        _status = SessionStatus.authenticated;
        _usingCachedSession = true;
      } else {
        _status = SessionStatus.unauthenticated;
      }
    } catch (_) {
      _status = SessionStatus.unauthenticated;
    }
    notifyListeners();
    if (_status == SessionStatus.authenticated) {
      unawaited(refreshSession());
      unawaited(refreshHealth());
    } else {
      unawaited(refreshHealth());
    }
  }

  Future<void> refreshSession() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      final fresh = await _repository.refreshSession();
      if (fresh == null) {
        // Token invalid/expired: drop local session.
        _session = null;
        _status = SessionStatus.unauthenticated;
        _usingCachedSession = false;
        _notifyReset();
      } else {
        _session = fresh;
        _status = SessionStatus.authenticated;
        _usingCachedSession = false;
        _online = true;
      }
    } on AppException catch (e) {
      if (e.statusCode == 0) {
        // Offline: keep cached session for local POS use.
        _online = false;
        _usingCachedSession = true;
      }
    } catch (_) {
      _online = false;
    } finally {
      _refreshing = false;
      notifyListeners();
    }
  }

  Future<void> login({required String email, required String password}) async {
    final session = await _repository.login(email: email, password: password);
    _applySession(session);
  }

  Future<void> register({
    required String businessName,
    required String businessType,
    required String name,
    required String email,
    required String password,
  }) async {
    final session = await _repository.register(
      businessName: businessName,
      businessType: businessType,
      name: name,
      email: email,
      password: password,
    );
    _applySession(session);
  }

  void _applySession(AuthSession session) {
    _notifyReset();
    _session = session;
    _status = SessionStatus.authenticated;
    _usingCachedSession = false;
    _online = true;
    notifyListeners();
    unawaited(refreshHealth());
  }

  Future<void> logout() async {
    await _repository.clearLocal();
    _session = null;
    _status = SessionStatus.unauthenticated;
    _health = null;
    _usingCachedSession = false;
    _notifyReset();
    notifyListeners();
  }

  Future<void> updateBusiness({String? name, String? businessType}) async {
    final current = _session;
    if (current == null) return;
    final updated = await _repository.updateBusiness(name: name, businessType: businessType);
    _session = current.copyWith(business: updated);
    await _repository.saveBusinessMeta(_session!.user, updated);
    notifyListeners();
  }

  Future<void> changeBackendUrl(String input) async {
    final normalized = AppConfig.normalizeBackendUrl(input);
    if (normalized == api.baseUrl) return;
    await cache.saveBackendUrl(normalized);
    api.baseUrl = normalized;
    await _repository.clearLocal();
    _session = null;
    _status = SessionStatus.unauthenticated;
    _health = null;
    _online = false;
    _usingCachedSession = false;
    _notifyReset();
    notifyListeners();
    unawaited(refreshHealth());
  }

  Future<void> refreshHealth() async {
    if (_checkingHealth) return;
    _checkingHealth = true;
    try {
      final health = await api.fetchHealth();
      _health = health;
      _online = true;
    } catch (_) {
      _online = false;
    } finally {
      _checkingHealth = false;
      notifyListeners();
    }
  }
}
