import 'dart:async';

import 'package:barcode_widget/barcode_widget.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../shared/utils/pdf_fonts.dart';
import '../../../../shared/utils/print_service.dart';
import '../../../../shared/utils/receipt_service.dart';
import '../../../inventory/domain/models/product_model.dart';
import '../../../inventory/utils/print_helper.dart';
import '../../../orders/domain/models/order_model.dart';
import '../../../orders/utils/order_label_service.dart';
import '../../../sales/domain/models/sale_model.dart';
import '../../data/print_design_repository.dart';
import '../../data/settings_repository.dart';
import '../../domain/models/print_design.dart';
import '../../domain/models/print_settings.dart';
import '../../utils/logo_image.dart';

enum DesignTarget { receipt, ticket, label }

const _ptToMm = 25.4 / 72;
const _accent = Color(0xFF2563EB);

/// مصمّم الوصل أو التيكت أو ملصق الطلبية: كتابة حرّة تُسحب بالفأرة أو بالإصبع إلى أي مكان،
/// وشعار، مع معاينة الطباعة الفعلية.
class PrintDesignerScreen extends ConsumerStatefulWidget {
  final DesignTarget target;
  final Sale sampleSale;
  final Product sampleProduct;

  /// طلبية المعاينة، لازمة لتصميم الملصق.
  final StoreOrder? sampleOrder;

  /// معاينة PDF الحقيقية (تحتاج إضافة الطباعة؛ تُطفأ في الاختبارات).
  final bool livePreview;

  const PrintDesignerScreen({
    super.key,
    required this.target,
    required this.sampleSale,
    required this.sampleProduct,
    this.sampleOrder,
    this.livePreview = true,
  });

  @override
  ConsumerState<PrintDesignerScreen> createState() =>
      _PrintDesignerScreenState();
}

class _PrintDesignerScreenState extends ConsumerState<PrintDesignerScreen> {
  late PrintDesign _design;
  late String _zone;
  String? _selected;
  bool _dirty = false;
  bool _holding = false;
  Uint8List? _preview;
  Timer? _previewTimer;
  final _text = TextEditingController();

  // فكّ base64 للشعار مرّة واحدة لكل شعار.
  String _logoKey = '';
  Uint8List? _logo;

  bool get _isLabel => widget.target == DesignTarget.label;

  /// الوصل والملصق: رأس وأسفل حرّان. التيكت: مساحة واحدة.
  bool get _zoned => widget.target != DesignTarget.ticket;

  @override
  void initState() {
    super.initState();
    _design = ref.read(printDesignProvider);
    _zone = _zoned ? 'header' : 'ticket';
    if (!_zoned && _design.ticket.items.isEmpty) {
      _design = _design.copyWith(
        ticket: _design.ticket.copyWith(
            items: TicketDesign.classic(ref.read(printSettingsProvider)).items),
      );
    }
    _schedulePreview();
  }

  @override
  void dispose() {
    _previewTimer?.cancel();
    _text.dispose();
    super.dispose();
  }

  Uint8List? get _logoBytes {
    if (_design.logo != _logoKey) {
      _logoKey = _design.logo;
      _logo = _design.logoBytes;
    }
    return _logo;
  }

  // ───────────── البيانات ─────────────

  List<DesignItem> _items(String zone) {
    if (zone == 'ticket') return _design.ticket.withBarcode;
    if (_isLabel && zone == 'footer') return _design.label.footerWithBarcode;
    return _zoneOf(zone).items;
  }

  void _setItems(String zone, List<DesignItem> items) {
    if (zone == 'ticket') {
      _design =
          _design.copyWith(ticket: _design.ticket.copyWith(items: items));
      _changed();
    } else {
      _setZone(zone, _zoneOf(zone).copyWith(items: items));
    }
  }

  DesignItem? get _current => _selected == null
      ? null
      : _items(_zone).where((i) => i.id == _selected).firstOrNull;

  void _update(DesignItem item) => _setItems(
      _zone, [for (final i in _items(_zone)) i.id == item.id ? item : i]);

  void _select(String zone, String? id) {
    setState(() {
      _zone = zone;
      _selected = id;
    });
    final item = _current;
    if (item != null && item.type == DesignItemType.text) {
      _text.value = TextEditingValue(
        text: item.text,
        selection: TextSelection.collapsed(offset: item.text.length),
      );
    }
  }

  void _changed() {
    setState(() => _dirty = true);
    _schedulePreview();
  }

  bool get _enabled => switch (widget.target) {
        DesignTarget.receipt => _design.receipt.enabled,
        DesignTarget.ticket => _design.ticket.enabled,
        DesignTarget.label => _design.label.enabled,
      };

  void _setEnabled(bool on) {
    _design = switch (widget.target) {
      DesignTarget.receipt =>
        _design.copyWith(receipt: _design.receipt.copyWith(enabled: on)),
      DesignTarget.ticket =>
        _design.copyWith(ticket: _design.ticket.copyWith(enabled: on)),
      DesignTarget.label =>
        _design.copyWith(label: _design.label.copyWith(enabled: on)),
    };
    _changed();
  }

  String get _font => switch (widget.target) {
        DesignTarget.receipt => _design.receipt.font,
        DesignTarget.ticket => _design.ticket.font,
        DesignTarget.label => _design.label.font,
      };

  void _setFont(String id) {
    _design = switch (widget.target) {
      DesignTarget.receipt =>
        _design.copyWith(receipt: _design.receipt.copyWith(font: id)),
      DesignTarget.ticket =>
        _design.copyWith(ticket: _design.ticket.copyWith(font: id)),
      DesignTarget.label =>
        _design.copyWith(label: _design.label.copyWith(font: id)),
    };
    _changed();
  }

  DesignZone _zoneOf(String zone) {
    final header = zone == 'header';
    if (_isLabel) {
      return header ? _design.label.header : _design.label.footer;
    }
    return header ? _design.receipt.header : _design.receipt.footer;
  }

  void _setZone(String zone, DesignZone z) {
    final header = zone == 'header';
    _design = _isLabel
        ? _design.copyWith(
            label: _design.label.copyWith(
                header: header ? z : null, footer: header ? null : z))
        : _design.copyWith(
            receipt: _design.receipt.copyWith(
                header: header ? z : null, footer: header ? null : z));
    _changed();
  }

  void _setZoneHeight(String zone, double mm) =>
      _setZone(zone, _zoneOf(zone).copyWith(heightMm: mm));

  // ───────────── المعاينة ─────────────

  void _schedulePreview() {
    if (!widget.livePreview) return;
    _previewTimer?.cancel();
    _previewTimer = Timer(const Duration(milliseconds: 350), _buildPreview);
  }

  Future<void> _buildPreview() async {
    final settings = ref.read(printSettingsProvider);
    // المعاينة تعرض التصميم دائماً، حتى قبل تفعيله للطباعة.
    final design = _design.copyWith(
      receipt: _design.receipt.copyWith(enabled: true),
      ticket: _design.ticket.copyWith(enabled: true),
      label: _design.label.copyWith(enabled: true),
    );
    try {
      final doc = switch (widget.target) {
        DesignTarget.receipt => await ReceiptService.buildReceipt(
            widget.sampleSale,
            settings: settings,
            design: design),
        DesignTarget.ticket => await PrintHelper.buildBarcodeTicket(
            widget.sampleProduct,
            settings: settings,
            design: design),
        DesignTarget.label => await OrderLabelService.build(
            widget.sampleOrder!,
            settings: settings,
            design: design),
      };
      final png = await PrintService.rasterizeFirstPage(doc.bytes,
          dpi: widget.target == DesignTarget.ticket ? 400 : 200);
      if (mounted) setState(() => _preview = png);
    } catch (e) {
      debugPrint('design preview failed -> $e');
    }
  }

  // ───────────── الأفعال ─────────────

  void _addText() {
    if (_zoned && _zoneOf(_zone).heightMm < 8) _setZoneHeight(_zone, 15);
    final item = DesignItem(
        id: newDesignId(), text: 'اكتب هنا', fontPt: _zoned ? 9 : 7);
    _setItems(_zone, [..._items(_zone), item]);
    _select(_zone, item.id);
  }

  Future<void> _pickLogo() async {
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery);
    } catch (e) {
      _snack('تعذّر فتح الصور: $e', error: true);
      return;
    }
    if (file == null) return;
    final encoded = await compute(prepareLogo, await file.readAsBytes());
    if (!mounted) return;
    if (encoded == null) {
      _snack('تعذّرت قراءة الصورة — جرّب PNG أو JPG', error: true);
      return;
    }
    _design = _design.copyWith(logo: encoded);
    final hasLogo =
        _items(_zone).any((i) => i.type == DesignItemType.logo);
    if (!hasLogo) {
      if (_zoned && _zoneOf(_zone).heightMm < 8) _setZoneHeight(_zone, 20);
      final item = DesignItem(
        id: newDesignId(),
        type: DesignItemType.logo,
        x: 0.5,
        y: 0,
        size: _zoned ? 0.35 : 0.3,
      );
      _setItems(_zone, [..._items(_zone), item]);
      _select(_zone, item.id);
    } else {
      _changed();
    }
  }

  void _removeLogo() {
    bool keep(DesignItem i) => i.type != DesignItemType.logo;
    _design = _design.copyWith(
      logo: '',
      receipt: _design.receipt.copyWith(
        header: _design.receipt.header
            .copyWith(items: _design.receipt.header.items.where(keep).toList()),
        footer: _design.receipt.footer
            .copyWith(items: _design.receipt.footer.items.where(keep).toList()),
      ),
      ticket: _design.ticket
          .copyWith(items: _design.ticket.items.where(keep).toList()),
      label: _design.label.copyWith(
        header: _design.label.header
            .copyWith(items: _design.label.header.items.where(keep).toList()),
        footer: _design.label.footer
            .copyWith(items: _design.label.footer.items.where(keep).toList()),
      ),
    );
    _selected = null;
    _changed();
  }

  void _delete(DesignItem item) {
    _setItems(_zone, _items(_zone).where((i) => i.id != item.id).toList());
    setState(() => _selected = null);
  }

  Future<void> _restore() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('الرجوع إلى الشكل الأصلي؟'),
        content: const Text('تُمسح كل الكتابات التي أضفتها في هذا التصميم.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('تراجع')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('نعم، أرجعه')),
        ],
      ),
    );
    if (ok != true) return;
    _design = switch (widget.target) {
      DesignTarget.receipt => _design.copyWith(
          receipt: ReceiptDesign(enabled: _design.receipt.enabled)),
      DesignTarget.ticket => _design.copyWith(
          ticket: TicketDesign.classic(ref.read(printSettingsProvider))
              .copyWith(enabled: _design.ticket.enabled)),
      DesignTarget.label => _design.copyWith(
          label: LabelDesign(enabled: _design.label.enabled)),
    };
    _selected = null;
    _changed();
  }

  void _save() {
    ref.read(printDesignProvider.notifier).save(_design);
    setState(() => _dirty = false);
    _snack(_enabled
        ? 'حُفظ التصميم ✓ — تُطبع به كل الأجهزة'
        : 'حُفظ التصميم ✓ — فعّله ليُطبع به');
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.red : Colors.green,
    ));
  }

  Future<bool> _confirmLeave() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('لم تحفظ التصميم'),
        content: const Text('هل تحفظ التغييرات قبل الخروج؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'stay'),
              child: const Text('البقاء')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, 'drop'),
              child: const Text('خروج بلا حفظ')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('حفظ وخروج')),
        ],
      ),
    );
    if (choice == 'save') _save();
    return choice == 'save' || choice == 'drop';
  }

  // ───────────── السحب ─────────────

  void _drag(String zone, String id, Offset delta, Size self, Size canvas) {
    final item = _items(zone).where((i) => i.id == id).firstOrNull;
    if (item == null) return;
    final freeX = canvas.width - self.width;
    final freeY = canvas.height - self.height;
    _zone = zone;
    _update(item.copyWith(
      x: freeX > 0 ? item.x + delta.dx / freeX : item.x,
      y: freeY > 0 ? item.y + delta.dy / freeY : item.y,
    ));
  }

  /// يلتصق بالحافة أو الوسط إن اقترب منهما، لسهولة المحاذاة.
  void _snap(String zone, String id) {
    final item = _items(zone).where((i) => i.id == id).firstOrNull;
    if (item == null) return;
    double snap(double v) {
      for (final s in const [0.0, 0.5, 1.0]) {
        if ((v - s).abs() < 0.025) return s;
      }
      return v;
    }

    _zone = zone;
    _update(item.copyWith(x: snap(item.x), y: snap(item.y)));
  }

  // ───────────── الواجهة ─────────────

  Map<String, String> get _values => switch (widget.target) {
        DesignTarget.receipt =>
          ReceiptService.designValues(widget.sampleSale, 'وصل بيع'),
        DesignTarget.ticket => PrintHelper.designValues(widget.sampleProduct),
        DesignTarget.label =>
          OrderLabelService.designValues(widget.sampleOrder!),
      };

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(printSettingsProvider);
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = await _confirmLeave();
        if (leave && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(switch (widget.target) {
            DesignTarget.receipt => 'تصميم الوصل',
            DesignTarget.ticket => 'تصميم التيكت',
            DesignTarget.label => 'تصميم ملصق الطلبية',
          }),
          actions: [
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilledButton.icon(
                onPressed: _dirty ? _save : null,
                icon: const Icon(Icons.save_outlined),
                label: const Text('حفظ'),
              ),
            ),
          ],
        ),
        body: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth >= 900;
          final physics = _holding
              ? const NeverScrollableScrollPhysics()
              : const ClampingScrollPhysics();
          final editor = [
            _header(),
            const SizedBox(height: 8),
            _toolbar(),
            const SizedBox(height: 12),
            ..._canvases(settings,
                wide ? 460 : (box.maxWidth - 32).clamp(200, 460).toDouble(),
                inlineProps: !wide),
          ];
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ListView(
                    physics: physics,
                    padding: const EdgeInsets.all(16),
                    children: editor,
                  ),
                ),
                SizedBox(
                  width: 400,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_current case final item?) ...[
                        _props(item),
                        const SizedBox(height: 12),
                      ],
                      _previewPanel(),
                    ],
                  ),
                ),
              ],
            );
          }
          return ListView(
            physics: physics,
            padding: const EdgeInsets.all(16),
            children: [...editor, const SizedBox(height: 16), _previewPanel()],
          );
        }),
      ),
    );
  }

  Widget _header() => Card(
        child: Column(
          children: [
            SwitchListTile(
              value: _enabled,
              onChanged: _setEnabled,
              title: const Text('الطباعة بهذا التصميم',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(_enabled
                  ? 'كل ${switch (widget.target) {
                      DesignTarget.receipt => 'الوصولات',
                      DesignTarget.ticket => 'التيكات',
                      DesignTarget.label => 'ملصقات الطلبيات',
                    }} تُطبع بتصميمك'
                  : 'متوقّف: يُطبع الشكل الأصلي'),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: _fontPicker(
                key: ValueKey('design-font-$_font'),
                label: switch (widget.target) {
                  DesignTarget.receipt => 'خط الوصل كله',
                  DesignTarget.ticket => 'خط التيكت كله',
                  DesignTarget.label => 'خط الملصق كله',
                },
                value: PrintFont.of(_font).id,
                onChanged: _setFont,
              ),
            ),
          ],
        ),
      );

  /// قائمة الخطوط، وكل خط مكتوب بشكله.
  Widget _fontPicker({
    Key? key,
    required String label,
    required String value,
    required ValueChanged<String> onChanged,
    bool allowDefault = false,
  }) =>
      DropdownButtonFormField<String>(
        key: key,
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          if (allowDefault)
            const DropdownMenuItem(value: '', child: Text('نفس خط التصميم')),
          for (final f in PrintFont.all)
            DropdownMenuItem(
              value: f.id,
              child: Text(f.label,
                  style: TextStyle(fontFamily: f.family, fontSize: 16)),
            ),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      );

  Widget _toolbar() {
    final hasLogo = _design.logo.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_zoned)
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                      value: 'header',
                      label: Text(_isLabel ? 'رأس الملصق' : 'رأس الوصل')),
                  ButtonSegment(
                      value: 'footer',
                      label: Text(_isLabel ? 'أسفل الملصق' : 'أسفل الوصل')),
                ],
                selected: {_zone},
                onSelectionChanged: (s) => _select(s.first, null),
              ),
            FilledButton.tonalIcon(
              onPressed: _addText,
              icon: const Icon(Icons.text_fields),
              label: const Text('إضافة كتابة'),
            ),
            FilledButton.tonalIcon(
              onPressed: _pickLogo,
              icon: const Icon(Icons.image_outlined),
              label: Text(hasLogo ? 'تغيير الشعار' : 'إضافة شعار'),
            ),
            if (hasLogo)
              TextButton.icon(
                onPressed: _removeLogo,
                icon: const Icon(Icons.hide_image_outlined),
                label: const Text('حذف الشعار'),
              ),
            TextButton.icon(
              onPressed: _restore,
              icon: const Icon(Icons.restart_alt),
              label: const Text('الشكل الأصلي'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'اسحب أي كتابة أو الشعار بالفأرة أو بإصبعك إلى المكان الذي تريده، '
          'واضغط عليها لتغيير نصّها وحجمها.',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
      ],
    );
  }

  /// على الهاتف تظهر خصائص العنصر المختار تحت مساحته مباشرة.
  List<Widget> _propsBelow(String zone, bool inline) {
    final item = _current;
    if (!inline || item == null || _zone != zone) return const [];
    return [const SizedBox(height: 8), _props(item)];
  }

  List<Widget> _canvases(PrintSettings s, double maxWidth,
      {required bool inlineProps}) {
    if (_zoned) {
      final widthMm = _isLabel
          ? s.orderLabelWidthMm - 2 * s.orderLabelMarginMm
          : s.receiptWidthMm - s.receiptMarginLeftMm - s.receiptMarginRightMm;
      final what = _isLabel ? 'الملصق' : 'الوصل';
      // الملصق ورقة محدودة: ما يبقى بين الرأس والأسفل للمحتويات.
      final maxMm = _isLabel
          ? (s.orderLabelHeightMm - 2 * s.orderLabelMarginMm)
              .clamp(10.0, DesignZone.maxHeightMm)
              .toDouble()
          : DesignZone.maxHeightMm;
      final printed =
          _isLabel ? OrderLabelService.zoneHeights(_design.label, s) : null;
      final middleMm = printed == null
          ? 22.0
          : (s.orderLabelHeightMm -
                  2 * s.orderLabelMarginMm -
                  printed.header -
                  printed.footer)
              .clamp(8.0, maxMm)
              .toDouble();
      final pxPerMm = maxWidth / widthMm;
      Widget zone(String key, String label, double min) {
        final z = _zoneOf(key);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            if (z.heightMm > 0)
              _canvas(
                  key,
                  widthMm,
                  // كما سيُطبع: لا يتجاوز الملصق.
                  printed == null
                      ? z.heightMm
                      : (key == 'header' ? printed.header : printed.footer),
                  pxPerMm)
            else
              const Center(
                child: Text('مخفي — زِد الارتفاع لإظهاره',
                    style: TextStyle(color: Colors.grey)),
              ),
            ..._propsBelow(key, inlineProps),
            Row(
              children: [
                Text('الارتفاع: ${z.heightMm.toStringAsFixed(0)} مم',
                    style: const TextStyle(fontSize: 12)),
                Expanded(
                  child: Slider(
                    value: z.heightMm.clamp(min, maxMm).toDouble(),
                    min: min,
                    max: maxMm,
                    divisions: maxMm.toInt(),
                    onChanged: (v) => _setZoneHeight(key, v.roundToDouble()),
                  ),
                ),
              ],
            ),
          ],
        );
      }

      return [
        zone('header', 'رأس $what', 0),
        Center(
          child: Container(
            width: maxWidth,
            height: middleMm * pxPerMm,
            alignment: Alignment.center,
            color: Colors.grey.shade200,
            child: Text(
              _isLabel
                  ? 'محتويات الطرد\nتُكتب هنا تلقائياً'
                  : 'المنتجات والمجاميع\nتُكتب هنا تلقائياً',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54),
            ),
          ),
        ),
        const SizedBox(height: 10),
        zone('footer', 'أسفل $what', 0),
      ];
    }

    final widthMm = s.ticketWidthMm - 2 * s.ticketMarginMm;
    final heightMm = s.ticketHeightMm - 2 * s.ticketMarginMm;
    final pxPerMm = [maxWidth / widthMm, 320 / heightMm]
        .reduce((a, b) => a < b ? a : b);
    return [
      Text('الملصق ${s.ticketWidthMm.toStringAsFixed(0)} × '
          '${s.ticketHeightMm.toStringAsFixed(0)} مم',
          style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 4),
      _canvas('ticket', widthMm, heightMm, pxPerMm),
      ..._propsBelow('ticket', inlineProps),
    ];
  }

  Widget _canvas(String zone, double widthMm, double heightMm, double pxPerMm) {
    final size = Size(widthMm * pxPerMm, heightMm * pxPerMm);
    final s = ref.read(printSettingsProvider);
    final values = _values;
    return Center(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _select(zone, null),
        child: Container(
          key: ValueKey('canvas-$zone'),
          width: size.width,
          height: size.height,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.black38),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)],
          ),
          child: Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              for (final item in _items(zone))
                if (_view(item, values, size, pxPerMm, s) case final child?)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment(item.x * 2 - 1, item.y * 2 - 1),
                      child: _DragItem(
                        key: ValueKey('item-${item.id}'),
                        selected: _selected == item.id,
                        onSelect: () => _select(zone, item.id),
                        onDrag: (delta, self) =>
                            _drag(zone, item.id, delta, self, size),
                        onDragEnd: () => _snap(zone, item.id),
                        onHold: (v) => setState(() => _holding = v),
                        child: child,
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget? _view(DesignItem item, Map<String, String> values, Size canvas,
      double pxPerMm, PrintSettings s) {
    switch (item.type) {
      case DesignItemType.text:
        final filled = fillTemplate(item.text, values);
        // كتابة كل أسطرها فارغة لا تُطبع، لكنها تبقى ظاهرة هنا لتُعدَّل.
        final empty = filled.trim().isEmpty;
        return Text(
          empty ? (item.text.trim().isEmpty ? '…' : item.text) : filled,
          textAlign: switch (item.align) {
            DesignAlign.left => TextAlign.left,
            DesignAlign.center => TextAlign.center,
            DesignAlign.right => TextAlign.right,
          },
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontFamily:
                PrintFont.of(item.font.isEmpty ? _font : item.font).family,
            fontFamilyFallback: const ['Amiri'],
            fontSize: item.fontPt * _ptToMm * pxPerMm,
            fontWeight: item.bold ? FontWeight.bold : FontWeight.normal,
            color: empty ? Colors.black38 : Colors.black,
          ),
        );
      case DesignItemType.logo:
        final logo = _logoBytes;
        if (logo == null) return null;
        return Image.memory(logo,
            width: item.size * canvas.width, gaplessPlayback: true);
      case DesignItemType.barcode:
        final code = _isLabel
            ? widget.sampleOrder!.orderNumber
            : widget.sampleProduct.barcode;
        final width = _isLabel
            ? canvas.width * 0.85
            : PrintHelper.snappedBarcodeWidthPt(
                    data: code,
                    labelWidthMm: s.ticketWidthMm,
                    dpi: s.ticketDpi) *
                _ptToMm *
                pxPerMm;
        return SizedBox(
          width: width,
          height: item.size * canvas.height,
          child: BarcodeWidget(
            barcode: Barcode.code128(),
            data: code,
            drawText: false,
          ),
        );
    }
  }

  Widget _props(DesignItem item) {
    final fields = switch (widget.target) {
      DesignTarget.receipt => ReceiptField.all,
      DesignTarget.ticket => TicketField.all,
      DesignTarget.label => LabelField.all,
    };
    final title = switch (item.type) {
      DesignItemType.text => 'الكتابة المختارة',
      DesignItemType.logo => 'الشعار',
      DesignItemType.barcode => 'الباركود',
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 15)),
                ),
                if (item.type != DesignItemType.barcode)
                  IconButton(
                    tooltip: 'حذف',
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    onPressed: () => _delete(item),
                  ),
              ],
            ),
            if (item.type == DesignItemType.text) ...[
              const SizedBox(height: 6),
              TextField(
                key: ValueKey('text-${item.id}'),
                controller: _text,
                minLines: 1,
                maxLines: 6,
                decoration: const InputDecoration(
                  labelText: 'الكتابة',
                  helperText: 'سطر فيه معلومة فارغة لا يُطبع (مثل زبون بلا اسم)',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => _update(item.copyWith(text: v)),
              ),
              const SizedBox(height: 8),
              const Text('أضف معلومة تُملأ تلقائياً:',
                  style: TextStyle(fontSize: 12)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in fields)
                    ActionChip(
                      label: Text(f),
                      onPressed: () => _insert(item, '[$f]'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Text('حجم الخط'),
                  IconButton(
                    tooltip: 'أصغر',
                    icon: const Icon(Icons.remove_circle_outline),
                    onPressed: () =>
                        _update(item.copyWith(fontPt: item.fontPt - 0.5)),
                  ),
                  Text(item.fontPt.toStringAsFixed(1),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  IconButton(
                    tooltip: 'أكبر',
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () =>
                        _update(item.copyWith(fontPt: item.fontPt + 0.5)),
                  ),
                  const Spacer(),
                  FilterChip(
                    label: const Text('عريض'),
                    selected: item.bold,
                    onSelected: (v) => _update(item.copyWith(bold: v)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _fontPicker(
                key: ValueKey('font-${item.id}-${item.font}'),
                label: 'خط هذه الكتابة',
                value: item.font.isEmpty ? '' : PrintFont.of(item.font).id,
                allowDefault: true,
                onChanged: (v) => _update(item.copyWith(font: v)),
              ),
            ],
            if (item.type != DesignItemType.text)
              Row(
                children: [
                  Text(item.type == DesignItemType.logo ? 'العرض' : 'الارتفاع'),
                  Expanded(
                    child: Slider(
                      value: item.size,
                      min: item.type == DesignItemType.logo ? 0.05 : 0.1,
                      max: 1,
                      onChanged: (v) => _update(item.copyWith(size: v)),
                    ),
                  ),
                  Text('${(item.size * 100).round()}٪'),
                ],
              ),
            const SizedBox(height: 8),
            const Text('الموضع', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SegmentedButton<double>(
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.format_align_right),
                        tooltip: 'يمين'),
                    ButtonSegment(
                        value: 0.5,
                        icon: Icon(Icons.format_align_center),
                        tooltip: 'وسط'),
                    ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.format_align_left),
                        tooltip: 'يسار'),
                  ],
                  selected: {
                    for (final v in const [0.0, 0.5, 1.0])
                      if (item.x == v) v,
                  },
                  onSelectionChanged: (s) {
                    if (s.isEmpty) return;
                    final x = s.first;
                    _update(item.copyWith(
                      x: x,
                      align: x == 0
                          ? DesignAlign.left
                          : x == 1
                              ? DesignAlign.right
                              : DesignAlign.center,
                    ));
                  },
                ),
                SegmentedButton<double>(
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                        value: 0,
                        icon: Icon(Icons.vertical_align_top),
                        tooltip: 'أعلى'),
                    ButtonSegment(
                        value: 0.5,
                        icon: Icon(Icons.vertical_align_center),
                        tooltip: 'منتصف'),
                    ButtonSegment(
                        value: 1,
                        icon: Icon(Icons.vertical_align_bottom),
                        tooltip: 'أسفل'),
                  ],
                  selected: {
                    for (final v in const [0.0, 0.5, 1.0])
                      if (item.y == v) v,
                  },
                  onSelectionChanged: (s) {
                    if (s.isEmpty) return;
                    _update(item.copyWith(y: s.first));
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _insert(DesignItem item, String token) {
    final value = _text.value;
    final sel = value.selection;
    final start = sel.isValid ? sel.start : value.text.length;
    final end = sel.isValid ? sel.end : value.text.length;
    final next = value.text.replaceRange(start, end, token);
    _text.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    _update(item.copyWith(text: next));
  }

  Widget _previewPanel() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('المعاينة كما ستُطبع',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (!widget.livePreview)
                const SizedBox.shrink()
              else if (_preview == null)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                Container(
                  decoration: BoxDecoration(
                      border: Border.all(color: Colors.black12)),
                  child: Image.memory(_preview!,
                      fit: BoxFit.contain, gaplessPlayback: true),
                ),
            ],
          ),
        ),
      );
}

/// عنصر يُختار بالضغط ويُسحب بالفأرة أو بالإصبع.
class _DragItem extends StatelessWidget {
  final bool selected;
  final VoidCallback onSelect;
  final void Function(Offset delta, Size self) onDrag;
  final VoidCallback onDragEnd;
  final ValueChanged<bool> onHold;
  final Widget child;

  const _DragItem({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onDrag,
    required this.onDragEnd,
    required this.onHold,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    // يوقف تمرير الصفحة ما دام الإصبع على العنصر، فيتحرّك العنصر لا الصفحة.
    return Listener(
      onPointerDown: (_) => onHold(true),
      onPointerUp: (_) => onHold(false),
      onPointerCancel: (_) => onHold(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // يتبع العنصر الإصبع من أول مليمتر، لا بعد عتبة السحب.
        dragStartBehavior: DragStartBehavior.down,
        onTap: onSelect,
        onPanStart: (_) => onSelect(),
        onPanUpdate: (d) => onDrag(d.delta, context.size ?? Size.zero),
        onPanEnd: (_) => onDragEnd(),
        child: MouseRegion(
          cursor: SystemMouseCursors.move,
          child: Container(
            foregroundDecoration: BoxDecoration(
              border: Border.all(
                color: selected ? _accent : _accent.withValues(alpha: 0.2),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
