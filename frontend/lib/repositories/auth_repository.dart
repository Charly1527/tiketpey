import 'package:tikepay/models/user.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';
import 'package:tikepay/services/token_store.dart';

class AuthRepository {
  final ApiClient api;
  final LocalCache cache;
  final TokenStore tokenStore;

  AuthRepository({required this.api, required this.cache, required this.tokenStore});

  Future<AuthSession?> loadCachedSession() async {
    final token = await tokenStore.read();
    if (token == null || token.isEmpty) return null;
    api.token = token;
    final meta = await cache.loadSessionMeta();
    if (meta == null) return null;
    return AuthSession(token: token, user: meta.user, business: meta.business);
  }

  /// Validates the session with GET /api/auth/me. Returns null if unauthorized.
  Future<AuthSession?> refreshSession() async {
    try {
      final session = await api.fetchMe();
      await _persist(session);
      return session;
    } on AppException catch (e) {
      if (e.statusCode == 401) {
        await clearLocal();
        return null;
      }
      rethrow;
    }
  }

  Future<AuthSession> register({
    required String businessName,
    required String businessType,
    required String name,
    required String email,
    required String password,
  }) async {
    final session = await api.register(
      businessName: businessName,
      businessType: businessType,
      name: name,
      email: email,
      password: password,
    );
    await _persist(session);
    return session;
  }

  Future<AuthSession> login({required String email, required String password}) async {
    final session = await api.login(email: email, password: password);
    await _persist(session);
    return session;
  }

  Future<Business> updateBusiness({String? name, String? businessType}) async {
    return api.updateBusiness(name: name, businessType: businessType);
  }

  Future<void> saveBusinessMeta(AppUser user, Business business) async {
    await cache.saveSessionMeta(user, business);
  }

  Future<void> _persist(AuthSession session) async {
    api.token = session.token;
    await tokenStore.write(session.token);
    await cache.saveSessionMeta(session.user, session.business);
  }

  Future<void> clearLocal() async {
    api.token = null;
    await tokenStore.delete();
    await cache.clearBusinessData();
  }
}
