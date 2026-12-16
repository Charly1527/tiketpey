import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/providers/session_provider.dart';
import 'package:tikepay/screens/auth_flow_screen.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';
import 'package:tikepay/services/token_store.dart';

void main() {
  testWidgets('auth flow shows welcome, switches to register and validates fields', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final mockClient = MockClient((request) async {
      if (request.url.path == '/api/health') {
        return http.Response(
          jsonEncode({
            'status': 'ok',
            'app_name': 'TikePay API',
            'app_version': '1.0.0',
            'app_env': 'test',
            'provider_mode': 'mock',
            'provider_ready': true,
            'time': 1,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response(jsonEncode({'detail': 'No encontrado'}), 404);
    });
    final api = ApiClient(baseUrl: 'http://test', httpClient: mockClient);
    final session = SessionProvider(
      api: api,
      cache: LocalCache(),
      tokenStore: MemoryTokenStore(),
    );
    await session.initialize();
    await tester.pumpWidget(
      ChangeNotifierProvider<SessionProvider>.value(
        value: session,
        child: MaterialApp(
          theme: buildTikeTheme(),
          home: const AuthFlowScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Dicta, suma'), findsOneWidget);
    expect(find.text('y cobra.'), findsOneWidget);
    expect(find.byKey(const Key('go_register')), findsOneWidget);
    expect(find.textContaining('PEY_MOCK'), findsOneWidget);

    await tester.tap(find.byKey(const Key('go_register')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('register_business')), findsOneWidget);

    await tester.tap(find.byKey(const Key('register_submit')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe el nombre del negocio'), findsOneWidget);
    expect(find.text('Escribe un correo válido'), findsOneWidget);

    await tester.ensureVisible(find.text('Ya tengo cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ya tengo cuenta'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login_email')), findsOneWidget);
    expect(find.byKey(const Key('login_submit')), findsOneWidget);
  });
}
