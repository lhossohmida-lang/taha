import 'package:cloud_firestore/cloud_firestore.dart';

class Product {
  final String id;
  final String name;
  final String barcode;
  final double purchasePrice;
  final double sellPrice;
  final int quantity;
  final int minQuantity;
  final String category;
  final String supplier;

  /// حقل قديم: قد يحمل base64 (المنتجات المُنشأة قبل الترحيل) أو رابطاً.
  /// يبقى للتوافق الرجعي — استعمل [images] عبر `resolveImages` عند العرض.
  final String imageUrl;

  final String description;

  /// روابط صور المنتج (الأولى = الغلاف). المصدر الحديث للصور.
  final List<String> images;

  /// معرّفات الصور في خدمة الاستضافة (لتنظيف الصور اليتيمة).
  final List<String> imagePublicIds;

  /// المقاسات المتوفّرة (S, M, L, 38, 40...).
  final List<String> sizes;

  /// الألوان المتوفّرة.
  final List<String> colors;

  /// هل يُعرض هذا المنتج في المتجر الإلكتروني.
  final bool publishedToStore;

  /// الكمية المحجوزة لطلبات مؤكَّدة لم تُشحن بعد.
  final int reserved;

  /// «مخزون خاص»: بضاعة موضوعة جانباً لا تُحتسب في رأس المال ولا في الزكاة،
  /// ولا تظهر في المخزون العادي ولا في نقطة البيع ولا في المتجر الإلكتروني.
  /// إرجاعها إلى المخزون العادي يُعيد قيمتها إلى رأس المال كما كانت.
  final bool specialStock;

  /// «المخزون الإلكتروني»: بضاعة مخصّصة للبيع عبر الإنترنت.
  ///
  /// له نفس خصائص المخزون الخاص: خارج رأس المال وخارج المخزون العادي
  /// وخارج نقطة البيع، لكنه داخل الزكاة لأنه مال مملوك.
  final bool onlineStock;

  Product({
    required this.id,
    required this.name,
    required this.barcode,
    required this.purchasePrice,
    required this.sellPrice,
    required this.quantity,
    required this.minQuantity,
    this.category = '',
    this.supplier = '',
    this.imageUrl = '',
    this.description = '',
    this.images = const [],
    this.imagePublicIds = const [],
    this.sizes = const [],
    this.colors = const [],
    this.publishedToStore = true,
    this.reserved = 0,
    this.specialStock = false,
    this.onlineStock = false,
  });

  /// الكمية المتاحة فعلياً للبيع (بعد خصم المحجوز).
  int get availableQuantity => quantity - reserved;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'barcode': barcode,
      'purchasePrice': purchasePrice,
      'sellPrice': sellPrice,
      'quantity': quantity,
      'minQuantity': minQuantity,
      'category': category,
      'supplier': supplier,
      'imageUrl': imageUrl,
      'description': description,
      'images': images,
      'imagePublicIds': imagePublicIds,
      'sizes': sizes,
      'colors': colors,
      'publishedToStore': publishedToStore,
      'reserved': reserved,
      'specialStock': specialStock,
      'onlineStock': onlineStock,
    };
  }

  static List<String> _stringList(dynamic raw) {
    if (raw is List) {
      return raw.whereType<Object>().map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
    }
    return const [];
  }

  factory Product.fromMap(Map<String, dynamic> map, String id) {
    return Product(
      id: id,
      name: map['name'] ?? '',
      barcode: map['barcode'] ?? '',
      purchasePrice: (map['purchasePrice'] ?? 0.0).toDouble(),
      sellPrice: (map['sellPrice'] ?? 0.0).toDouble(),
      quantity: map['quantity']?.toInt() ?? 0,
      minQuantity: map['minQuantity']?.toInt() ?? 0,
      category: map['category'] ?? '',
      supplier: map['supplier'] ?? '',
      imageUrl: map['imageUrl'] ?? '',
      description: map['description'] ?? '',
      images: _stringList(map['images']),
      imagePublicIds: _stringList(map['imagePublicIds']),
      sizes: _stringList(map['sizes']),
      colors: _stringList(map['colors']),
      // المنتجات القديمة بلا الحقل تُعتبر معروضة.
      publishedToStore: map['publishedToStore'] ?? true,
      reserved: map['reserved']?.toInt() ?? 0,
      // المنتجات القديمة بلا الحقل ليست مخزوناً خاصاً.
      specialStock: map['specialStock'] ?? false,
      onlineStock: map['onlineStock'] ?? false,
    );
  }

  factory Product.fromFirestore(DocumentSnapshot doc) {
    final map = doc.data() as Map<String, dynamic>? ?? {};
    return Product.fromMap(map, doc.id);
  }

  /// الحقول الآمنة للعرض العام فقط.
  ///
  /// 🚫 ممنوع منعاً باتاً إضافة purchasePrice أو supplier أو barcode هنا —
  /// هذه الخريطة تُكتب في مجموعة يقرأها أي زائر على الإنترنت.
  Map<String, dynamic> toPublicMap() {
    return {
      'name': name,
      'description': description,
      'sellPrice': sellPrice,
      'category': category,
      'images': images.isNotEmpty
          ? images
          : (imageUrl.startsWith('http') ? [imageUrl] : const <String>[]),
      'sizes': sizes,
      'colors': colors,
      'inStock': availableQuantity > 0,
      'publishedToStore': publishedToStore,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Product copyWith({
    String? id,
    String? name,
    String? barcode,
    double? purchasePrice,
    double? sellPrice,
    int? quantity,
    int? minQuantity,
    String? category,
    String? supplier,
    String? imageUrl,
    String? description,
    List<String>? images,
    List<String>? imagePublicIds,
    List<String>? sizes,
    List<String>? colors,
    bool? publishedToStore,
    int? reserved,
    bool? specialStock,
    bool? onlineStock,
  }) {
    return Product(
      id: id ?? this.id,
      name: name ?? this.name,
      barcode: barcode ?? this.barcode,
      purchasePrice: purchasePrice ?? this.purchasePrice,
      sellPrice: sellPrice ?? this.sellPrice,
      quantity: quantity ?? this.quantity,
      minQuantity: minQuantity ?? this.minQuantity,
      category: category ?? this.category,
      supplier: supplier ?? this.supplier,
      imageUrl: imageUrl ?? this.imageUrl,
      description: description ?? this.description,
      images: images ?? this.images,
      imagePublicIds: imagePublicIds ?? this.imagePublicIds,
      sizes: sizes ?? this.sizes,
      colors: colors ?? this.colors,
      publishedToStore: publishedToStore ?? this.publishedToStore,
      reserved: reserved ?? this.reserved,
      specialStock: specialStock ?? this.specialStock,
      onlineStock: onlineStock ?? this.onlineStock,
    );
  }
}
