import 'package:flutter/material.dart';

import '../../models/product.dart';
import '../../services/product_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/service_form_sheet.dart';

class ProductsAdminScreen extends StatefulWidget {
  const ProductsAdminScreen({super.key});

  @override
  State<ProductsAdminScreen> createState() => _ProductsAdminScreenState();
}

class _ProductsAdminScreenState extends State<ProductsAdminScreen> {
  final _service = ProductService();
  // Bir marta yaratilib saqlanadi - build() ichida chaqirilsa, ekrandagi
  // har qanday kelajakdagi mahalliy setState() ro'yxatni "waiting" holatiga
  // qaytarib flicker qilishiga sabab bo'lardi.
  late final _productsStream = _service.streamProducts();

  Future<void> _openForm({Product? product}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => ServiceFormSheet(
        initial: product,
        title: product == null ? 'Yangi xizmat' : 'Xizmatni tahrirlash',
        submitLabel: product == null ? 'Qo\'shish' : 'Saqlash',
        onSubmit: (d) async {
          if (product == null) {
            await _service.createProduct(
              name: d.name,
              method: d.method,
              price: d.price,
              priceSmall: d.priceSmall,
              priceLarge: d.priceLarge,
            );
          } else {
            await _service.updateProduct(
              id: product.id,
              name: d.name,
              method: d.method,
              price: d.price,
              priceSmall: d.priceSmall,
              priceLarge: d.priceLarge,
            );
          }
          return null;
        },
      ),
    );
  }

  Future<void> _confirmDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xizmatni o\'chirish'),
        content: Text('"${product.name}" o\'chirilsinmi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Bekor qilish'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(
              'O\'chirish',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _service.deleteProduct(product.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Xizmatlar')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Yangi xizmat'),
      ),
      body: StreamBuilder<List<Product>>(
        stream: _productsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final products = snapshot.data ?? [];
          if (products.isEmpty) {
            return Center(
              child: Text(
                'Hali xizmat qo\'shilmagan',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            );
          }
          return ListView.separated(
            padding: EdgeInsets.fromLTRB(
                16, 16, 16, 96 + MediaQuery.of(context).padding.bottom),
            itemCount: products.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final product = products[index];
              return Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  leading: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(product.method.icon, color: AppColors.accent),
                  ),
                  title: Text(product.name),
                  subtitle:
                      Text('${product.method.label} · ${product.priceLabel}'),
                  onTap: () => _openForm(product: product),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _confirmDelete(product),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
