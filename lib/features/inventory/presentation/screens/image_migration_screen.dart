import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/services/image_upload_service.dart';
import '../../data/product_repository.dart';
import '../../domain/models/product_model.dart';
import '../providers/inventory_provider.dart';

/// حالة منتج واحد أثناء الترحيل.
class _MigrationRow {
  final Product product;
  final int base64Bytes;
  String status; // 'pending' | 'done' | 'failed' | 'skipped'
  String? message;

  _MigrationRow({
    required this.product,
    required this.base64Bytes,
    this.status = 'pending',
    this.message,
  });
}

/// أداة ترحيل الصور القديمة (base64 داخل Firestore) إلى روابط مستضافة.
///
/// تعمل بوضعين كما هو مطلوب:
/// - **معاينة فقط (dry-run)**: تفحص وتعرض ما سيتغيّر دون أي كتابة. هذا هو الوضع
///   الافتراضي.
/// - **تنفيذ**: يرفع الصور فعلياً ويحدّث المنتجات والمرآة العامة.
///
/// نُفِّذت كشاشة داخل التطبيق لا كسكربت سطر أوامر، لأن الوصول إلى Firestore
/// يتطلّب جلسة مصادَقة — والسكربت المستقل لا يملكها.
class ImageMigrationScreen extends ConsumerStatefulWidget {
  const ImageMigrationScreen({super.key});

  @override
  ConsumerState<ImageMigrationScreen> createState() => _ImageMigrationScreenState();
}

class _ImageMigrationScreenState extends ConsumerState<ImageMigrationScreen> {
  List<_MigrationRow>? _rows;
  bool _isScanning = false;
  bool _isApplying = false;
  int _processed = 0;

  int _succeeded = 0;
  int _failed = 0;
  int _skipped = 0;

  /// هل يحمل هذا المنتج صورة base64 قديمة تحتاج ترحيلاً؟
  static bool _needsMigration(Product p) {
    if (p.images.isNotEmpty) return false; // مُرحَّل سابقاً
    if (p.imageUrl.isEmpty) return false; // بلا صورة
    return !p.imageUrl.startsWith('http'); // رابط = لا حاجة
  }

  static Uint8List? _decode(String source) {
    try {
      return base64Decode(source);
    } catch (_) {
      return null;
    }
  }

  Future<void> _scan() async {
    setState(() {
      _isScanning = true;
      _rows = null;
      _succeeded = 0;
      _failed = 0;
      _skipped = 0;
      _processed = 0;
    });

    final products = ref.read(inventoryProvider).value ?? const <Product>[];
    final rows = products
        .where(_needsMigration)
        .map((p) => _MigrationRow(product: p, base64Bytes: p.imageUrl.length))
        .toList()
      ..sort((a, b) => b.base64Bytes.compareTo(a.base64Bytes));

    if (!mounted) return;
    setState(() {
      _rows = rows;
      _isScanning = false;
    });
  }

  Future<void> _apply() async {
    final rows = _rows;
    if (rows == null || rows.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.orange),
            SizedBox(width: 8),
            Expanded(child: Text('تنفيذ الترحيل')),
          ],
        ),
        content: Text(
          'سيتم رفع صور ${rows.length} منتج إلى خدمة الاستضافة وتحديثها.\n\n'
          'الصورة الأصلية تبقى محفوظة في المنتج حتى ينجح الرفع، فلا خطر من فقدان صورة.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تنفيذ')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() {
      _isApplying = true;
      _processed = 0;
      _succeeded = 0;
      _failed = 0;
      _skipped = 0;
    });

    final repository = ref.read(productRepositoryProvider);

    for (final row in rows) {
      if (!mounted) return;

      final bytes = _decode(row.product.imageUrl);
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          row.status = 'skipped';
          row.message = 'الصورة تالفة أو ليست base64';
          _skipped++;
          _processed++;
        });
        continue;
      }

      try {
        final uploaded = await ImageUploadService.upload(
          bytes: bytes,
          folder: 'taha/products/${row.product.id}',
          fileName: 'migrated.jpg',
        );

        // نُفرغ imageUrl بعد نجاح الرفع فقط.
        await repository.updateProduct(row.product.copyWith(
          images: [uploaded.url],
          imagePublicIds: [uploaded.publicId],
          imageUrl: '',
        ));

        if (!mounted) return;
        setState(() {
          row.status = 'done';
          row.message = uploaded.url;
          _succeeded++;
          _processed++;
        });
      } catch (e) {
        if (!mounted) return;
        setState(() {
          row.status = 'failed';
          row.message = e.toString();
          _failed++;
          _processed++;
        });
      }
    }

    if (!mounted) return;
    setState(() => _isApplying = false);

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('انتهى الترحيل — نجح: $_succeeded  •  فشل: $_failed  •  تُخطّي: $_skipped'),
      backgroundColor: _failed == 0 ? Colors.green : Colors.orange,
      duration: const Duration(seconds: 6),
    ));
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes بايت';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} ك.ب';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} م.ب';
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final totalBytes = rows?.fold<int>(0, (sum, r) => sum + r.base64Bytes) ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('ترحيل الصور القديمة')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.blue.withOpacity(0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue.withOpacity(0.25)),
              ),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.blue, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text('لماذا هذا الترحيل؟',
                            style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                  SizedBox(height: 6),
                  Text(
                    'الصور القديمة محفوظة داخل وثيقة المنتج نفسها بصيغة نصية، وحدّ '
                    'الوثيقة في Firestore ميغابايت واحد. الترحيل ينقلها إلى روابط '
                    'خارجية، فتصغر الوثيقة وتظهر الصور في المتجر الإلكتروني.',
                    style: TextStyle(fontSize: 13),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isScanning || _isApplying ? null : _scan,
                    icon: const Icon(Icons.search),
                    label: const Text('معاينة فقط (بدون تغيير)'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: (rows == null || rows.isEmpty || _isApplying) ? null : _apply,
                    icon: _isApplying
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.cloud_upload),
                    label: Text(_isApplying ? 'جارٍ الترحيل...' : 'تنفيذ الترحيل'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            if (_isScanning)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else if (rows == null)
              const Expanded(
                child: Center(
                  child: Text('اضغط «معاينة فقط» لفحص المنتجات',
                      style: TextStyle(color: Colors.grey)),
                ),
              )
            else if (rows.isEmpty)
              const Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline, size: 56, color: Colors.green),
                      SizedBox(height: 12),
                      Text('لا توجد صور قديمة تحتاج ترحيلاً',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.orange.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${rows.length} منتج يحتاج ترحيلاً — الحجم الإجمالي داخل Firestore: '
                        '${_formatSize(totalBytes)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                    ),
                    if (_isApplying) Text('$_processed / ${rows.length}'),
                  ],
                ),
              ),
              if (_processed > 0) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    _counter('نجح', _succeeded, Colors.green),
                    const SizedBox(width: 8),
                    _counter('فشل', _failed, Colors.red),
                    const SizedBox(width: 8),
                    _counter('تُخطّي', _skipped, Colors.grey),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final row = rows[index];
                    return ListTile(
                      dense: true,
                      leading: _statusIcon(row.status),
                      title: Text(row.product.name,
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        row.message ?? 'الحجم الحالي: ${_formatSize(row.base64Bytes)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: row.status == 'failed' ? Colors.red : Colors.grey,
                        ),
                      ),
                      trailing: Text(_formatSize(row.base64Bytes),
                          style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _counter(String label, int value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Column(
          children: [
            Text('$value',
                style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 16)),
            Text(label, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _statusIcon(String status) {
    switch (status) {
      case 'done':
        return const Icon(Icons.check_circle, color: Colors.green, size: 20);
      case 'failed':
        return const Icon(Icons.error, color: Colors.red, size: 20);
      case 'skipped':
        return const Icon(Icons.remove_circle_outline, color: Colors.grey, size: 20);
      default:
        return const Icon(Icons.schedule, color: Colors.orange, size: 20);
    }
  }
}
