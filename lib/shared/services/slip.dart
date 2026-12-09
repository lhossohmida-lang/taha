import '../../features/inventory/domain/models/product_model.dart';
import '../../features/sales/domain/models/sale_model.dart';
import '../../features/sales/domain/refund_math.dart';
import '../utils/receipt_service.dart';
import '../../features/settings/domain/models/print_design.dart';
import '../../features/settings/domain/models/print_settings.dart';

/// سطر في وصل الاستبدال أو الإرجاع.
class SlipLine {
  final String name;
  final int quantity;
  final double unitPrice;

  const SlipLine(this.name, this.quantity, this.unitPrice);

  Map<String, dynamic> toMap() =>
      {'name': name, 'quantity': quantity, 'unitPrice': unitPrice};

  factory SlipLine.fromMap(Map<String, dynamic> m) => SlipLine(
        m['name'] as String? ?? '',
        (m['quantity'] as num?)?.toInt() ?? 1,
        (m['unitPrice'] as num?)?.toDouble() ?? 0,
      );
}

String _money(double v) => v.toStringAsFixed(2);

/// وصل استبدال أو إرجاع.
///
/// يُبنى من أرقام العملية نفسها لا من الفاتورة: بعد الإرجاع قد حُذفت الفاتورة
/// أو تغيّرت، فلا يصحّ أن يقرأها الحاسوب من القاعدة. لذلك يسافر كاملاً مع أمر
/// الطباعة حين يُرسَل من الهاتف.
class Slip {
  /// معرّف الفاتورة الأصلية: منه رقم الفاتورة والباركود، فمسحه يفتحها.
  final String saleId;
  final String title;
  final DateTime at;
  final String customer;
  final bool vip;
  final String payment;
  final List<SlipLine> lines;

  /// ما يظهر في سطر الإجمالي، وعنوانه [totalLabel].
  final double total;
  final String totalLabel;

  /// سطور حرّة تحت الجدول (مثل «استُبدل بدل: …»).
  final List<String> notes;

  /// أسطر مجاميع إضافية (عنوان، قيمة).
  final List<MapEntry<String, String>> extra;

  const Slip({
    required this.saleId,
    required this.title,
    required this.at,
    required this.customer,
    required this.vip,
    required this.payment,
    required this.lines,
    required this.total,
    required this.totalLabel,
    this.notes = const [],
    this.extra = const [],
  });

  static const exchangeTitle = 'وصل استبدال';
  static const refundTitle = 'وصل إرجاع';

  /// استبدال [quantity] من [old] بـ[newProduct] بسعر [newUnitPrice].
  ///
  /// يطبع المنتج الجديد، ويذكر المنتج الذي حلّ محلّه، ثم ما تدفعه الزبونة أو
  /// ما يُردّ لها.
  factory Slip.exchange({
    required Sale sale,
    required SaleItem old,
    required Product newProduct,
    required int quantity,
    required double newUnitPrice,
    DateTime? at,
  }) {
    final oldValue = old.unitPrice * quantity;
    final newValue = newUnitPrice * quantity;
    final diff = newValue - oldValue;
    final String settle;
    if (diff.abs() < 0.01) {
      settle = 'لا فرق في السعر';
    } else if (diff > 0) {
      settle = 'تدفع الزبونة (د.ج)';
    } else {
      settle = 'نرجع للزبونة (د.ج)';
    }
    return Slip(
      saleId: sale.id,
      title: exchangeTitle,
      at: at ?? DateTime.now(),
      customer: sale.customerName?.trim() ?? '',
      vip: sale.customerIsVip,
      payment: sale.paymentMethod,
      lines: [SlipLine(newProduct.name, quantity, newUnitPrice)],
      total: newValue,
      totalLabel: 'ثمن المنتج الجديد (د.ج)',
      notes: ['تم الاستبدال بدل: ${old.product.name} × $quantity'],
      extra: [
        MapEntry('ثمن المنتج القديم (د.ج)', _money(oldValue)),
        if (diff.abs() >= 0.01) MapEntry(settle, _money(diff.abs())),
        if (diff.abs() < 0.01) MapEntry(settle, ''),
      ],
    );
  }

  /// إرجاع [quantity] من السطر [index] من [sale].
  ///
  /// [cashBack] ما رجع نقداً فعلاً (في الكريدي قد يكون أقل من القيمة، لأن
  /// القيمة تُنقص من الدين أولاً).
  factory Slip.refund({
    required Sale sale,
    required int index,
    required int quantity,
    required double cashBack,
    DateTime? at,
  }) {
    final item = sale.items[index];
    final value = refundValue(sale, index, quantity);
    final credit = sale.paymentMethod == 'كريدي';
    return Slip(
      saleId: sale.id,
      title: refundTitle,
      at: at ?? DateTime.now(),
      customer: sale.customerName?.trim() ?? '',
      vip: sale.customerIsVip,
      payment: sale.paymentMethod,
      lines: [SlipLine(item.product.name, quantity, item.unitPrice)],
      total: value,
      totalLabel: credit ? 'خصم من الدين (د.ج)' : 'المبلغ المسترجع (د.ج)',
      notes: [
        credit
            ? 'تم إرجاع هذا المنتج وخصم قيمته من دين الزبونة'
            : 'تم إرجاع هذا المنتج واسترجاع قيمته',
      ],
      extra: [
        if (credit && cashBack > 0.009)
          MapEntry('نقد مسترجع (د.ج)', _money(cashBack)),
      ],
    );
  }

  /// فاتورة تركيبية للطباعة بقالب الوصل المعتاد.
  Sale toSale() => Sale(
        id: saleId,
        items: [
          for (final l in lines)
            SaleItem(
              product: Product(
                id: '',
                name: l.name,
                barcode: '',
                purchasePrice: 0,
                sellPrice: l.unitPrice,
                quantity: 0,
                minQuantity: 0,
              ),
              quantity: l.quantity,
              unitPrice: l.unitPrice,
            ),
        ],
        totalAmount: total,
        discount: 0,
        tax: 0,
        paymentMethod: payment,
        timestamp: at,
        cashierId: '',
        customerName: customer.isEmpty ? null : customer,
        customerIsVip: vip,
      );

  Future<bool> print({
    required PrintSettings settings,
    PrintDesign? design,
  }) =>
      ReceiptService.printReceipt(
        toSale(),
        settings: settings,
        title: title,
        design: design,
        extraTotals: extra,
        notes: notes,
        totalLabel: totalLabel,
        showSubtotal: false,
      );

  Map<String, dynamic> toMap() => {
        'saleId': saleId,
        'title': title,
        'at': at.toIso8601String(),
        'customer': customer,
        'vip': vip,
        'payment': payment,
        'lines': [for (final l in lines) l.toMap()],
        'total': total,
        'totalLabel': totalLabel,
        'notes': notes,
        'extra': [
          for (final e in extra) {'k': e.key, 'v': e.value}
        ],
      };

  factory Slip.fromMap(Map<String, dynamic> m) => Slip(
        saleId: m['saleId'] as String? ?? '',
        title: m['title'] as String? ?? exchangeTitle,
        at: DateTime.tryParse(m['at'] as String? ?? '') ?? DateTime.now(),
        customer: m['customer'] as String? ?? '',
        vip: m['vip'] as bool? ?? false,
        payment: m['payment'] as String? ?? '',
        lines: [
          for (final l in (m['lines'] as List? ?? const []))
            SlipLine.fromMap(Map<String, dynamic>.from(l as Map)),
        ],
        total: (m['total'] as num?)?.toDouble() ?? 0,
        totalLabel: m['totalLabel'] as String? ?? 'الإجمالي (د.ج)',
        notes: [for (final n in (m['notes'] as List? ?? const [])) '$n'],
        extra: [
          for (final e in (m['extra'] as List? ?? const []))
            MapEntry('${(e as Map)['k']}', '${e['v']}'),
        ],
      );
}

/// نتيجة نافذة الاستبدال أو الإرجاع بعد نجاحها: الوصل، وهل اختارت البائعة
/// طباعته.
class SlipChoice {
  final Slip slip;
  final bool print;

  const SlipChoice(this.slip, this.print);
}
