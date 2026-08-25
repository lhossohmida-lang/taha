import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../data/product_repository.dart';
import '../../domain/models/product_model.dart';
import '../providers/inventory_provider.dart';
import '../../utils/product_images.dart';

/// «المخزون الإلكتروني»: بضاعة مخصّصة للبيع عبر الإنترنت.
///
/// ما دام المنتج هنا فقيمته خارج رأس المال وخارج الزكاة وخارج نقطة البيع
/// وخارج المتجر الإلكتروني. إرجاعه إلى المخزون العادي يُعيد كل ذلك كما كان.
class OnlineStockScreen extends ConsumerStatefulWidget {
  const OnlineStockScreen({super.key});

  @override
  ConsumerState<OnlineStockScreen> createState() => _OnlineStockScreenState();
}

class _OnlineStockScreenState extends ConsumerState<OnlineStockScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> _filter(List<Product> products) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return products;
    return products
        .where((p) =>
            p.name.toLowerCase().contains(q) || p.barcode.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final specialAsync = ref.watch(onlineStockProvider);
    final value = ref.watch(onlineStockValueProvider);

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(title: const Text('المخزون الإلكتروني')),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF00838F).withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF00838F).withOpacity(0.25)),
            ),
            child: Row(
              children: [
                const Icon(Icons.shopping_bag_outlined, color: Color(0xFF00838F)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('قيمة المخزون الإلكتروني (بسعر الشراء)',
                          style: TextStyle(fontSize: 11, color: Color(0xFF00838F))),
                      const SizedBox(height: 2),
                      Text('${value.toStringAsFixed(2)} د.ج',
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF00838F))),
                      const SizedBox(height: 2),
                      const Text(
                        'هذه القيمة مطروحة من رأس المال ومن حساب الزكاة.',
                        style: TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            child: TextField(
              controller: _searchController,
              style: const TextStyle(color: Color(0xFF4A3546)),
              decoration: InputDecoration(
                hintText: 'ابحث بالاسم أو الباركود...',
                hintStyle: const TextStyle(color: Colors.grey),
                prefixIcon: const Icon(Icons.search, color: Colors.grey),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, color: Colors.grey),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                      ),
                filled: true,
                fillColor: Colors.white.withOpacity(0.85),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: specialAsync.when(
              data: (all) {
                if (all.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.inventory_2_outlined,
                              size: 56, color: Colors.grey),
                          SizedBox(height: 12),
                          Text('لا يوجد شيء في المخزون الإلكتروني',
                              style: TextStyle(color: Colors.grey)),
                          SizedBox(height: 6),
                          Text(
                            'انقل منتجاً من المخزون بزرّ «نقل إلى المخزون الإلكتروني».',
                            style: TextStyle(color: Colors.grey, fontSize: 12),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final products = _filter(all);
                if (products.isEmpty) {
                  return const Center(
                      child: Text('لا يوجد منتج مطابق للبحث',
                          style: TextStyle(color: Colors.grey)));
                }
                return ListView.builder(
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final product = products[index];
                    return ListTile(
                      leading: ProductAvatar(product: product),
                      title: Text(product.name, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                          'الكمية: ${product.quantity} • '
                          'القيمة: ${(product.purchasePrice * product.quantity).toStringAsFixed(2)} د.ج'),
                      trailing: IconButton(
                        icon: const Icon(Icons.reply, color: Color(0xFF30D158)),
                        tooltip: 'إرجاع إلى المخزون',
                        onPressed: () =>
                            showOnlineStockTransferDialog(context, ref, product),
                      ),
                      onTap: () => context.push('/inventory/edit', extra: product),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('حدث خطأ: $e')),
            ),
          ),
        ],
      ),
    );
  }
}

/// نافذة نقل منتج إلى المخزون الإلكتروني أو إرجاعه منه، مع بيان أثر ذلك
/// على رأس المال قبل التأكيد.
Future<void> showOnlineStockTransferDialog(
  BuildContext context,
  WidgetRef ref,
  Product product,
) async {
  final toSpecial = !product.onlineStock;
  final value = product.purchasePrice * product.quantity;

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(
        children: [
          Icon(toSpecial ? Icons.shopping_bag_outlined : Icons.reply,
              color: const Color(0xFF00838F)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              toSpecial ? 'نقل إلى المخزون الإلكتروني' : 'إرجاع إلى المخزون',
              style: const TextStyle(fontSize: 17),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(product.name,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Text('الكمية: ${product.quantity} قطعة'),
          Text('القيمة: ${value.toStringAsFixed(2)} د.ج'),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (toSpecial ? Colors.orange : Colors.green).withOpacity(0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              toSpecial
                  ? 'سيُطرح ${value.toStringAsFixed(2)} د.ج من رأس المال، '
                      'ولن يظهر المنتج في المخزون ولا في نقطة البيع ولا في المتجر.'
                  : 'ستعود ${value.toStringAsFixed(2)} د.ج إلى رأس المال، '
                      'وسيظهر المنتج في المخزون ونقطة البيع من جديد.',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF00838F),
            foregroundColor: Colors.white,
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(toSpecial ? 'نقل' : 'إرجاع'),
        ),
      ],
    ),
  );

  if (ok != true) return;

  try {
    await ref.read(productRepositoryProvider).setOnlineStock(product, toSpecial);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(toSpecial
            ? 'نُقل «${product.name}» إلى المخزون الإلكتروني ✓'
            : 'أُرجع «${product.name}» إلى المخزون ✓'),
        backgroundColor: Colors.green,
      ));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('خطأ في النقل: $e'), backgroundColor: Colors.red),
      );
    }
  }
}
