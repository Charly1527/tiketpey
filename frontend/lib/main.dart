import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tikepay/core/config.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/providers/catalog_provider.dart';
import 'package:tikepay/providers/checkout_provider.dart';
import 'package:tikepay/providers/dashboard_provider.dart';
import 'package:tikepay/providers/pos_provider.dart';
import 'package:tikepay/providers/sales_provider.dart';
import 'package:tikepay/providers/session_provider.dart';
import 'package:tikepay/repositories/catalog_repository.dart';
import 'package:tikepay/repositories/sales_repository.dart';
import 'package:tikepay/screens/auth_flow_screen.dart';
import 'package:tikepay/screens/shell_screen.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/services/local_cache.dart';
import 'package:tikepay/services/token_store.dart';
import 'package:tikepay/widgets/brand_logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final api = ApiClient(baseUrl: AppConfig.defaultBackendUrl);
  final cache = LocalCache();
  final tokenStore = SecureTokenStore();

  final session = SessionProvider(api: api, cache: cache, tokenStore: tokenStore);
  final catalog = CatalogProvider(
    repository: CatalogRepository(api: api, cache: cache),
  );
  final pos = PosProvider(catalog: catalog, cache: cache);
  final salesRepository = SalesRepository(api: api, cache: cache);
  final dashboard = DashboardProvider(repository: salesRepository);
  final sales = SalesProvider(repository: salesRepository);
  final checkout = CheckoutProvider(repository: salesRepository);

  // Clear in-memory business data whenever the session changes.
  session.addResetCallback(() {
    catalog.clear();
    pos.clear();
    dashboard.clear();
    sales.clear();
    checkout.reset();
  });

  await session.initialize();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<SessionProvider>.value(value: session),
        ChangeNotifierProvider<CatalogProvider>.value(value: catalog),
        ChangeNotifierProvider<PosProvider>.value(value: pos),
        ChangeNotifierProvider<DashboardProvider>.value(value: dashboard),
        ChangeNotifierProvider<SalesProvider>.value(value: sales),
        ChangeNotifierProvider<CheckoutProvider>.value(value: checkout),
      ],
      child: const TikePayApp(),
    ),
  );
}

class TikePayApp extends StatelessWidget {
  const TikePayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: buildTikeTheme(),
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final status = context.select<SessionProvider, SessionStatus>(
      (provider) => provider.status,
    );
    switch (status) {
      case SessionStatus.loading:
        return const _SplashScreen();
      case SessionStatus.unauthenticated:
        return const AuthFlowScreen();
      case SessionStatus.authenticated:
        return const ShellScreen();
    }
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: TikeColors.navy,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandLogo(size: 56, textColor: Colors.white, showSlogan: true),
            const SizedBox(height: 26),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.6, color: TikeColors.emerald),
            ),
          ],
        ),
      ),
    );
  }
}
