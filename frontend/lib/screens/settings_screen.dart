import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/providers/session_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _editBusiness(BuildContext context) async {
    final session = context.read<SessionProvider>();
    await showDialog<void>(
      context: context,
      builder: (_) => _BusinessFormDialog(session: session),
    );
  }

  Future<void> _changeBackendUrl(BuildContext context) async {
    final session = context.read<SessionProvider>();
    final controller = TextEditingController(text: session.backendUrl);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cambiar servidor'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Al cambiar la URL se cerrará tu sesión actual. En producción usa HTTPS.',
              style: TextStyle(fontSize: 13, color: TikeColors.slate),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'URL del backend',
                prefixIcon: Icon(Icons.cloud_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
            onPressed: () async {
              final url = controller.text;
              Navigator.of(dialogContext).pop();
              await session.changeBackendUrl(url);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  Future<void> _testConnection(BuildContext context) async {
    final session = context.read<SessionProvider>();
    await session.refreshHealth();
    if (!context.mounted) return;
    final online = context.read<SessionProvider>().online;
    final health = context.read<SessionProvider>().health;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          online
              ? 'Conexión correcta · ${health?.appName ?? 'TikePay API'} v${health?.appVersion ?? ''} · ${health?.isMock == true ? 'modo demo (mock)' : 'Pey real'}'
              : 'No se pudo conectar con ${session.backendUrl}',
        ),
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final session = context.read<SessionProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Cerrar sesión?'),
        content: const Text(
          'Se borrarán los datos locales de este negocio en el dispositivo. Las ventas confirmadas permanecen en el servidor.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: TikeColors.danger,
              minimumSize: const Size(110, 44),
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await session.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    final user = session.session?.user;
    final business = session.session?.business;
    final health = session.health;
    final providerLabel = health == null
        ? 'Desconocido'
        : health.isMock
            ? 'Simulado · modo demostración (PEY_MOCK)'
            : 'Pey real (API CoDi)';

    return Scaffold(
      backgroundColor: TikeColors.background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          children: [
            const Text(
              'Configuración',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: TikeColors.navy),
            ),
            const SizedBox(height: 2),
            const Text(
              'Negocio, conexión y cuenta.',
              style: TextStyle(fontSize: 12, color: TikeColors.slate),
            ),
            const SizedBox(height: 16),
            _sectionCard(
              title: 'Negocio',
              icon: Icons.storefront_outlined,
              children: [
                _row('Nombre', business?.name ?? '—'),
                _row('Tipo', business?.businessType ?? '—'),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _editBusiness(context),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar negocio'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: 'Conexión al backend',
              icon: Icons.dns_outlined,
              children: [
                _row('URL', session.backendUrl),
                _row(
                  'Estado',
                  session.online ? 'En línea' : 'Sin conexión',
                ),
                _row('Modo de cobro', providerLabel),
                if (health != null) _row('Versión API', health.appVersion),
                if (session.usingCachedSession)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text(
                      'Sesión en modo sin conexión: puedes consultar catálogo y borradores guardados. Los cobros requieren conexión.',
                      style: TextStyle(fontSize: 11, color: Color(0xFFB45309)),
                    ),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: session.checkingHealth ? null : () => _testConnection(context),
                        icon: session.checkingHealth
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.wifi_tethering_rounded, size: 18),
                        label: const Text('Probar conexión', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _changeBackendUrl(context),
                        icon: const Icon(Icons.link_rounded, size: 18),
                        label: const Text('Cambiar URL', style: TextStyle(fontSize: 13)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: 'Cuenta',
              icon: Icons.person_outline_rounded,
              children: [
                _row('Nombre', user?.name ?? '—'),
                _row('Correo', user?.email ?? '—'),
                _row('Rol', user?.role == 'owner' ? 'Propietario' : (user?.role ?? '—')),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _logout(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: TikeColors.danger,
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
                  ),
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Cerrar sesión'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              title: 'Acerca de TikePay',
              icon: Icons.info_outline_rounded,
              children: const [
                Text(
                  'Dicta, suma y cobra.',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: TikeColors.navy),
                ),
                SizedBox(height: 8),
                Text(
                  'TikePay digitaliza la nota de papel de micro y pequeños comercios en México: registra ventas por voz o de forma táctil, calcula el total y cobra con QR CoDi mediante Pey.',
                  style: TextStyle(fontSize: 12, color: TikeColors.slate, height: 1.45),
                ),
                SizedBox(height: 10),
                Text(
                  'La API Key de Pey vive únicamente en el backend. La aplicación móvil nunca la solicita ni la almacena.',
                  style: TextStyle(fontSize: 12, color: TikeColors.slate, height: 1.45),
                ),
                SizedBox(height: 10),
                Text(
                  'Los comprobantes son comprobantes internos de TikePay y no constituyen una factura fiscal (CFDI).',
                  style: TextStyle(fontSize: 12, color: TikeColors.slate, height: 1.45),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Center(
              child: Text(
                'TikePay · Prototipo Hackatón México 2026',
                style: TextStyle(fontSize: 11, color: TikeColors.slate),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: TikeColors.navy),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: TikeColors.navy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: const TextStyle(fontSize: 12, color: TikeColors.slate)),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: TikeColors.navy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BusinessFormDialog extends StatefulWidget {
  final SessionProvider session;
  const _BusinessFormDialog({required this.session});

  @override
  State<_BusinessFormDialog> createState() => _BusinessFormDialogState();
}

class _BusinessFormDialogState extends State<_BusinessFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late String _type;
  bool _saving = false;
  String? _error;

  static const _types = [
    'Taquería',
    'Cafetería',
    'Fonda',
    'Tienda de abarrotes',
    'Mercado',
    'Restaurante',
    'Panadería',
    'Comerciante independiente',
    'Otro',
  ];

  @override
  void initState() {
    super.initState();
    final business = widget.session.session?.business;
    _name = TextEditingController(text: business?.name ?? '');
    _type = business?.businessType ?? 'Otro';
    if (!_types.contains(_type)) _type = 'Otro';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.updateBusiness(
        name: _name.text.trim(),
        businessType: _type,
      );
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo guardar el negocio.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar negocio'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_error != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEE2E2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(fontSize: 12, color: TikeColors.danger),
                  ),
                ),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del negocio',
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
                validator: (value) =>
                    (value == null || value.trim().length < 2) ? 'Escribe el nombre' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _type,
                items: _types
                    .map((type) => DropdownMenuItem(value: type, child: Text(type)))
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _type = value);
                },
                decoration: const InputDecoration(
                  labelText: 'Tipo de negocio',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Guardar'),
        ),
      ],
    );
  }
}
