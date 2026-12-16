import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:tikepay/core/theme.dart';
import 'package:tikepay/core/utils/money.dart';
import 'package:tikepay/models/product.dart';
import 'package:tikepay/providers/catalog_provider.dart';
import 'package:tikepay/services/api_client.dart';
import 'package:tikepay/widgets/empty_state.dart';

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _search = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openForm([Product? product]) async {
    final catalog = context.read<CatalogProvider>();
    await showDialog<void>(
      context: context,
      builder: (_) => _ProductFormDialog(catalog: catalog, product: product),
    );
  }

  Future<void> _delete(Product product) async {
    final catalog = context.read<CatalogProvider>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Eliminar producto?'),
        content: Text(
          '“${product.name}” dejará de aparecer en el punto de venta. Las ventas históricas se conservan.',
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
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await catalog.deleteProduct(product.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('“${product.name}” eliminado del catálogo.')),
        );
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo eliminar el producto.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<CatalogProvider>();
    final needle = _search.trim().toLowerCase();
    final products = catalog.products.where((product) {
      if (needle.isEmpty) return true;
      return product.name.toLowerCase().contains(needle) ||
          product.category.toLowerCase().contains(needle);
    }).toList();

    return Scaffold(
      backgroundColor: TikeColors.background,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        backgroundColor: TikeColors.emerald,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo producto', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: TikeColors.emerald,
          onRefresh: () => catalog.load(silent: true),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Productos',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: TikeColors.navy,
                          ),
                        ),
                        Text(
                          'Catálogo editable de tu negocio.',
                          style: TextStyle(fontSize: 12, color: TikeColors.slate),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Actualizar catálogo',
                    onPressed: () => catalog.load(silent: true),
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (catalog.fromCache)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.cloud_off_rounded, size: 16, color: Color(0xFF92400E)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sin conexión: catálogo guardado localmente. Los cambios requieren conexión.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                        ),
                      ),
                    ],
                  ),
                ),
              TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _search = value),
                decoration: InputDecoration(
                  hintText: 'Buscar producto o categoría…',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _search.isEmpty
                      ? null
                      : IconButton(
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _search = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              if (catalog.loading && !catalog.loaded)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (catalog.error != null && catalog.products.isEmpty)
                Card(
                  child: EmptyState(
                    icon: Icons.cloud_off_rounded,
                    title: 'No se pudo cargar el catálogo',
                    message: catalog.error!,
                    action: ElevatedButton(
                      style: ElevatedButton.styleFrom(minimumSize: const Size(160, 44)),
                      onPressed: () => catalog.load(),
                      child: const Text('Reintentar'),
                    ),
                  ),
                )
              else if (products.isEmpty)
                Card(
                  child: EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: _search.isEmpty ? 'Tu catálogo está vacío' : 'Sin resultados',
                    message: _search.isEmpty
                        ? 'Agrega tu primer producto para empezar a vender.'
                        : 'No hay productos que coincidan con “$_search”.',
                  ),
                )
              else
                for (final product in products) ...[
                  _ProductTile(
                    product: product,
                    onEdit: () => _openForm(product),
                    onDelete: () => _delete(product),
                  ),
                  const SizedBox(height: 10),
                ],
              if (catalog.products.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  '${catalog.products.length} productos activos',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: TikeColors.slate),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  final Product product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _ProductTile({
    required this.product,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.fastfood_outlined, size: 20, color: TikeColors.navy),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: TikeColors.navy,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${product.category} · ${formatCents(product.priceCents)}',
                    style: const TextStyle(fontSize: 12, color: TikeColors.slate),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Editar',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 20, color: TikeColors.navy),
            ),
            IconButton(
              tooltip: 'Eliminar',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline_rounded, size: 20, color: TikeColors.slate),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductFormDialog extends StatefulWidget {
  final CatalogProvider catalog;
  final Product? product;

  const _ProductFormDialog({required this.catalog, this.product});

  @override
  State<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<_ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _category;
  late final TextEditingController _price;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final product = widget.product;
    _name = TextEditingController(text: product?.name ?? '');
    _category = TextEditingController(text: product?.category ?? 'General');
    _price = TextEditingController(
      text: product != null ? formatCentsPlain(product.priceCents) : '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _category.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final cents = parsePesosToCents(_price.text);
    if (cents == null) {
      setState(() => _error = 'Escribe un precio válido, por ejemplo 25.00');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.product == null) {
        await widget.catalog.createProduct(
          name: _name.text.trim(),
          category: _category.text.trim(),
          priceCents: cents,
        );
      } else {
        await widget.catalog.updateProduct(
          widget.product!.id,
          name: _name.text.trim(),
          category: _category.text.trim(),
          priceCents: cents,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo guardar el producto.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.product != null;
    return AlertDialog(
      title: Text(editing ? 'Editar producto' : 'Nuevo producto'),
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
                key: const Key('product_name'),
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Nombre',
                  prefixIcon: Icon(Icons.label_outline_rounded),
                ),
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'Escribe el nombre' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('product_category'),
                controller: _category,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Categoría',
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                validator: (value) =>
                    (value == null || value.trim().isEmpty) ? 'Escribe la categoría' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('product_price'),
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Precio (MXN)',
                  prefixIcon: Icon(Icons.attach_money_rounded),
                  hintText: '25.00',
                ),
                validator: (value) {
                  final cents = parsePesosToCents(value ?? '');
                  if (cents == null || cents <= 0) return 'Escribe un precio mayor a 0';
                  return null;
                },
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
          key: const Key('product_save'),
          style: ElevatedButton.styleFrom(minimumSize: const Size(110, 44)),
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(editing ? 'Guardar' : 'Agregar'),
        ),
      ],
    );
  }
}
