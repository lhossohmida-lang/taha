import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../inventory/utils/print_helper.dart';
import '../../../../shared/utils/print_service.dart';
import '../../../../shared/utils/printer_diagnostics.dart';
import '../../data/settings_repository.dart';
import '../../domain/models/print_settings.dart';

/// بطاقة «فحص طابعة الملصقات».
///
/// حين تخرج ملصقات فارغة قبل الملصق أو بعده، يكون السبب دائماً أن صفحة
/// الدرايفر أطول من الملصق، فتتقدّم البكرة بمقدار الصفحة لا الملصق.
/// هذا الفحص يقيس الطول الحقيقي ويقول بالأرقام كم ملصقاً يُهدر.
class PrinterProbeCard extends ConsumerStatefulWidget {
  const PrinterProbeCard({super.key});

  @override
  ConsumerState<PrinterProbeCard> createState() => _PrinterProbeCardState();
}

class _PrinterProbeCardState extends ConsumerState<PrinterProbeCard> {
  PrinterProbe? _result;
  String? _resolvedName;
  bool _running = false;
  bool _applying = false;
  String? _applyMessage;
  bool _applyOk = false;

  Future<void> _run() async {
    setState(() => _running = true);
    try {
      final settings = ref.read(printSettingsProvider);
      final wanted = settings.ticketPrinter.trim().isNotEmpty
          ? settings.ticketPrinter
          : settings.receiptPrinter;

      // نفحص الطابعة التي ستُستعمل فعلاً، لا الاسم المكتوب في الإعدادات.
      final printer = await PrintService.resolvePrinter(wanted);
      if (printer == null) {
        setState(() {
          _running = false;
          _resolvedName = null;
          _result = const PrinterProbe.failed('', 'لا توجد طابعة متاحة');
        });
        return;
      }

      final probe = PrinterDiagnostics.probe(
        printer.name,
        widthMm: settings.ticketWidthMm,
        heightMm: settings.effectiveTicketHeightMm,
      );

      setState(() {
        _running = false;
        _resolvedName = printer.name;
        _result = probe;
      });
    } catch (e) {
      setState(() {
        _running = false;
        _result = PrinterProbe.failed('', e.toString());
      });
    }
  }

  /// يكتب مقاس الملصق في درايفر الطابعة نفسه.
  ///
  /// هذا ما يوقف الملصقات الفارغة فعلاً: الدرايفر يتقدّم بمقدار الفورم
  /// المضبوط فيه، فإن كان الفورم 297 مم والملصق 20 مم خرج معه أكثر من
  /// عشرة ملصقات في كل طباعة.
  Future<void> _applyPaper() async {
    final settings = ref.read(printSettingsProvider);
    final name = _resolvedName;
    if (name == null) return;

    setState(() {
      _applying = true;
      _applyMessage = null;
    });

    final error = PrinterDiagnostics.applyPaperSize(
      name,
      widthMm: settings.ticketWidthMm,
      heightMm: settings.effectiveTicketHeightMm,
    );

    // نُعيد القياس لنُظهر النتيجة الحقيقية لا وعداً بها.
    final after = PrinterDiagnostics.probe(
      name,
      widthMm: settings.ticketWidthMm,
      heightMm: settings.effectiveTicketHeightMm,
    );

    setState(() {
      _applying = false;
      _result = after;
      _applyOk = error == null &&
          (after.defaultHeightMm - settings.effectiveTicketHeightMm).abs() < 0.6;
      _applyMessage = error ??
          (_applyOk
              ? 'ضُبط ورق الدرايفر على '
                  '${after.defaultWidthMm.toStringAsFixed(0)} × '
                  '${after.defaultHeightMm.toStringAsFixed(0)} مم ✓'
              : 'حُفظ الطلب لكن الدرايفر أبقى الورق على '
                  '${after.defaultWidthMm.toStringAsFixed(0)} × '
                  '${after.defaultHeightMm.toStringAsFixed(0)} مم');
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(printSettingsProvider);
    final usingReceiptPrinter = settings.ticketPrinter.trim().isEmpty;
    final r = _result;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _barcodeReadability(settings),
        if (usingReceiptPrinter)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.withOpacity(0.4)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 18),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'لم تُختَر طابعة ملصقات، فالملصقات تُطبع على طابعة الوصولات '
                    '(بكرة 80 مم). إن كانت لديك طابعة ملصقات منفصلة فاخترها '
                    'أعلاه، وإلّا ستخرج الملصقات بمقاس خاطئ.',
                    style: TextStyle(fontSize: 11, color: Colors.orange),
                  ),
                ),
              ],
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton.icon(
            onPressed: _running || !PrinterDiagnostics.isSupported ? null : _run,
            icon: _running
                ? const SizedBox(
                    width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.troubleshoot, size: 18),
            label: Text(PrinterDiagnostics.isSupported
                ? 'فحص الطابعة — لماذا تخرج ملصقات فارغة؟'
                : 'الفحص متاح على الحاسوب فقط'),
          ),
        ),
        if (r != null) ...[
          const SizedBox(height: 10),
          _report(r),
          if (r.error == null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF6A5C8C),
                  foregroundColor: Colors.white,
                ),
                onPressed: _applying ? null : _applyPaper,
                icon: _applying
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.settings_backup_restore, size: 18),
                label: Text('اضبط ورق الدرايفر على '
                    '${settings.ticketWidthMm.toStringAsFixed(0)} × '
                    '${settings.effectiveTicketHeightMm.toStringAsFixed(0)} مم'),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'يغيّر إعداد الورق داخل درايفر الطابعة نفسه (لهذا المستخدم فقط، '
                'بلا صلاحيات مدير). يمكن التراجع بإعادة الضبط على المقاس القديم.',
                style: TextStyle(fontSize: 10.5, color: Colors.grey),
              ),
            ),
            if (_applyMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  _applyMessage!,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _applyOk ? Colors.green : Colors.orange,
                  ),
                ),
              ),
          ],
        ],
      ],
    );
  }

  /// هل يخرج الباركود سميكاً كفاية ليقرأه الهاتف؟
  ///
  /// الوحدة (أرفع خط) تُقاس بنقاط الطابعة. نقطتان = يُقرأ من قرب فقط،
  /// ثلاث نقاط فأكثر = يُقرأ من بعيد وبإضاءة ضعيفة. أقل من نقطتين لا
  /// يُقرأ إطلاقاً. الطول الفردي للرقم أسوأ لأن Code128 يبدّل المجموعة.
  Widget _barcodeReadability(PrintSettings settings) {
    // نقيس على رقم من 8 ورقم من 13 لنُظهر الفرق بينهما.
    Widget row(String label, String sample) {
      final modules = PrintHelper.moduleCount(sample);
      final dotMm = 25.4 / settings.ticketDpi;
      final dots = modules == 0
          ? 0.0
          : settings.ticketWidthMm / ((modules + 20) * dotMm);
      final k = dots.floor();

      final Color color;
      final String verdict;
      if (k >= 3) {
        color = Colors.green;
        verdict = 'ممتاز — يُقرأ من بعيد';
      } else if (k == 2) {
        color = Colors.orange;
        verdict = 'مقبول — قرّب الهاتف من الملصق';
      } else {
        color = Colors.red;
        verdict = 'لا يُقرأ — صغّر الرقم أو وسّع الملصق';
      }

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
                width: 118,
                child: Text(label,
                    style: const TextStyle(fontSize: 11, color: Colors.grey))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text('$k نقطة/خط',
                  style: TextStyle(
                      fontSize: 11, fontWeight: FontWeight.bold, color: color)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(verdict,
                  style: TextStyle(fontSize: 11, color: color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.grey.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'وضوح الباركود على ملصق ${settings.ticketWidthMm.toStringAsFixed(0)} مم '
            'بدقّة ${settings.ticketDpi.toStringAsFixed(0)} نقطة/بوصة:',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          row('باركود 8 أرقام', '61301234'),
          row('باركود 13 رقماً', '6130123456789'),
          const SizedBox(height: 4),
          const Text(
            'الأرقام القصيرة تُنتج خطوطاً أسمك فتُقرأ أسرع وأبعد. المنتجات '
            'الجديدة صار باركودها 8 أرقام تلقائياً.',
            style: TextStyle(fontSize: 10, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  Widget _report(PrinterProbe r) {
    if (r.error != null) {
      return _box(
        Colors.red,
        Icons.error_outline,
        'فشل الفحص',
        [Text(r.error!, style: const TextStyle(fontSize: 12))],
      );
    }

    final wasted = r.wastedLabels;
    final ok = r.accepted;

    return _box(
      ok ? Colors.green : Colors.red,
      ok ? Icons.check_circle_outline : Icons.error_outline,
      ok ? 'الدرايفر يقبل مقاس الملصق ✓' : 'الدرايفر يرفض مقاس الملصق',
      [
        _line('الطابعة المستعملة', _resolvedName ?? r.printerName),
        _line('دقّة الطابعة', '${r.dpiX} × ${r.dpiY} نقطة/بوصة'),
        _line('ورق الدرايفر الافتراضي',
            '${r.defaultWidthMm.toStringAsFixed(1)} × ${r.defaultHeightMm.toStringAsFixed(1)} مم'),
        _line('المقاس المطلوب',
            '${r.requestedWidthMm.toStringAsFixed(1)} × ${r.requestedHeightMm.toStringAsFixed(1)} مم'),
        _line('المقاس المطبَّق فعلاً',
            '${r.appliedWidthMm.toStringAsFixed(1)} × ${r.appliedHeightMm.toStringAsFixed(1)} مم'),
        const SizedBox(height: 6),
        Text(
          ok
              ? 'كل طباعة تتقدّم بمقدار ملصق واحد بالضبط. إن بقيت ملصقات فارغة '
                  'تخرج، فالسبب في إعدادات الطابعة نفسها (نوع الوسائط / كشف '
                  'الفجوة) لا في التطبيق — اضبط «الخطوة بين ملصقين» على المقاس '
                  'الحقيقي من بداية ملصق إلى بداية الذي يليه.'
              : 'كل طباعة تتقدّم بمقدار ${wasted.toStringAsFixed(1)} ملصق، '
                  'أي ${(wasted - 1).toStringAsFixed(1)} ملصق مهدور في كل مرة. '
                  'الدرايفر لا يقبل المقاس المخصّص: افتح خصائص الطابعة في ويندوز '
                  'وأنشئ مقاس ورق بأبعاد '
                  '${r.requestedWidthMm.toStringAsFixed(0)} × '
                  '${r.requestedHeightMm.toStringAsFixed(0)} مم واجعله الافتراضي.',
          style: const TextStyle(fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _box(Color color, IconData icon, String title, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 13, color: color)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }

  Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 1.5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 150,
              child: Text('$label:',
                  style: const TextStyle(fontSize: 11, color: Colors.grey)),
            ),
            Expanded(
              child: Text(value,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}
