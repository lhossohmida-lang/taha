import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../inventory/domain/models/product_model.dart';

class SaleItem {
  final Product product;
  final int quantity;
  final double unitPrice; // We store it in case the price changes in the future
  final double total;
  
  double get profit => (unitPrice - product.purchasePrice) * quantity;


  SaleItem({
    required this.product,
    required this.quantity,
    required this.unitPrice,
  }) : total = quantity * unitPrice;

  Map<String, dynamic> toMap() {
    return {
      'product': product.toMap(),
      'quantity': quantity,
      'unitPrice': unitPrice,
      'total': total,
    };
  }

  factory SaleItem.fromMap(Map<String, dynamic> map) {
    return SaleItem(
      product: Product.fromMap(map['product'] ?? {}, map['product']?['id'] ?? ''),
      quantity: map['quantity']?.toInt() ?? 0,
      unitPrice: (map['unitPrice'] ?? 0.0).toDouble(),
    );
  }
}

class Sale {
  final String id;
  final List<SaleItem> items;
  final double totalAmount;
  final double discount;
  final double tax;
  final String paymentMethod; // Cash, Card, Credit
  final DateTime timestamp;
  final String cashierId;

  /// معرّف الزبون في خانة الزبائن (collection: customers).
  final String? customerId;
  final String? customerName;

  /// هل هذا الزبون من زبائن VIP وقت إنشاء الفاتورة.
  final bool customerIsVip;

  /// معرّف حساب الكريدي المرتبط بالفاتورة (إن كانت بيعة كريدي).
  final String? creditAccountId;

  /// فارسمون دُفع على دفعات: ماله حُسب يوم كل دفعة، فلا تُحسب الفاتورة.
  final bool reservationPaid;

  Sale({
    required this.id,
    required this.items,
    required this.totalAmount,
    required this.discount,
    required this.tax,
    required this.paymentMethod,
    required this.timestamp,
    required this.cashierId,
    this.customerId,
    this.customerName,
    this.customerIsVip = false,
    this.creditAccountId,
    this.reservationPaid = false,
  });

  double get subtotal => items.fold(0.0, (sum, item) => sum + item.total);

  Map<String, dynamic> toMap() {
    return {
      'items': items.map((x) => x.toMap()).toList(),
      'totalAmount': totalAmount,
      'discount': discount,
      'tax': tax,
      'paymentMethod': paymentMethod,
      'timestamp': timestamp.toIso8601String(),
      'cashierId': cashierId,
      'customerId': customerId,
      'customerName': customerName,
      'customerIsVip': customerIsVip,
      'creditAccountId': creditAccountId,
      if (reservationPaid) 'reservationPaid': true,
    };
  }

  factory Sale.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return Sale(
      id: doc.id,
      items: List<SaleItem>.from((map['items'] as List? ?? []).map((x) => SaleItem.fromMap(x))),
      totalAmount: (map['totalAmount'] ?? 0.0).toDouble(),
      discount: (map['discount'] ?? 0.0).toDouble(),
      tax: (map['tax'] ?? 0.0).toDouble(),
      paymentMethod: map['paymentMethod'] ?? 'Cash',
      timestamp: map['timestamp'] != null ? DateTime.parse(map['timestamp']) : DateTime.now(),
      cashierId: map['cashierId'] ?? '',
      customerId: map['customerId'],
      customerName: map['customerName'],
      customerIsVip: map['customerIsVip'] ?? false,
      creditAccountId: map['creditAccountId'],
      reservationPaid: map['reservationPaid'] == true,
    );
  }
}
