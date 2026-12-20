import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../../../shared/utils/print_service.dart';
import '../../../../shared/utils/receipt_service.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/utils/print_helper.dart';
import '../../../orders/domain/models/order_model.dart';
import '../../../orders/utils/order_label_service.dart';
import '../../../sales/domain/models/sale_model.dart';
import '../../data/settings_repository.dart';
import '../../../../shared/widgets/device_mode_dialogs.dart';
import '../../../../shared/widgets/update_card.dart';
import '../widgets/printer_probe_card.dart';
import 'print_designer_screen.dart';
import '../../../sms/presentation/sms_settings_screen.dart';
import '../../domain/models/print_settings.dart';
import '../../data/print_design_repository.dart';

const _gold = Color(0xFFC6A449);

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  Uint8List? _receiptPreview;
  Uint8List? _ticketPreview;
  String _receiptSize = '';
  String _ticketSize = '';
  bool _building = false;
  List<Printer> _printers = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadPrinters();
      _rebuildPreviews();
    });
  }

  Future<void> _loadPrinters() async {
    final printers = await PrintService.listPrinters(refresh: true);
    if (mounted) setState(() => _printers = printers);
  }

  /// منتج وفاتورة وهميان لتوليد معاينة حقيقية من نفس كود الطباعة.
  static Product get _sampleProduct => Product(
        id: 'sample',
        name: 'عباية سوداء مطرّزة',
        barcode: '6130123456789',
        purchasePrice: 2000,
        sellPrice: 4500,
        quantity: 5,
        minQuantity: 1,
      );

  static Sale get _sampleSale => Sale(
        id: 'a1b2c3d4-0000-0000-0000-000000000000',
        items: [
          SaleItem(product: _sampleProduct, quantity: 1, unitPrice: 4500),
          SaleItem(
            product: Product(
              id: 's2',
              name: 'حجاب حرير',
              barcode: '1',
              purchasePrice: 500,
              sellPrice: 1200,
              quantity: 3,
              minQuantity: 1,
            ),
            quantity: 2,
            unitPrice: 1100,
          ),
        ],
        totalAmount: 6400,
        discount: 300,
        tax: 0,
        paymentMethod: 'نقدًا',
        timestamp: DateTime.now(),
        cashierId: 'preview',
        customerName: 'أمينة بن صالح',
        customerIsVip: true,
      );

  static StoreOrder get _sampleOrder => StoreOrder(
        id: 'preview',
        orderNumber: 'TB-2026-0001',
        type: 'purchase',
        customer: const OrderCustomer(
          fullName: 'أمينة بن صالح',
          phone: '0551234567',
          wilaya: 'باتنة',
          address: 'عين التوتة — حي النصر',
        ),
        items: const [
          OrderItem(
              productId: '1', name: 'روب حجاب كلوش', price: 4500, qty: 1, size: '44',
              color: 'كحلي'),
          OrderItem(productId: '2', name: 'حجاب حرير', price: 1200, qty: 2, color: 'بيج'),
        ],
        subtotal: 6900,
        total: 6900,
        deposit: const OrderDeposit(required: 1000, status: 'unpaid'),
        status: 'pending',
        createdAt: DateTime.now(),
      );

  Future<void> _rebuildPreviews() async {
    if (_building) return;
    setState(() => _building = true);
    final settings = ref.read(printSettingsProvider);
    try {
      final design = ref.read(printDesignProvider);
      final receipt = await ReceiptService.buildReceipt(_sampleSale,
          settings: settings, design: design);
      final ticket = await PrintHelper.buildBarcodeTicket(_sampleProduct,
          settings: settings, design: design);

      final receiptPng = await PrintService.rasterizeFirstPage(receipt.bytes, dpi: 200);
      final ticketPng = await PrintService.rasterizeFirstPage(ticket.bytes, dpi: 400);

      if (!mounted) return;
      setState(() {
        _receiptPreview = receiptPng;
        _ticketPreview = ticketPng;
        _receiptSize =
            '${receipt.widthMm.toStringAsFixed(1)} × ${receipt.heightMm.toStringAsFixed(1)} مم';
        _ticketSize =
            '${ticket.widthMm.toStringAsFixed(1)} × ${ticket.heightMm.toStringAsFixed(1)} مم';
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر بناء المعاينة: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _building = false);
    }
  }

  /// زرّ فتح المصمّم: كتابة حرّة تُسحب إلى أي مكان، وشعار.
  Widget _designButton(DesignTarget target) {
    final design = ref.watch(printDesignProvider);
    final (on, what) = switch (target) {
      DesignTarget.receipt => (design.receipt.enabled, 'الوصل'),
      DesignTarget.ticket => (design.ticket.enabled, 'التيكت'),
      DesignTarget.label => (design.label.enabled, 'ملصق الطلبية'),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          alignment: AlignmentDirectional.centerStart,
        ),
        icon: const Icon(Icons.design_services_outlined),
        label: Text(on
            ? 'تصميم $what: مفعّل — اضغط للتعديل'
            : 'صمّم $what بنفسك: كتابة حرّة وشعار'),
        onPressed: () async {
          await Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => PrintDesignerScreen(
              target: target,
              sampleSale: _sampleSale,
              sampleProduct: _sampleProduct,
              sampleOrder: _sampleOrder,
            ),
          ));
          if (mounted) _rebuildPreviews();
        },
      ),
    );
  }

  void _update(PrintSettings Function(PrintSettings) change) {
    final current = ref.read(printSettingsProvider);
    ref.read(printSettingsProvider.notifier).save(change(current));
    _rebuildPreviews();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(printSettingsProvider);
    final isWide = MediaQuery.sizeOf(context).width >= 1000;

    final forms = ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const UpdateTile(),
        const SizedBox(height: 12),
        _SecuritySection(),
        const SizedBox(height: 12),
        _VipSection(),
        const SizedBox(height: 12),
        const WorkHoursSection(),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            key: const Key('settings-sms'),
            leading: const Icon(Icons.sms_outlined, color: Color(0xFFB8860B)),
            title: const Text('الرسائل التلقائية (SMS)'),
            subtitle: const Text(
                'رسائل للفائزين في القرعة، للديون والدفعات والعربون — من شريحة هاتف تختاره.'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const SmsSettingsScreen())),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.point_of_sale),
            title: const Text('حاسوب بيع ثانٍ (كاشير محدود)'),
            subtitle: const Text(
                'يُفعَّل على الحاسوب الثاني نفسه: نفس الحساب، البيع فقط.'),
            onTap: () => showEnableCashierDialog(context, ref),
          ),
        ),
        const SizedBox(height: 12),
        _section(
          title: 'ورق نقطة البيع والتقارير',
          subtitle: 'لفّة غير مقصوصة — الطول يُحسب تلقائياً بطول الوصل',
          icon: Icons.receipt_long,
          children: [
            _designButton(DesignTarget.receipt),
            _printerPicker(
              label: 'طابعة الوصولات',
              value: settings.receiptPrinter,
              onChanged: (v) => _update((s) => s.copyWith(receiptPrinter: v)),
            ),
            _numRow([
              _num('عرض الورق (مم)', settings.receiptWidthMm,
                  (v) => _update((s) => s.copyWith(receiptWidthMm: v))),
              _num('تغذية بعد الوصل (مم)', settings.receiptFeedMm,
                  (v) => _update((s) => s.copyWith(receiptFeedMm: v))),
            ]),
            _numRow([
              _num('هامش يمين (مم)', settings.receiptMarginRightMm,
                  (v) => _update((s) => s.copyWith(receiptMarginRightMm: v))),
              _num('هامش يسار (مم)', settings.receiptMarginLeftMm,
                  (v) => _update((s) => s.copyWith(receiptMarginLeftMm: v))),
            ]),
            _numRow([
              _num('هامش أعلى (مم)', settings.receiptMarginTopMm,
                  (v) => _update((s) => s.copyWith(receiptMarginTopMm: v))),
              _num('تكبير الخط (×)', settings.receiptFontScale,
                  (v) => _update((s) => s.copyWith(receiptFontScale: v)),
                  min: 0.6, max: 2.0),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await ReceiptService.printReceipt(_sampleSale,
                    settings: ref.read(printSettingsProvider),
                    title: 'وصل تجريبي',
                    design: ref.read(printDesignProvider));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? 'أُرسل وصل تجريبي ✓' : 'فُتحت نافذة الطباعة'),
                  ));
                }
              },
              icon: const Icon(Icons.print),
              label: const Text('طباعة وصل تجريبي'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _section(
          title: 'ملصق الباركود (المخزون)',
          subtitle: 'ملصق مقصوص — يُطبع بالمقاس تماماً',
          icon: Icons.qr_code_2,
          children: [
            _designButton(DesignTarget.ticket),
            _printerPicker(
              label: 'طابعة الملصقات',
              value: settings.ticketPrinter,
              onChanged: (v) => _update((s) => s.copyWith(ticketPrinter: v)),
              emptyLabel: 'نفس طابعة الوصولات',
            ),
            _numRow([
              _num('عرض الملصق (مم)', settings.ticketWidthMm,
                  (v) => _update((s) => s.copyWith(ticketWidthMm: v))),
              _num('ارتفاع الملصق (مم)', settings.ticketHeightMm,
                  (v) => _update((s) => s.copyWith(ticketHeightMm: v))),
            ]),
            _numRow([
              _num('الخطوة بين ملصقين (مم)', settings.ticketPitchMm,
                  (v) => _update((s) => s.copyWith(ticketPitchMm: v)), min: 0, max: 200),
              _num('دقّة الطابعة (نقطة/بوصة)', settings.ticketDpi,
                  (v) => _update((s) => s.copyWith(ticketDpi: v)), min: 100, max: 600),
              _num('هامش داخلي (مم)', settings.ticketMarginMm,
                  (v) => _update((s) => s.copyWith(ticketMarginMm: v)), min: 0, max: 5),
            ]),
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'الخطوة = من بداية ملصق إلى بداية الذي يليه (الملصق + الفجوة). '
                'صفر = نفس ارتفاع الملصق. اضبطها إن خرجت ملصقات فارغة بين كل طباعتين.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: PrinterProbeCard(),
            ),
            _numRow([
              _num('إزاحة أفقية (مم)', settings.ticketOffsetXMm,
                  (v) => _update((s) => s.copyWith(ticketOffsetXMm: v)), min: -30, max: 30),
              _num('إزاحة رأسية (مم)', settings.ticketOffsetYMm,
                  (v) => _update((s) => s.copyWith(ticketOffsetYMm: v)), min: -30, max: 30),
            ]),
            SwitchListTile(
              value: settings.ticketShowFrame,
              onChanged: (v) => _update((s) => s.copyWith(ticketShowFrame: v)),
              contentPadding: EdgeInsets.zero,
              activeThumbColor: _gold,
              title: const Text('إطار المعايرة'),
              subtitle: const Text('يرسم حدود الملصق لضبط الإزاحة — أطفئه بعد الضبط',
                  style: TextStyle(fontSize: 11)),
            ),
            _numRow([
              _num('خط السعر (pt)', settings.ticketPriceFontPt,
                  (v) => _update((s) => s.copyWith(ticketPriceFontPt: v)),
                  min: 3, max: 12),
            ]),
            _numRow([
              _num('خط الاسم (pt)', settings.ticketNameFontPt,
                  (v) => _update((s) => s.copyWith(ticketNameFontPt: v)), min: 3, max: 14),
              _num('خط الأرقام (pt)', settings.ticketCodeFontPt,
                  (v) => _update((s) => s.copyWith(ticketCodeFontPt: v)), min: 3, max: 12),
            ]),
            SwitchListTile(
              value: settings.ticketShowPrice,
              onChanged: (v) => _update((s) => s.copyWith(ticketShowPrice: v)),
              contentPadding: EdgeInsets.zero,
              activeThumbColor: _gold,
              title: const Text('إظهار السعر'),
            ),
            SwitchListTile(
              value: settings.ticketShowStoreName,
              onChanged: (v) => _update((s) => s.copyWith(ticketShowStoreName: v)),
              contentPadding: EdgeInsets.zero,
              activeThumbColor: _gold,
              title: const Text('إظهار اسم المحل'),
              subtitle: const Text('يصغّر بقية العناصر — أطفئه إن كان الملصق صغيراً',
                  style: TextStyle(fontSize: 11)),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await PrintHelper.printBarcodeTicket(_sampleProduct,
                    settings: ref.read(printSettingsProvider),
                    design: ref.read(printDesignProvider));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? 'أُرسل ملصق تجريبي ✓' : 'فُتحت نافذة الطباعة'),
                  ));
                }
              },
              icon: const Icon(Icons.print),
              label: const Text('طباعة ملصق تجريبي'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _section(
          title: 'ملصق طلبيات المتجر الإلكتروني',
          subtitle: 'ملصق كبير يُلصق على الطرد — الافتراضي 100×150 مم',
          icon: Icons.local_shipping_outlined,
          children: [
            _designButton(DesignTarget.label),
            _printerPicker(
              label: 'طابعة ملصقات الطلبات',
              value: settings.orderLabelPrinter,
              onChanged: (v) => _update((s) => s.copyWith(orderLabelPrinter: v)),
              emptyLabel: 'نفس طابعة الوصولات',
            ),
            _numRow([
              _num('العرض (مم)', settings.orderLabelWidthMm,
                  (v) => _update((s) => s.copyWith(orderLabelWidthMm: v))),
              _num('الارتفاع (مم)', settings.orderLabelHeightMm,
                  (v) => _update((s) => s.copyWith(orderLabelHeightMm: v))),
            ]),
            _numRow([
              _num('هامش داخلي (مم)', settings.orderLabelMarginMm,
                  (v) => _update((s) => s.copyWith(orderLabelMarginMm: v)), min: 0, max: 15),
              _num('تكبير الخط (×)', settings.orderLabelFontScale,
                  (v) => _update((s) => s.copyWith(orderLabelFontScale: v)),
                  min: 0.6, max: 2.0),
            ]),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await OrderLabelService.printLabel(_sampleOrder,
                    settings: ref.read(printSettingsProvider),
                    design: ref.read(printDesignProvider));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                    content: Text(ok ? 'أُرسل ملصق تجريبي ✓' : 'فُتحت نافذة الطباعة'),
                  ));
                }
              },
              icon: const Icon(Icons.print),
              label: const Text('طباعة ملصق طلبية تجريبي'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextButton.icon(
          onPressed: () async {
            await ref.read(printSettingsProvider.notifier).resetToDefaults();
            _rebuildPreviews();
          },
          icon: const Icon(Icons.restore, color: Colors.red),
          label: const Text('استعادة القيم الافتراضية', style: TextStyle(color: Colors.red)),
        ),
        const SizedBox(height: 24),
      ],
    );

    final preview = _PreviewPane(
      receipt: _receiptPreview,
      ticket: _ticketPreview,
      receiptSize: _receiptSize,
      ticketSize: _ticketSize,
      building: _building,
      onRefresh: _rebuildPreviews,
    );

    return Scaffold(
      drawer: const AppNavigationDrawer(),
      appBar: AppBar(
        title: const Text('الإعدادات'),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: isWide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: forms),
                const VerticalDivider(width: 1),
                SizedBox(width: 380, child: preview),
              ],
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                SizedBox(height: 460, child: preview),
                const Divider(height: 1),
                SizedBox(
                  height: MediaQuery.sizeOf(context).height,
                  child: forms,
                ),
              ],
            ),
    );
  }

  Widget _section({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: const Color(0xFFA2829F)),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Text(subtitle,
                        style: const TextStyle(fontSize: 11, color: Colors.grey)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _numRow(List<Widget> fields) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          for (int i = 0; i < fields.length; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(child: fields[i]),
          ],
          if (fields.length == 1) const Spacer(),
        ],
      ),
    );
  }

  Widget _num(
    String label,
    double value,
    void Function(double) onChanged, {
    double min = 1,
    double max = 300,
  }) {
    return _NumberField(
      label: label,
      value: value,
      min: min,
      max: max,
      onChanged: onChanged,
    );
  }

  Widget _printerPicker({
    required String label,
    required String value,
    required void Function(String) onChanged,
    String emptyLabel = 'الطابعة الافتراضية للنظام',
  }) {
    final names = _printers.map((p) => p.name).toSet().toList();
    final current = names.contains(value) ? value : '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: current,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: label,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                DropdownMenuItem(value: '', child: Text(emptyLabel)),
                ...names.map((n) => DropdownMenuItem(
                    value: n, child: Text(n, overflow: TextOverflow.ellipsis))),
              ],
              onChanged: (v) => onChanged(v ?? ''),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'تحديث قائمة الطابعات',
            onPressed: _loadPrinters,
          ),
        ],
      ),
    );
  }
}

/// حقل رقمي بأزرار + و − وخطوة دقيقة.
class _NumberField extends StatefulWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final void Function(double) onChanged;

  const _NumberField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  State<_NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<_NumberField> {
  late TextEditingController _controller;

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _fmt(widget.value));
  }

  @override
  void didUpdateWidget(covariant _NumberField old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value && _fmt(widget.value) != _controller.text) {
      _controller.text = _fmt(widget.value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _commit(double v) {
    final clamped = v.clamp(widget.min, widget.max).toDouble();
    _controller.text = _fmt(clamped);
    widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      style: const TextStyle(color: Color(0xFF4A3546), fontSize: 13),
      decoration: InputDecoration(
        labelText: widget.label,
        border: const OutlineInputBorder(),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        suffixIcon: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: () => _commit(widget.value - 0.5),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.remove, size: 16),
              ),
            ),
            InkWell(
              onTap: () => _commit(widget.value + 0.5),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.add, size: 16),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
      onSubmitted: (t) => _commit(double.tryParse(t) ?? widget.value),
      onTapOutside: (_) {
        final parsed = double.tryParse(_controller.text);
        if (parsed != null && parsed != widget.value) _commit(parsed);
        FocusScope.of(context).unfocus();
      },
    );
  }
}

/// لوحة المعاينة — صورة مولّدة من نفس ملف PDF الذي سيُطبع.
class _PreviewPane extends StatelessWidget {
  final Uint8List? receipt;
  final Uint8List? ticket;
  final String receiptSize;
  final String ticketSize;
  final bool building;
  final VoidCallback onRefresh;

  const _PreviewPane({
    required this.receipt,
    required this.ticket,
    required this.receiptSize,
    required this.ticketSize,
    required this.building,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFEDE9EC),
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Icon(Icons.visibility, size: 18, color: Color(0xFFA2829F)),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('كيف ستخرج الطباعة',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ),
              if (building)
                const SizedBox(
                    width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              else
                IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  tooltip: 'تحديث المعاينة',
                  onPressed: onRefresh,
                ),
            ],
          ),
          const Text('الصورة مولّدة من نفس الملف الذي يُرسَل للطابعة',
              style: TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 14),

          _label('وصل نقطة البيع', receiptSize),
          const SizedBox(height: 6),
          _paper(child: receipt),

          const SizedBox(height: 20),
          _label('ملصق الباركود', ticketSize),
          const SizedBox(height: 6),
          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 260),
              child: _paper(child: ticket),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'الملصق معروض مكبّراً. المهم أن يملأ المحتوى الإطار بلا خروج عنه '
            'وبلا فراغ كبير.',
            style: TextStyle(fontSize: 11, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _label(String title, String size) => Row(
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const Spacer(),
          if (size.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: _gold.withOpacity(0.18),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(size,
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF8A6D22))),
            ),
        ],
      );

  Widget _paper({required Uint8List? child}) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade400),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.12), blurRadius: 10, offset: const Offset(0, 3)),
        ],
      ),
      child: child == null
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: Text('جارٍ التحضير...', style: TextStyle(color: Colors.grey))),
            )
          : Image.memory(child, fit: BoxFit.fitWidth),
    );
  }
}

class _SecuritySection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(storeSettingsProvider).value ?? const StoreSettings();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.black.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(settings.isLocked ? Icons.lock : Icons.lock_open,
                  size: 18, color: settings.isLocked ? Colors.green : Colors.grey),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('الرقم السرّي',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            settings.isLocked
                ? 'مفعّل — يُطلب عند فتح الإعدادات والمخزون والتقارير'
                : 'غير مفعّل — الأقسام مفتوحة للجميع',
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _changePin(context, ref, settings),
                  icon: const Icon(Icons.password, size: 18),
                  label: Text(settings.isLocked ? 'تغيير الرقم' : 'تفعيل القفل'),
                ),
              ),
              if (settings.isLocked) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () => _removePin(context, ref),
                  child: const Text('إلغاء القفل'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _changePin(
      BuildContext context, WidgetRef ref, StoreSettings settings) async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(settings.isLocked ? 'تغيير الرقم السرّي' : 'تفعيل الرقم السرّي'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (settings.isLocked) ...[
                TextField(
                  controller: oldCtrl,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'الرقم الحالي', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: newCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'الرقم الجديد', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'تأكيد الرقم الجديد', border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ')),
        ],
      ),
    );

    if (ok != true || !context.mounted) return;

    if (settings.isLocked && hashPin(oldCtrl.text) != settings.pinHash) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقم الحالي غير صحيح'), backgroundColor: Colors.red),
      );
      return;
    }
    if (newCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقم يجب أن يكون 4 خانات على الأقل'),
            backgroundColor: Colors.red),
      );
      return;
    }
    if (newCtrl.text != confirmCtrl.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقمان غير متطابقين'), backgroundColor: Colors.red),
      );
      return;
    }

    await ref.read(settingsRepositoryProvider).setPin(newCtrl.text.trim());
    // يبقى قسم الإعدادات مفتوحاً فقط — المخزون والتقارير يطلبان الرقم بنفسيهما.
    ref.read(unlockedSectionsProvider.notifier).unlock('الإعدادات');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم حفظ الرقم السرّي ✓'), backgroundColor: Colors.green),
      );
    }
  }

  Future<void> _removePin(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إلغاء القفل'),
        content: const Text('ستصبح الإعدادات والمخزون والتقارير مفتوحة لأي مستخدم. متابعة؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('تراجع')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('إلغاء القفل', style: TextStyle(color: Colors.red))),
        ],
      ),
    );
    if (confirm != true) return;
    await ref.read(settingsRepositoryProvider).setPin('');
  }
}

class _VipSection extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final percent = ref.watch(vipDiscountPercentProvider);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _gold.withOpacity(0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.workspace_premium, size: 18, color: Color(0xFFB8860B)),
              SizedBox(width: 8),
              Expanded(
                child: Text('تخفيض زبائن VIP',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text('يُطبَّق تلقائياً على الفاتورة عند اختيار زبون VIP فقط',
              style: TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 12),
          _NumberField(
            label: 'نسبة التخفيض (٪)',
            value: percent,
            min: 0,
            max: 90,
            onChanged: (v) => ref.read(settingsRepositoryProvider).setVipDiscount(v),
          ),
        ],
      ),
    );
  }
}

/// مدّة اليوم ونصف اليوم: منها يعرف التطبيق كم يوماً عمل كل عامل.
class WorkHoursSection extends ConsumerWidget {
  const WorkHoursSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hours = ref.watch(workHoursProvider);
    SettingsRepository repo() => ref.read(settingsRepositoryProvider);
    const teal = Color(0xFF0F766E);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: teal.withOpacity(0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: teal.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.schedule, size: 18, color: teal),
              SizedBox(width: 8),
              Expanded(
                child: Text('دوام العمال',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'يجمع التطبيق ساعات كل عامل بين الدخول والخروج: من بلغ ساعات اليوم '
            'الكامل يُحسب له يوم، ومن بلغ ساعات نصف اليوم يُحسب له نصف يوم، '
            'وأقلّ من ذلك لا يُحسب. 0 = الحساب بالصباح والمساء كما كان.',
            style: TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _NumberField(
                  label: 'ساعات اليوم الكامل',
                  value: hours.fullDay,
                  min: 0,
                  max: 24,
                  onChanged: (v) => repo().setWorkHours(fullDay: v),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _NumberField(
                  label: 'ساعات نصف اليوم',
                  value: hours.halfDay,
                  min: 0,
                  max: 24,
                  onChanged: (v) => repo().setWorkHours(halfDay: v),
                ),
              ),
            ],
          ),
          if (hours.enabled &&
              (hours.halfDay <= 0 || hours.halfDay >= hours.fullDay))
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'نصف اليوم غير مفعّل: اجعله أكبر من 0 وأقلّ من اليوم الكامل.',
                style: TextStyle(fontSize: 11, color: Colors.orange),
              ),
            ),
        ],
      ),
    );
  }
}
