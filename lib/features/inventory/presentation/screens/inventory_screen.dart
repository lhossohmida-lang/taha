import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../providers/inventory_provider.dart';
import '../../data/product_repository.dart';
import '../../domain/models/product_model.dart';
import '../../utils/product_images.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../utils/print_helper.dart';
import '../widgets/print_ticket_dialog.dart';
import '../widgets/quantity_adjust_dialog.dart';
import 'special_stock_screen.dart';
import 'online_stock_screen.dart';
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

  /// وقف تزامن منتج واحد مع المتجر أو إعادته.
  Future<void> _toggleStoreSync(Product product) async {
    final remove = product.publishedToStore;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(remove ? Icons.link_off : Icons.storefront,
                color: remove ? Colors.red : const Color(0xFFB8860B)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(remove ? 'إزالة من المتجر' : 'إعادة إلى المتجر',
                  style: const TextStyle(fontSize: 17)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(product.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(
              remove
                  ? 'سيُحذف هذا المنتج من المتجر الإلكتروني فوراً ولن يراه الزبائن. '
                      'يبقى في المخزون كما هو ويمكن إعادته في أي وقت.'
                  : 'سيُعرض هذا المنتج في المتجر الإلكتروني من جديد.',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: remove ? Colors.red : const Color(0xFFB8860B),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(remove ? 'إزالة من المتجر' : 'إعادة'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref
          .read(productRepositoryProvider)
          .setPublishedToStore(product, !remove);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(remove
            ? 'أُزيل «${product.name}» من المتجر ✓'
            : 'أُعيد «${product.name}» إلى المتجر ✓'),
        backgroundColor: Colors.green,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
      );
    }
  }

  /// إزالة التزامن عن كل المنتجات دفعة واحدة — يصير المتجر فارغاً.
  Future<void> _unpublishAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Expanded(
                child: Text('إزالة كل المنتجات من المتجر',
                    style: TextStyle(color: Colors.red, fontSize: 17))),
          ],
        ),
        content: const Text(
          'سيُفرَّغ المتجر الإلكتروني من كل المنتجات، ويصبح كل منتج غير معروض. '
          'المخزون لا يُمسّ: لا تُحذف منتجات ولا كميات ولا صور. '
          'يمكنك إعادة أي منتج لاحقاً بزرّ «إعادة إلى المتجر».',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إزالة الكل'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('جارٍ إزالة التزامن...'), duration: Duration(seconds: 30)),
    );

    try {
      final removed =
          await ref.read(productRepositoryProvider).unpublishAllFromStore();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('أُزيل $removed منتجاً من المتجر ✓  المخزون كما هو.'),
          backgroundColor: Colors.green,
        ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text('فشلت الإزالة: $e'), backgroundColor: Colors.red),
        );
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
                case 'special':
                  context.push('/inventory/special');
                  break;
                case 'online':
                  context.push('/inventory/online');
                  break;
                case 'barcode_repair':
                  context.push('/inventory/barcode-repair');
                  break;
                case 'unpublish_all':
                  _unpublishAll();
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
              PopupMenuItem(
                value: 'special',
                child: Row(
                  children: [
                    Icon(Icons.lock_outline, size: 18),
                    SizedBox(width: 8),
                    Text('المخزون الخاص'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'online',
                child: Row(
                  children: [
                    Icon(Icons.shopping_bag_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('المخزون الإلكتروني'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'barcode_repair',
                child: Row(
                  children: [
                    Icon(Icons.build_circle_outlined, size: 18, color: Color(0xFF00838F)),
                    SizedBox(width: 8),
                    Text('إصلاح الباركودات غير المقروءة',
                        style: TextStyle(color: Color(0xFF00838F))),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'unpublish_all',
                child: Row(
                  children: [
                    Icon(Icons.link_off, size: 18, color: Colors.red),
                    SizedBox(width: 8),
                    Text('إزالة كل المنتجات من المتجر',
                        style: TextStyle(color: Colors.red)),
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
                    final actions = <Widget>[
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
                            onPressed: () => showPrintTicketDialog(context, ref, product),
                          ),
                          // إزالة التزامن مع المتجر (أو إعادته).
                          IconButton(
                            icon: Icon(
                              product.publishedToStore
                                  ? Icons.link_off
                                  : Icons.add_link,
                              color: product.publishedToStore
                                  ? Colors.red
                                  : const Color(0xFFB8860B),
                            ),
                            tooltip: product.publishedToStore
                                ? 'إزالة من المتجر الإلكتروني'
                                : 'إعادة إلى المتجر الإلكتروني',
                            onPressed: () => _toggleStoreSync(product),
                          ),
                          // نقل إلى المخزون الإلكتروني.
                          IconButton(
                            icon: const Icon(Icons.shopping_bag_outlined,
                                color: Color(0xFF00838F)),
                            tooltip: 'نقل إلى المخزون الإلكتروني',
                            onPressed: () =>
                                showOnlineStockTransferDialog(context, ref, product),
                          ),
                          // نقل إلى المخزون الخاص: تخرج قيمته من رأس المال.
                          IconButton(
                            icon: const Icon(Icons.lock_outline, color: Color(0xFF6A5C8C)),
                            tooltip: 'نقل إلى المخزون الخاص',
                            onPressed: () =>
                                showSpecialStockTransferDialog(context, ref, product),
                          ),
                    ];
                    // في الهاتف لا مكان للأزرار بجانب الاسم: كانت تعصر
                    // الكتابة حرفاً تحت حرف. هنا تنزل في سطر وحدها.
                    final narrow = MediaQuery.sizeOf(context).width < 700;
                    final tile = ListTile(
                      leading: ProductAvatar(product: product),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(product.name,
                                maxLines: 2, overflow: TextOverflow.ellipsis),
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
                      trailing: narrow
                          ? null
                          : Row(mainAxisSize: MainAxisSize.min, children: actions),
                      onTap: () => context.push('/inventory/edit', extra: product),
                    );
                    if (!narrow) return tile;
                    return Card(
                      margin: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 4),
                      color: Colors.white.withValues(alpha: 0.6),
                      child: Column(
                        children: [
                          tile,
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                              children: actions,
                            ),
                          ),
                        ],
                      ),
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
