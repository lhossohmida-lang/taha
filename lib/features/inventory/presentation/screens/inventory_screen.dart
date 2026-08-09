import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/inventory_provider.dart';
import '../../data/product_repository.dart';
import '../../domain/models/product_model.dart';
import '../../utils/product_images.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../utils/print_helper.dart';
import '../widgets/quantity_adjust_dialog.dart';
import '../../../settings/data/settings_repository.dart';

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// يعيد بناء المرآة العامة كاملةً — لإصلاح أي انحراف بين المخزون والمتجر.
  Future<void> _rebuildCatalog() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('مزامنة الكتالوج'),
        content: const Text(
            'سيُعاد بناء كتالوج المتجر الإلكتروني من المخزون الحالي.\n'
            'المنتجات غير المعروضة ستُزال من المتجر. لا يتأثّر المخزون نفسه.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('مزامنة')),
        ],
      ),
    );
    if (confirm != true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('جارٍ المزامنة...'), duration: Duration(seconds: 30)),
    );

    try {
      final result = await ref.read(productRepositoryProvider).rebuildPublicCatalog();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('تمت المزامنة ✓  معروض: ${result.published}  •  أُزيل: ${result.removed}'),
          backgroundColor: Colors.green,
        ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('فشلت المزامنة: $e'),
          backgroundColor: Colors.red,
        ));
    }
  }

  List<Product> _filter(List<Product> products) {
    final search = _query.trim().toLowerCase();
    if (search.isEmpty) return products;
    return products
        .where((p) =>
            p.name.toLowerCase().contains(search) ||
            p.barcode.toLowerCase().contains(search))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final inventoryAsync = ref.watch(inventoryProvider);

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('المخزون'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: 'أدوات المتجر',
            onSelected: (value) {
              switch (value) {
                case 'sync':
                  _rebuildCatalog();
                  break;
                case 'migrate':
                  context.push('/inventory/migrate-images');
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'sync',
                child: Row(
                  children: [
                    Icon(Icons.sync, size: 18),
                    SizedBox(width: 8),
                    Text('مزامنة الكتالوج مع المتجر'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'migrate',
                child: Row(
                  children: [
                    Icon(Icons.cloud_upload_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('ترحيل الصور القديمة'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // خانة البحث: تبحث بالاسم أو بالباركود مباشرة أثناء الكتابة.
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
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
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          // إحصاءات المخزون: عدد الأنواع ومجموع القطع
          inventoryAsync.maybeWhen(
            data: (all) {
              final shown = _filter(all);
              final isFiltered = _query.trim().isNotEmpty;
              final types = shown.length;
              final units = shown.fold<int>(0, (sum, p) => sum + p.quantity);
              final lowStock = shown.where((p) => p.quantity <= p.minQuantity).length;

              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: Row(
                  children: [
                    _InventoryStat(
                      label: isFiltered ? 'أنواع (نتائج البحث)' : 'عدد الأنواع',
                      value: '$types',
                      icon: Icons.category_outlined,
                      color: const Color(0xFFA2829F),
                    ),
                    const SizedBox(width: 8),
                    _InventoryStat(
                      label: 'مجموع القطع',
                      value: '$units',
                      icon: Icons.inventory_2_outlined,
                      color: const Color(0xFFC6A449),
                    ),
                    const SizedBox(width: 8),
                    _InventoryStat(
                      label: 'قارب النفاد',
                      value: '$lowStock',
                      icon: Icons.warning_amber_rounded,
                      color: lowStock > 0 ? Colors.orange : Colors.green,
                    ),
                  ],
                ),
              );
            },
            orElse: () => const SizedBox.shrink(),
          ),
          Expanded(
            child: inventoryAsync.when(
              data: (allProducts) {
                if (allProducts.isEmpty) {
                  return const Center(child: Text('لا توجد منتجات في المخزون'));
                }
                final products = _filter(allProducts);
                if (products.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.search_off, size: 56, color: Colors.grey),
                        SizedBox(height: 12),
                        Text('لا يوجد منتج مطابق للبحث',
                            style: TextStyle(color: Colors.grey)),
                      ],
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: products.length,
                  itemBuilder: (context, index) {
                    final product = products[index];
                    final imageCount = resolveImages(product).length;
                    return ListTile(
                      leading: ProductAvatar(product: product),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(product.name, overflow: TextOverflow.ellipsis),
                          ),
                          const SizedBox(width: 6),
                          // شارة حالة العرض في المتجر الإلكتروني
                          Icon(
                            product.publishedToStore
                                ? Icons.storefront
                                : Icons.visibility_off_outlined,
                            size: 15,
                            color: product.publishedToStore
                                ? const Color(0xFFB8860B)
                                : Colors.grey,
                          ),
                          if (imageCount > 1) ...[
                            const SizedBox(width: 4),
                            Text('$imageCount صور',
                                style: const TextStyle(fontSize: 11, color: Colors.grey)),
                          ],
                        ],
                      ),
                      subtitle: Text(
                          'الكمية: ${product.quantity} - السعر: ${product.sellPrice} د.ج'
                          '${product.category.isNotEmpty ? ' • ${product.category}' : ''}'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (product.quantity <= product.minQuantity)
                            const Icon(Icons.warning, color: Colors.orange),
                          // تعديل الكمية بأزرار + و − دون فتح شاشة المنتج
                          IconButton(
                            icon: const Icon(Icons.exposure, color: Color(0xFFA2829F)),
                            tooltip: 'تعديل الكمية (+/-)',
                            onPressed: () =>
                                showQuantityAdjustDialog(context, ref, product),
                          ),
                          IconButton(
                            icon: const Icon(Icons.print, color: Colors.blue),
                            tooltip: 'طباعة التيكت',
                            onPressed: () => PrintHelper.printBarcodeTicket(
                              product,
                              settings: ref.read(printSettingsProvider),
                            ),
                          ),
                        ],
                      ),
                      onTap: () => context.push('/inventory/edit', extra: product),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(child: Text('حدث خطأ: $error')),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.push('/inventory/add'),
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _InventoryStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  const _InventoryStat({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w600),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
