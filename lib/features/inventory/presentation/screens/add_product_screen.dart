import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../../../shared/widgets/barcode_scanner_dialog.dart' as c_dialog;
import '../../data/product_repository.dart';
import '../providers/inventory_provider.dart';
import '../../domain/models/product_model.dart';
import '../../domain/product_categories.dart';
import '../../domain/product_options.dart';
import '../../utils/product_images.dart';
import '../widgets/chips_editor.dart';
import '../widgets/product_images_editor.dart';
import '../../../../shared/services/enter_confirm.dart';

class AddProductScreen extends ConsumerStatefulWidget {
  final Product? product; // If null, we're adding. If not null, editing.

  const AddProductScreen({super.key, this.product});

  @override
  ConsumerState<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends ConsumerState<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _nameController;
  late TextEditingController _barcodeController;
  late TextEditingController _purchasePriceController;
  late TextEditingController _sellPriceController;
  late TextEditingController _quantityController;
  late TextEditingController _minQuantityController;
  late TextEditingController _descriptionController;
  late TextEditingController _supplierController;

  /// معرّف ثابت منذ البداية: تحتاجه الصور كمجلّد قبل حفظ المنتج.
  late final String _productId;

  late String _category;
  late List<String> _images;
  late List<String> _imagePublicIds;
  late List<String> _sizes;
  late List<String> _colors;
  late bool _publishedToStore;

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _productId = p?.id ?? const Uuid().v4();

    _nameController = TextEditingController(text: p?.name ?? '');
    _barcodeController = TextEditingController(text: p?.barcode ?? '');
    _purchasePriceController = TextEditingController(text: p?.purchasePrice.toString() ?? '');
    _sellPriceController = TextEditingController(text: p?.sellPrice.toString() ?? '');
    _quantityController = TextEditingController(text: p?.quantity.toString() ?? '');
    _minQuantityController = TextEditingController(text: p?.minQuantity.toString() ?? '');
    _descriptionController = TextEditingController(text: p?.description ?? '');
    _supplierController = TextEditingController(text: p?.supplier ?? '');

    _category = ProductCategories.normalize(p?.category ?? '');
    _images = p != null ? resolveImages(p) : [];
    _imagePublicIds = p?.imagePublicIds ?? [];
    _sizes = p?.sizes ?? [];
    _colors = p?.colors ?? [];
    _publishedToStore = p?.publishedToStore ?? true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _barcodeController.dispose();
    _purchasePriceController.dispose();
    _sellPriceController.dispose();
    _quantityController.dispose();
    _minQuantityController.dispose();
    _descriptionController.dispose();
    _supplierController.dispose();
    super.dispose();
  }

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final repository = ref.read(productRepositoryProvider);
      final existing = widget.product;

      // الصور القديمة بصيغة base64 تبقى في imageUrl حتى الترحيل، ولا تُنقل
      // إلى images (التي يجب أن تحوي روابط فقط لأن المتجر يقرأها).
      final remoteImages = _images.where((i) => i.startsWith('http')).toList();
      final legacyBase64 = (existing != null &&
              existing.images.isEmpty &&
              existing.imageUrl.isNotEmpty &&
              !existing.imageUrl.startsWith('http') &&
              _images.contains(existing.imageUrl))
          ? existing.imageUrl
          : '';

      final product = Product(
        id: _productId,
        name: _nameController.text.trim(),
        barcode: _barcodeController.text.trim(),
        purchasePrice: double.tryParse(_purchasePriceController.text) ?? 0.0,
        sellPrice: double.tryParse(_sellPriceController.text) ?? 0.0,
        quantity: int.tryParse(_quantityController.text) ?? 0,
        minQuantity: int.tryParse(_minQuantityController.text) ?? 0,
        category: _category,
        supplier: _supplierController.text.trim(),
        description: _descriptionController.text.trim(),
        imageUrl: legacyBase64,
        images: remoteImages,
        imagePublicIds: _imagePublicIds,
        sizes: _sizes,
        colors: _colors,
        publishedToStore: _publishedToStore,
        reserved: existing?.reserved ?? 0,
      );

      // ننتظر هنا (بخلاف السابق) لأن الكتابة صارت WriteBatch يشمل المرآة
      // العامة، ونريد إبلاغ المستخدم بأي فشل بدلاً من ابتلاعه صامتاً.
      if (existing == null) {
        await repository.addProduct(product);
      } else {
        await repository.updateProduct(product);
      }

      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(existing == null ? 'تمت إضافة المنتج ✓' : 'تم تعديل المنتج ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حدث خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteProduct() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف'),
        content: const Text('هل أنت متأكد من حذف هذا المنتج؟ سيُحذف أيضاً من المتجر الإلكتروني.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف', style: TextStyle(color: Colors.red))),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await ref.read(productRepositoryProvider).deleteProduct(widget.product!.id);
      if (mounted) {
        context.pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حذف المنتج')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الحذف: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// يولّد باركوداً قصيراً غير مستعمل.
  ///
  /// ثمانية أرقام لا ثلاثة عشر عمداً: على طابعة 203 نقطة/بوصة يكون عرض
  /// الوحدة في رمز من 8 أرقام ثلاث نقاط بدل نقطتين، فتصير الخطوط أسمك
  /// ويقرأها الهاتف من مسافة أبعد وبإضاءة أضعف. الأرقام الطويلة تُنتج
  /// خطوطاً رفيعة تُقرأ بصعوبة أو لا تُقرأ إطلاقاً.
  void _generateBarcode() {
    final rng = Random();
    final taken = (ref.read(inventoryProvider).value ?? const <Product>[])
        .map((p) => p.barcode)
        .toSet();

    String code;
    var tries = 0;
    do {
      code = List.generate(8, (_) => rng.nextInt(10)).join();
      tries++;
    } while (taken.contains(code) && tries < 50);

    setState(() => _barcodeController.text = code);
  }

  @override
  Widget build(BuildContext context) {
    // Enter يحفظ المنتج، كما في النوافذ.
    return EnterConfirms(child: Scaffold(
      appBar: AppBar(
        title: Text(widget.product == null ? 'إضافة منتج' : 'تعديل منتج'),
        actions: [
          if (widget.product != null)
            IconButton(
              icon: const Icon(Icons.delete, color: Colors.red),
              tooltip: 'حذف المنتج',
              onPressed: _deleteProduct,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ProductImagesEditor(
                productId: _productId,
                initialImages: _images,
                initialPublicIds: _imagePublicIds,
                onChanged: (urls, ids) {
                  _images = urls;
                  _imagePublicIds = ids;
                },
              ),
              const SizedBox(height: 20),

              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                    labelText: 'اسم المنتج', border: OutlineInputBorder()),
                validator: (value) =>
                    value == null || value.trim().isEmpty ? 'يرجى إدخال اسم المنتج' : null,
              ),
              const SizedBox(height: 16),

              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(
                  labelText: 'الفئة',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.category_outlined),
                ),
                items: ProductCategories.all
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (value) => setState(() => _category = value ?? ProductCategories.other),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _barcodeController,
                      decoration: const InputDecoration(
                          labelText: 'الباركود', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.camera_alt, color: Colors.blue),
                    tooltip: 'مسح بالكاميرا',
                    onPressed: () async {
                      final barcode = await c_dialog.scanBarcodeOnce(context);
                      if (barcode != null && barcode.isNotEmpty) {
                        setState(() => _barcodeController.text = barcode);
                      }
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.casino, color: Colors.purple),
                    tooltip: 'توليد باركود تلقائي',
                    onPressed: _generateBarcode,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _purchasePriceController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'سعر الشراء', border: OutlineInputBorder()),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      controller: _sellPriceController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'سعر البيع', border: OutlineInputBorder()),
                      validator: (value) =>
                          value == null || value.trim().isEmpty ? 'مطلوب' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _quantityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'الكمية', border: OutlineInputBorder()),
                      validator: (value) =>
                          value == null || value.trim().isEmpty ? 'مطلوب' : null,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextFormField(
                      controller: _minQuantityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                          labelText: 'الحد الأدنى', border: OutlineInputBorder()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              ChipsEditor(
                label: 'المقاسات المتوفّرة',
                hint: 'اكتب مقاساً أو اختر من الأسفل',
                icon: Icons.straighten,
                initialValues: _sizes,
                suggestions: ProductOptions.allSizes,
                onChanged: (values) => _sizes = values,
              ),
              const SizedBox(height: 20),

              ChipsEditor(
                label: 'الألوان المتوفّرة',
                hint: 'اكتب لوناً أو اختر من الأسفل',
                icon: Icons.palette_outlined,
                initialValues: _colors,
                suggestions: ProductOptions.colorNames,
                showColorSwatches: true,
                onChanged: (values) => _colors = values,
              ),
              const SizedBox(height: 20),

              TextFormField(
                controller: _descriptionController,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'الوصف (يظهر في المتجر)',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _supplierController,
                decoration: const InputDecoration(
                  labelText: 'المورّد (خاص — لا يظهر في المتجر)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.local_shipping_outlined),
                ),
              ),
              const SizedBox(height: 16),

              Container(
                decoration: BoxDecoration(
                  color: _publishedToStore
                      ? const Color(0xFFC6A449).withOpacity(0.08)
                      : Colors.grey.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _publishedToStore
                        ? const Color(0xFFC6A449).withOpacity(0.4)
                        : Colors.grey.withOpacity(0.3),
                  ),
                ),
                child: SwitchListTile(
                  value: _publishedToStore,
                  onChanged: (v) => setState(() => _publishedToStore = v),
                  activeThumbColor: const Color(0xFFC6A449),
                  title: const Text('معروض في المتجر الإلكتروني',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text(
                    _publishedToStore
                        ? 'سيظهر للزبائن فور الحفظ'
                        : 'يبقى في المخزون فقط ولا يراه أحد في المتجر',
                    style: const TextStyle(fontSize: 12),
                  ),
                  secondary: Icon(
                    _publishedToStore ? Icons.storefront : Icons.visibility_off_outlined,
                    color: _publishedToStore ? const Color(0xFFB8860B) : Colors.grey,
                  ),
                ),
              ),
              const SizedBox(height: 28),

              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _saveProduct,
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('حفظ', style: TextStyle(fontSize: 18)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    ));
  }
}
