import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tikepay/core/config.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/models/sale.dart';
import 'package:tikepay/providers/session_provider.dart';
import 'package:tikepay/widgets/brand_logo.dart';

enum _AuthMode { welcome, login, register }

class AuthFlowScreen extends StatefulWidget {
  const AuthFlowScreen({super.key});

  @override
  State<AuthFlowScreen> createState() => _AuthFlowScreenState();
}

class _AuthFlowScreenState extends State<AuthFlowScreen> {
  _AuthMode _mode = _AuthMode.welcome;
  final _loginKey = GlobalKey<FormState>();
  final _registerKey = GlobalKey<FormState>();
  final _loginEmail = TextEditingController();
  final _loginPassword = TextEditingController();
  final _businessName = TextEditingController();
  final _ownerName = TextEditingController();
  final _registerEmail = TextEditingController();
  final _registerPassword = TextEditingController();
  String _businessType = 'Taquería';
  bool _obscureLogin = true;
  bool _obscureRegister = true;
  bool _submitting = false;
  String? _error;

  static const _businessTypes = [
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
  void dispose() {
    _loginEmail.dispose();
    _loginPassword.dispose();
    _businessName.dispose();
    _ownerName.dispose();
    _registerEmail.dispose();
    _registerPassword.dispose();
    super.dispose();
  }

  void _switchMode(_AuthMode mode) {
    setState(() {
      _mode = mode;
      _error = null;
    });
  }

  Future<void> _submitLogin() async {
    if (!_loginKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<SessionProvider>().login(
            email: _loginEmail.text.trim(),
            password: _loginPassword.text,
          );
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo iniciar sesión.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _submitRegister() async {
    if (!_registerKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<SessionProvider>().register(
            businessName: _businessName.text.trim(),
            businessType: _businessType,
            name: _ownerName.text.trim(),
            email: _registerEmail.text.trim(),
            password: _registerPassword.text,
          );
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo crear la cuenta.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openBackendDialog() async {
    final session = context.read<SessionProvider>();
    final controller = TextEditingController(text: session.backendUrl);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Servidor TikePay'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'URL del backend (API REST). En producción debe usar HTTPS.',
              style: TextStyle(fontSize: 13, color: TikeColors.slate),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'URL del backend',
                hintText: 'https://tikepay.ssjcro.fun/',
                prefixIcon: Icon(Icons.cloud_outlined),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Emulador Android: ${AppConfig.defaultBackendUrl}',
              style: const TextStyle(fontSize: 11, color: TikeColors.slate),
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
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    session.online
                        ? 'Conectado a ${session.backendUrl}'
                        : 'URL guardada: ${session.backendUrl}. No se pudo conectar aún.',
                  ),
                ),
              );
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionProvider>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const BrandLogo(size: 36),
                      TextButton.icon(
                        onPressed: _openBackendDialog,
                        icon: const Icon(Icons.dns_outlined, size: 16),
                        label: Text(
                          session.online ? 'Servidor' : 'Configurar servidor',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: switch (_mode) {
                      _AuthMode.welcome => _buildWelcome(session),
                      _AuthMode.login => _buildLogin(),
                      _AuthMode.register => _buildRegister(),
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWelcome(SessionProvider session) {
    return Column(
      key: const ValueKey('welcome'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: const LinearGradient(
              colors: [TikeColors.navy, Color(0xFF1E293B)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: TikeColors.navy.withValues(alpha: 0.22),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [TikeColors.emerald, TikeColors.darkEmerald],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Icon(Icons.mic_rounded, color: Colors.white, size: 30),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dicta, suma',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          'y cobra.',
                          style: TextStyle(
                            color: TikeColors.emerald,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Tu nota de papel ahora es un punto de venta inteligente. Habla, TikePay calcula y tú cobras con CoDi.',
                style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 14, height: 1.45),
              ),
              const SizedBox(height: 18),
              _FeatureRow(
                icon: Icons.mic_none_rounded,
                title: 'DICTA',
                description: '“Dos cafés, tres conchas y un agua.”',
              ),
              _FeatureRow(
                icon: Icons.calculate_outlined,
                title: 'SUMA',
                description: 'Nota digital y total automático al instante.',
              ),
              _FeatureRow(
                icon: Icons.qr_code_2_rounded,
                title: 'COBRA',
                description: 'QR CoDi real con Pey y verificación del pago.',
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        ElevatedButton.icon(
          key: const Key('go_register'),
          onPressed: _submitting ? null : () => _switchMode(_AuthMode.register),
          icon: const Icon(Icons.storefront_rounded),
          label: const Text('Crear mi negocio'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          key: const Key('go_login'),
          onPressed: _submitting ? null : () => _switchMode(_AuthMode.login),
          child: const Text('Ya tengo cuenta'),
        ),
        const SizedBox(height: 14),
        if (session.health != null && session.health!.isMock)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Row(
              children: [
                Icon(Icons.science_outlined, size: 18, color: Color(0xFF92400E)),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Backend en modo demostración (PEY_MOCK): los pagos son simulados, no se usa la API real de Pey.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF92400E), height: 1.35),
                  ),
                ),
              ],
            ),
          ),
        if (session.health != null && session.health!.isMock) const SizedBox(height: 10),
        Text(
          session.online
              ? 'Backend conectado: ${session.backendUrl}'
              : 'Backend sin conexión: ${session.backendUrl}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: TikeColors.slate),
        ),
        const SizedBox(height: 6),
        const Text(
          'Hecho para micro y pequeños comercios de México.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 11, color: TikeColors.slate),
        ),
      ],
    );
  }

  Widget _buildErrorBanner() {
    if (_error == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: TikeColors.danger, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: const TextStyle(color: TikeColors.danger, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogin() {
    return Card(
      key: const ValueKey('login'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _loginKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Iniciar sesión',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: TikeColors.navy),
              ),
              const SizedBox(height: 4),
              const Text(
                'Entra para continuar con tus ventas.',
                style: TextStyle(fontSize: 13, color: TikeColors.slate),
              ),
              const SizedBox(height: 18),
              _buildErrorBanner(),
              TextFormField(
                key: const Key('login_email'),
                controller: _loginEmail,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty || !text.contains('@')) {
                    return 'Escribe un correo válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('login_password'),
                controller: _loginPassword,
                obscureText: _obscureLogin,
                decoration: InputDecoration(
                  labelText: 'Contraseña',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscureLogin = !_obscureLogin),
                    icon: Icon(
                      _obscureLogin ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) =>
                    (value == null || value.isEmpty) ? 'Escribe tu contraseña' : null,
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                key: const Key('login_submit'),
                onPressed: _submitting ? null : _submitLogin,
                child: _submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : const Text('Entrar'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _submitting ? null : () => _switchMode(_AuthMode.register),
                child: const Text('¿No tienes cuenta? Crea tu negocio'),
              ),
              TextButton(
                onPressed: _submitting ? null : () => _switchMode(_AuthMode.welcome),
                child: const Text('Volver'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRegister() {
    return Card(
      key: const ValueKey('register'),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _registerKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Crea tu negocio',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: TikeColors.navy),
              ),
              const SizedBox(height: 4),
              const Text(
                'Incluimos un catálogo inicial editable de 9 productos.',
                style: TextStyle(fontSize: 13, color: TikeColors.slate),
              ),
              const SizedBox(height: 18),
              _buildErrorBanner(),
              TextFormField(
                key: const Key('register_business'),
                controller: _businessName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre del negocio',
                  prefixIcon: Icon(Icons.storefront_outlined),
                ),
                validator: (value) =>
                    (value == null || value.trim().length < 2) ? 'Escribe el nombre del negocio' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const Key('register_type'),
                isExpanded: true,
                initialValue: _businessType,
                items: _businessTypes
                    .map((type) => DropdownMenuItem(value: type, child: Text(type)))
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _businessType = value);
                },
                decoration: const InputDecoration(
                  labelText: 'Tipo de negocio',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('register_owner'),
                controller: _ownerName,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Tu nombre',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (value) =>
                    (value == null || value.trim().length < 2) ? 'Escribe tu nombre' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('register_email'),
                controller: _registerEmail,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Correo electrónico',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty || !text.contains('@') || !text.contains('.')) {
                    return 'Escribe un correo válido';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('register_password'),
                controller: _registerPassword,
                obscureText: _obscureRegister,
                decoration: InputDecoration(
                  labelText: 'Contraseña (mínimo 8 caracteres)',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: IconButton(
                    onPressed: () => setState(() => _obscureRegister = !_obscureRegister),
                    icon: Icon(
                      _obscureRegister ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                validator: (value) =>
                    (value == null || value.length < 8) ? 'Usa al menos 8 caracteres' : null,
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                key: const Key('register_submit'),
                onPressed: _submitting ? null : _submitRegister,
                child: _submitting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white),
                      )
                    : const Text('Crear cuenta'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _submitting ? null : () => _switchMode(_AuthMode.login),
                child: const Text('Ya tengo cuenta'),
              ),
              TextButton(
                onPressed: _submitting ? null : () => _switchMode(_AuthMode.welcome),
                child: const Text('Volver'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;

  const _FeatureRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: TikeColors.emerald, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: TikeColors.emerald,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    letterSpacing: 1.2,
                  ),
                ),
                Text(
                  description,
                  style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
