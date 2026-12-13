import 'package:cloud_firestore/cloud_firestore.dart';

/// حالات الطلبية بالترتيب.
class OrderStatus {
  static const pending = 'pending';
  static const confirmed = 'confirmed';
  static const preparing = 'preparing';
  static const shipped = 'shipped';
  static const delivered = 'delivered';
  static const cancelled = 'cancelled';

  /// المسار الطبيعي للطلبية.
  static const flow = [pending, confirmed, preparing, shipped, delivered];

  static const labels = {
    pending: 'بانتظار التأكيد',
    confirmed: 'مؤكَّدة',
    preparing: 'قيد التحضير',
    shipped: 'أُرسلت',
    delivered: 'سُلّمت',
    cancelled: 'ملغاة',
  };

  static String label(String status) => labels[status] ?? status;

  /// الحالة التالية في المسار، أو null إن كانت الأخيرة.
  static String? next(String current) {
    final index = flow.indexOf(current);
    if (index < 0 || index >= flow.length - 1) return null;
    return flow[index + 1];
  }
}

class OrderItem {
  final String productId;
  final String name;
  final double price;
  final int qty;
  final String size;
  final String color;
  final String image;

  const OrderItem({
    required this.productId,
    required this.name,
    required this.price,
    required this.qty,
    this.size = '',
    this.color = '',
    this.image = '',
  });

  double get total => price * qty;

  factory OrderItem.fromMap(Map<String, dynamic> map) => OrderItem(
        productId: map['productId'] ?? '',
        name: map['name'] ?? '',
        price: (map['price'] ?? 0).toDouble(),
        qty: (map['qty'] ?? 0).toInt(),
        size: map['size'] ?? '',
        color: map['color'] ?? '',
        image: map['image'] ?? '',
      );

  Map<String, dynamic> toMap() => {
        'productId': productId,
        'name': name,
        'price': price,
        'qty': qty,
        'size': size,
        'color': color,
        'image': image,
      };
}

class OrderCustomer {
  final String fullName;
  final String phone;
  final String wilaya;
  final String address;
  final String notes;

  const OrderCustomer({
    required this.fullName,
    required this.phone,
    this.wilaya = '',
    this.address = '',
    this.notes = '',
  });

  factory OrderCustomer.fromMap(Map<String, dynamic> map) => OrderCustomer(
        fullName: map['fullName'] ?? '',
        phone: map['phone'] ?? '',
        wilaya: map['wilaya'] ?? '',
        address: map['address'] ?? '',
        notes: map['notes'] ?? '',
      );
}

class OrderDeposit {
  final double required;
  final String status; // 'unpaid' | 'paid'
  final String method;
  final DateTime? paidAt;

  const OrderDeposit({
    this.required = 0,
    this.status = 'unpaid',
    this.method = '',
    this.paidAt,
  });

  bool get isPaid => status == 'paid';

  factory OrderDeposit.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const OrderDeposit();
    return OrderDeposit(
      required: (map['required'] ?? 0).toDouble(),
      status: map['status'] ?? 'unpaid',
      method: map['method'] ?? '',
      paidAt: map['paidAt'] is Timestamp ? (map['paidAt'] as Timestamp).toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'required': required,
        'status': status,
        'method': method,
        if (paidAt != null) 'paidAt': Timestamp.fromDate(paidAt!),
      };
}

class OrderStatusEntry {
  final String status;
  final DateTime? at;
  final String by;

  const OrderStatusEntry({required this.status, this.at, this.by = ''});

  factory OrderStatusEntry.fromMap(Map<String, dynamic> map) {
    final raw = map['at'];
    DateTime? at;
    if (raw is Timestamp) {
      at = raw.toDate();
    } else if (raw is String) {
      at = DateTime.tryParse(raw);
    }
    return OrderStatusEntry(status: map['status'] ?? '', at: at, by: map['by'] ?? '');
  }
}

/// معرّف وثيقة مخزون موديل في المتجر (webStore/{store}/stock): بالمقاس، أو
/// باللون كله إن لم يُذكر مقاس. يطابق stockId في store-web/src/lib/variants.js
/// حرفاً بحرف، وإلا لا يُرجَع المخزون.
String webStockId(String lookId, String color, [String size = '']) =>
    '${lookId}__${Uri.encodeComponent(color.isEmpty ? '_' : color)}'
    '${size.isEmpty ? '' : '__${Uri.encodeComponent(size)}'}';

class StoreOrder {
  final String id;
  final String orderNumber;
  final String type; // 'purchase' | 'inquiry'
  final OrderCustomer customer;
  final List<OrderItem> items;
  final double subtotal;
  final double deliveryFee;
  final double total;
  final OrderDeposit deposit;
  final String status;
  final List<OrderStatusEntry> statusHistory;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// أُنقص مخزون ألوانها في المتجر عند الطلب، وهل أُرجع بعد (الإلغاء يُرجعه مرة واحدة).
  final bool stockDeducted;
  final bool stockRestored;

  const StoreOrder({
    required this.id,
    required this.orderNumber,
    required this.type,
    required this.customer,
    required this.items,
    required this.subtotal,
    this.deliveryFee = 0,
    required this.total,
    required this.deposit,
    required this.status,
    this.statusHistory = const [],
    this.createdAt,
    this.updatedAt,
    this.stockDeducted = false,
    this.stockRestored = false,
  });

  /// هل بقي ما يُرجَع إلى مخزون المتجر عند الإلغاء.
  bool get restoresWebStock => !isInquiry && stockDeducted && !stockRestored;

  Iterable<OrderItem> get _restorable => restoresWebStock
      ? items.where((i) => i.productId.isNotEmpty && i.qty > 0)
      : const <OrderItem>[];

  /// كل وثائق المخزون التي قد تخصّ الطلبية، تُقرأ قبل [webStockReturns].
  Set<String> get webStockCandidates => {
        for (final item in _restorable) ...[
          webStockId(item.productId, item.color),
          if (item.size.isNotEmpty) webStockId(item.productId, item.color, item.size),
        ],
      };

  /// القطع الراجعة لكل وثيقة موجودة: وثيقة المقاس أولاً، وإلا وثيقة اللون
  /// (كما يفعل stockNeeds في الموقع). [exists] يقول هل الوثيقة موجودة.
  Map<String, int> webStockReturns(bool Function(String id) exists) {
    final back = <String, int>{};
    for (final item in _restorable) {
      final bySize = item.size.isEmpty ? null : webStockId(item.productId, item.color, item.size);
      final byColor = webStockId(item.productId, item.color);
      final id = bySize != null && exists(bySize) ? bySize : (exists(byColor) ? byColor : null);
      if (id != null) back[id] = (back[id] ?? 0) + item.qty;
    }
    return back;
  }

  bool get isInquiry => type == 'inquiry';
  bool get isPending => status == OrderStatus.pending;
  bool get isCancelled => status == OrderStatus.cancelled;

  int get totalQuantity => items.fold(0, (sum, i) => sum + i.qty);

  static DateTime? _date(dynamic raw) {
    if (raw is Timestamp) return raw.toDate();
    if (raw is String) return DateTime.tryParse(raw);
    return null;
  }

  factory StoreOrder.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return StoreOrder(
      id: doc.id,
      orderNumber: map['orderNumber'] ?? doc.id.substring(0, 6).toUpperCase(),
      type: map['type'] ?? 'purchase',
      customer: OrderCustomer.fromMap(
          Map<String, dynamic>.from(map['customer'] as Map? ?? {})),
      items: (map['items'] as List? ?? [])
          .whereType<Map>()
          .map((e) => OrderItem.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      subtotal: (map['subtotal'] ?? 0).toDouble(),
      deliveryFee: (map['deliveryFee'] ?? 0).toDouble(),
      total: (map['total'] ?? 0).toDouble(),
      deposit: OrderDeposit.fromMap(
          map['deposit'] == null ? null : Map<String, dynamic>.from(map['deposit'] as Map)),
      status: map['status'] ?? OrderStatus.pending,
      statusHistory: (map['statusHistory'] as List? ?? [])
          .whereType<Map>()
          .map((e) => OrderStatusEntry.fromMap(Map<String, dynamic>.from(e)))
          .toList(),
      createdAt: _date(map['createdAt']),
      updatedAt: _date(map['updatedAt']),
      stockDeducted: map['stockDeducted'] == true,
      stockRestored: map['stockRestored'] == true,
    );
  }
}
