import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/data/settings_repository.dart';
import '../../data/product_repository.dart';
import '../../domain/models/product_model.dart';
import '../../utils/print_helper.dart';
import '../providers/inventory_provider.dart';
import '../widgets/print_ticket_dialog.dart';

/// إصلاح الباركودات التي لا تُقرأ بالكاميرا.
///
/// السبب المقيس: طابعة الملصقات 203 نقطة/بوصة، والملصق 40 مم. الرمز
/// الرقمي من ثمانية أرقام يُطبع بثلاث نقاط لكل خط فيُقرأ من أول لمحة،
/// أمّا العشرة فأكثر فيسقط إلى نقطتين — يُطبع لكنه حدّي، وأي تمدّد للحبر
/// الحراري أو اهتزاز في اليد يمنع قراءته. لذلك «بعض المنتجات تُقرأ بسرعة
/// وأخرى لا تُقرأ أبداً».
///
/// لا يوجد حلّ هندسي آخر: 143 وحدة × 3 نقاط = 53.6 مم، أوسع من الملصق.
/// فالعلاج الوحيد تقصير الرمز — وهذه الشاشة تفعله لكل المنتجات دفعةً.
class BarcodeRepairScreen extends ConsumerStatefulWidget {
  const BarcodeRepairScreen({super.key});

  @override
  ConsumerState<BarcodeRepairScreen> createState() =>
      _BarcodeRepairScreenState();
}

class _BarcodeRepairScreenState extends ConsumerState<BarcodeRepairScreen> {
  bool _running = false;
  int _done = 0;
  int _total = 0;

  /// المنتجات التي تغيّر رمزها — تحتاج إعادة طباعة ملصقاتها.
  final List<({Product product, String oldCode, String newCode})> _repaired = [];

  /// يولّد رمزاً قصيراً غير مستعمل.
  String _freshCode(Set<String> taken, int digits) {
    final rng = Random();
    String code;
    var tries = 0;
    do {
      code = List.generate(digits, (_) => rng.nextInt(10)).join();
      tries++;
    } while (taken.contains(code) && tries < 200);
    taken.add(code);
    return code;
  }

  Future<void> _repair(List<Product> weak, double labelW, double dpi) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(children: [
          Icon(Icons.build_circle_outlined, color: Color(0xFF00838F)),
          SizedBox(width: 8),
          Expanded(child: Text('إصلاح الباركودات', style: TextStyle(fontSize: 17))),
        ]),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('سيُعطى ${weak.length} منتجاً رمزاً جديداً أقصر يُقرأ بسرعة.'),
            const SizedBox(height: 10),
            const Text(
              'مهم: الملصقات الملصوقة على هذه المنتجات ستصبح قديمة — وهي '
              'أصلاً لا تُقرأ. أعد طباعتها بعد الإصلاح، والقائمة ستبقى '
              'أمامك مع زر طباعة لكل منتج.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00838F),
                foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('إصلاح الكل'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final all = ref.read(allProductsProvider).value ?? const <Product>[];
    final taken = all.map((p) => p.barcode).toSet();
    final digits = PrintHelper.maxDigitsFor(labelWidthMm: labelW, dpi: dpi)
        .clamp(6, 12);

    setState(() {
      _running = true;
      _done = 0;
      _total = weak.length;
      _repaired.clear();
    });

    final repo = ref.read(productRepositoryProvider);
    for (final product in weak) {
      final newCode = _freshCode(taken, digits);
      try {
        await repo.updateProduct(product.copyWith(barcode: newCode));
        _repaired.add((
          product: product.copyWith(barcode: newCode),
          oldCode: product.barcode,
          newCode: newCode,
        ));
      } catch (e) {
        debugPrint('BarcodeRepair: failed for ${product.name} -> $e');
      }
      if (mounted) setState(() => _done++);
    }

    if (mounted) {
      setState(() => _running = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('أُصلح ${_repaired.length} باركود — أعد طباعة ملصقاتها'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 5),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(printSettingsProvider);
    final labelW = settings.ticketWidthMm;
    final dpi = settings.ticketDpi;
    final all = ref.watch(allProductsProvider).value ?? const <Product>[];

    final weak = all
        .where((p) =>
            p.barcode.trim().isNotEmpty &&
            !PrintHelper.isFastToScan(
                data: p.barcode, labelWidthMm: labelW, dpi: dpi))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    final good = all.length - weak.length;
    final maxDigits = PrintHelper.maxDigitsFor(labelWidthMm: labelW, dpi: dpi);

    return Scaffold(
      appBar: AppBar(title: const Text('إصلاح الباركودات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [
          _explainer(labelW, dpi, maxDigits),
          const SizedBox(height: 12),
          Row(
            children: [
              _stat('يُقرأ بسرعة', '$good', const Color(0xFF2E7D32)),
              const SizedBox(width: 8),
              _stat('لا يُقرأ', '${weak.length}',
                  weak.isEmpty ? Colors.grey : Colors.red),
            ],
          ),
          const SizedBox(height: 14),
          if (_running) ...[
            LinearProgressIndicator(value: _total == 0 ? null : _done / _total),
            const SizedBox(height: 8),
            Text('جارٍ الإصلاح... $_done من $_total',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ] else if (weak.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.green.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.green.withOpacity(0.3)),
              ),
              child: const Row(children: [
                Icon(Icons.check_circle_outline, color: Colors.green),
                SizedBox(width: 10),
                Expanded(
                  child: Text('كل الباركودات تُطبع بجودة عالية وتُقرأ بسرعة ✓',
                      style: TextStyle(color: Colors.green)),
                ),
              ]),
            )
          else
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00838F),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.build_circle_outlined),
                label: Text('إصلاح ${weak.length} باركود الآن'),
                onPressed: () => _repair(weak, labelW, dpi),
              ),
            ),

          // قائمة ما أُصلح — مع زر طباعة لكل منتج.
          if (_repaired.isNotEmpty) ...[
            const SizedBox(height: 18),
            const Text('أُصلحت — أعد طباعة ملصقاتها:',
                style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            ..._repaired.map((r) => Card(
                  margin: const EdgeInsets.symmetric(vertical: 3),
                  child: ListTile(
                    dense: true,
                    title: Text(r.product.name,
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.bold)),
                    subtitle: Text('${r.oldCode}  ←  ${r.newCode}',
                        style: const TextStyle(fontSize: 11)),
                    trailing: IconButton(
                      icon: const Icon(Icons.print, color: Colors.blue),
                      tooltip: 'طباعة الملصق الجديد',
                      onPressed: () =>
                          showPrintTicketDialog(context, ref, r.product),
                    ),
                  ),
                )),
          ],

          // المنتجات الضعيفة قبل الإصلاح
          if (!_running && weak.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('المنتجات التي لا تُقرأ (${weak.length}):',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            ...weak.take(60).map((p) {
              final dots = PrintHelper.dotsPerModule(
                  data: p.barcode, labelWidthMm: labelW, dpi: dpi);
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                leading: CircleAvatar(
                  radius: 15,
                  backgroundColor: Colors.red.withOpacity(0.12),
                  child: Text('$dots',
                      style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.red)),
                ),
                title: Text(p.name,
                    style: const TextStyle(fontSize: 13),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                subtitle: Text(
                    '${p.barcode}  •  ${p.barcode.length} خانة  •  $dots نقطة/خط',
                    style: const TextStyle(fontSize: 11)),
              );
            }),
            if (weak.length > 60)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('... و${weak.length - 60} منتجاً آخر',
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ),
          ],
        ],
      ),
    );
  }

  Widget _explainer(double labelW, double dpi, int maxDigits) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF00838F).withOpacity(0.07),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF00838F).withOpacity(0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('لماذا بعض المنتجات لا تُقرأ بالكاميرا؟',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5)),
            const SizedBox(height: 6),
            Text(
              'ملصقك ${labelW.toStringAsFixed(0)} مم وطابعتك ${dpi.toStringAsFixed(0)} '
              'نقطة/بوصة. الرمز الطويل تنضغط خطوطه حتى تصير نقطتين لكل خط، '
              'وعندها يكفي تمدّد بسيط في الحبر الحراري ليلتصق الخط بجاره فلا '
              'يُقرأ. الرمز القصير يُطبع بثلاث نقاط فيُقرأ من أول لمحة.',
              style: const TextStyle(fontSize: 12, height: 1.5),
            ),
            const SizedBox(height: 6),
            Text(
              maxDigits > 0
                  ? 'على ملصقك: أقصى طول يُقرأ بسرعة هو $maxDigits أرقام.'
                  : 'ملصقك ضيّق جداً — وسّعه أو صغّر الرموز.',
              style: const TextStyle(
                  fontSize: 12, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );

  Widget _stat(String label, String value, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withOpacity(0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 11, color: color, fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(value,
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: color)),
            ],
          ),
        ),
      );
}
