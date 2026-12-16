import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tikepay/providers/catalog_provider.dart';
import 'package:tikepay/providers/dashboard_provider.dart';
import 'package:tikepay/providers/pos_provider.dart';
import 'package:tikepay/providers/sales_provider.dart';
import 'package:tikepay/providers/session_provider.dart';
import 'package:tikepay/screens/home_screen.dart';
import 'package:tikepay/screens/products_screen.dart';
import 'package:tikepay/screens/sales_screen.dart';
import 'package:tikepay/screens/settings_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  int _index = 0;
  Timer? _healthTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
    _healthTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) {
        if (mounted) {
          unawaited(context.read<SessionProvider>().refreshHealth());
        }
      },
    );
  }

  void _bootstrap() {
    if (!mounted) return;
    final catalog = context.read<CatalogProvider>();
    final pos = context.read<PosProvider>();
    final dashboard = context.read<DashboardProvider>();
    final sales = context.read<SalesProvider>();
    pos.restoreDraft();
    catalog.load();
    dashboard.load();
    sales.load();
  }

  @override
  void dispose() {
    _healthTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          HomeScreen(),
          SalesScreen(),
          ProductsScreen(),
          SettingsScreen(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.point_of_sale_outlined),
            selectedIcon: Icon(Icons.point_of_sale_rounded),
            label: 'Inicio',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Ventas',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2_rounded),
            label: 'Productos',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Configuración',
          ),
        ],
      ),
    );
  }
}
