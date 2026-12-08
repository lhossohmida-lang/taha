import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/data/settings_repository.dart';
import '../../../../shared/services/print_queue_service.dart';
import '../../../../shared/services/remote_print.dart';
import '../../domain/models/product_model.dart';
import '../../utils/print_helper.dart';
import '../../../settings/data/print_design_repository.dart';

/// بطاقة صغيرة تسأل عن عدد التيكتات قبل الطباعة.
Future<void> showPrintTicketDialog(
  BuildContext context,
  WidgetRef ref,
  Product product,
) {
  return showDialog(
    context: context,
    builder: (_) => _PrintTicketDialog(product: product),
  );
}

class _PrintTicketDialog extends ConsumerStatefulWidget {
  final Product product;

  const _PrintTicketDialog({required this.product});

  @override
  ConsumerState<_PrintTicketDialog> createState() => _PrintTicketDialogState();
}

class _PrintTicketDialogState extends ConsumerState<_PrintTicketDialog> {
  int _copies = 1;
  late final TextEditingController _controller;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '1');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _set(int value) {
    final v = value.clamp(1, 200);
    setState(() {
      _copies = v;
      _controller.text = '$v';
    });
  }

  Future<void> _print() async {
    setState(() => _printing = true);
    try {
      // على الهاتف يُرسَل الأمر إلى حاسوب المحل الموصول بطابعة الملصقات.
      final where = await RemotePrint.run(
        ref,
        kind: PrintJobKind.ticket,
        refId: widget.product.id,
        copies: _copies,
        localPrint: () => PrintHelper.printBarcodeTicket(
          widget.product,
          settings: ref.read(printSettingsProvider),
          copies: _copies,
          design: ref.read(printDesignProvider),
        ),
      );
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(switch (where) {
            PrintTarget.local =>
              'طُبع $_copies ${_copies == 1 ? 'تيكت' : 'تيكتات'} ✓',
            PrintTarget.sentToPc => 'أُرسل الأمر إلى طابعة الحاسوب 🖨',
            PrintTarget.failed => 'تعذّر إرسال الأمر إلى الحاسوب',
          }),
          backgroundColor:
              where == PrintTarget.failed ? Colors.orange : Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _printing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ في الطباعة: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  /// تحذير قبل طباعة ملصق لن يُقرأ بالكاميرا.
  ///
  /// الطباعة نفسها تنجح، لكن الرمز الطويل يخرج بنقطتين لكل خط فيصير حدّياً
  /// — يُهدر ملصقاً ووقتاً ثم يُكتشف عند البيع أنه لا يُقرأ.
  Widget _quality() {
    final settings = ref.watch(printSettingsProvider);
    final dots = PrintHelper.dotsPerModule(
      data: widget.product.barcode,
      labelWidthMm: settings.ticketWidthMm,
      dpi: settings.ticketDpi,
    );

    final Color color;
    final String text;
    final IconData icon;
    if (dots >= 3) {
      color = Colors.green;
      icon = Icons.check_circle_outline;
      text = 'جودة ممتازة ($dots نقاط/خط) — يُقرأ من أول لمحة';
    } else if (dots == 2) {
      color = Colors.orange;
      icon = Icons.warning_amber_rounded;
      text = 'رمز طويل: نقطتان/خط فقط — قد لا يُقرأ بالكاميرا. '
          'استعمل «إصلاح الباركودات» من قائمة المخزون.';
    } else {
      color = Colors.red;
      icon = Icons.error_outline;
      text = 'الرمز أطول من أن يُطبع على هذا الملصق — لن يُقرأ إطلاقاً.';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(fontSize: 11, color: color, height: 1.4)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.qr_code_2, color: Color(0xFFA2829F)),
          const SizedBox(width: 8),
          Expanded(
            child: Text('طباعة تيكت',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.product.name,
                style: const TextStyle(fontWeight: FontWeight.bold),
                textAlign: TextAlign.center),
            Text(widget.product.barcode,
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 10),
            _quality(),
            const SizedBox(height: 8),
            const Text('كم تيكت تريد طباعته؟', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _btn(Icons.remove, Colors.red, () => _set(_copies - 1)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 90,
                  child: TextField(
                    controller: _controller,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    autofocus: true,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.bold, color: Color(0xFF4A3546)),
                    decoration: const InputDecoration(
                        border: OutlineInputBorder(), isDense: true),
                    onChanged: (t) {
                      final v = int.tryParse(t);
                      if (v != null && v > 0) setState(() => _copies = v);
                    },
                    onSubmitted: (_) => _print(),
                  ),
                ),
                const SizedBox(width: 12),
                _btn(Icons.add, Colors.green, () => _set(_copies + 1)),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              alignment: WrapAlignment.center,
              children: [
                for (final n in [1, 5, 10, 20, 50])
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 32),
                    ),
                    onPressed: () => _set(n),
                    child: Text('$n'),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        ElevatedButton.icon(
          onPressed: _printing ? null : _print,
          icon: _printing
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.print),
          label: Text('طباعة $_copies'),
        ),
      ],
    );
  }

  Widget _btn(IconData icon, Color color, VoidCallback onTap) => Material(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(width: 48, height: 48, child: Icon(icon, color: color)),
        ),
      );
}
