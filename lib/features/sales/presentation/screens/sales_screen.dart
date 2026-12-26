import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../providers/cart_provider.dart';
import '../../../inventory/presentation/providers/inventory_provider.dart';
import '../../../inventory/data/product_repository.dart';
import '../../../inventory/domain/models/product_model.dart';
import '../../domain/models/sale_model.dart';
import '../../data/sales_repository.dart';
import '../../../employees/data/employee_repository.dart';
import '../../../../shared/services/badge_scan.dart';
import '../../../../shared/services/receipt_open.dart';
import '../../../../shared/utils/receipt_code.dart';
import '../../../reports/domain/report_math.dart';
import '../../data/held_cart_repository.dart';
import '../../../../shared/widgets/barcode_scanner_dialog.dart' as c_dialog;
import '../../../../shared/utils/barcode_matcher.dart';
import '../../../../shared/widgets/glass_container.dart';
import '../../../../shared/widgets/idle_refocus.dart';
import '../../../../shared/widgets/old_stock_banner.dart';
import '../../../../shared/widgets/section_search_field.dart';
import '../../../../shared/widgets/app_navigation_drawer.dart';
import '../../../../shared/utils/receipt_service.dart';
import '../../../settings/data/settings_repository.dart';
import '../../../../shared/services/print_queue_service.dart';
import '../../../../shared/services/remote_print.dart';
import '../../../credit/domain/models/credit_account_model.dart';
import '../../../credit/presentation/providers/credit_provider.dart';
import '../../../credit/data/credit_repository.dart';
import '../../../customers/data/customer_repository.dart';
import '../../../customers/domain/models/customer_model.dart';
import '../../../customers/presentation/providers/customer_provider.dart';
import '../../../customers/presentation/widgets/customer_select_dialog.dart';
import '../../../reservations/domain/models/reservation_model.dart';
import '../../../reservations/data/reservation_repository.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../../../reports/presentation/screens/product_history_screen.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../settings/data/print_design_repository.dart';
import '../../../lottery/data/lottery_repository.dart';
import '../../../lottery/domain/lottery_math.dart';
import '../../../lottery/presentation/widgets/lottery_widgets.dart';
import '../../../sms/data/sms_events.dart';

class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  final _barcodeController = TextEditingController();
  late final FocusNode _focusNode = FocusNode(onKeyEvent: _searchFieldKey);
  bool _isProcessing = false;

  /// أثناء فتح نافذة الكاميرا لا نُعيد التركيز على حقل الباركود حتى لا تظهر
  /// لوحة المفاتيح فوق الكاميرا في الهاتف.
  bool _isScannerOpen = false;

  /// نص البحث الحالي في خانة البحث (اسم أو باركود).
  String _searchQuery = '';

  /// تركيز مخصّص لالتقاط اختصارات لوحة المفاتيح على مستوى الشاشة.
  final FocusNode _shortcutFocus = FocusNode(skipTraversal: true);

  /// معالج مفاتيح حقل البحث نفسه.
  ///
  /// على الحاسوب يبقى التركيز دائماً في حقل الباركود (ليعمل القارئ السلكي)،
  /// فلو انتظرنا أن يكون التركيز خارجه لما عمل Enter و Space أبداً — وهذا
  /// كان سبب عدم تأكيد البيع بهما. الآن نلتقطهما هنا:
  /// الحقل فارغ ⇒ اختصار بيع، الحقل فيه كتابة ⇒ نتركهما للبحث.
  KeyEventResult _searchFieldKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;

    // Escape يُفرغ خانة البحث فيعود اختصار البيع جاهزاً فوراً.
    if (key == LogicalKeyboardKey.escape) {
      if (_barcodeController.text.isEmpty) return KeyEventResult.ignored;
      _barcodeController.clear();
      setState(() => _searchQuery = '');
      return KeyEventResult.handled;
    }

    final isEnter =
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter;
    final isSpace = key == LogicalKeyboardKey.space;
    if (!isEnter && !isSpace) return KeyEventResult.ignored;

    // ما دام في الحقل نصّ فالمفتاح للبحث لا للبيع.
    if (_barcodeController.text.trim().isNotEmpty)
      return KeyEventResult.ignored;

    return _runShortcut(key) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  /// ينفّذ اختصار البيع. يرجع true إن نُفّذ فعلاً.
  bool _runShortcut(LogicalKeyboardKey key) {
    if (_isProcessing || _isScannerOpen) return false;
    if (ref.read(cartProvider).isEmpty) return false;

    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _quickSaleNoPrint();
      return true;
    }
    if (key == LogicalKeyboardKey.space) {
      _quickSaleWithPrint();
      return true;
    }
    return false;
  }

  /// على الحاسوب نضع التركيز تلقائياً في حقل الباركود ليعمل قارئ الباركود
  /// السلكي مباشرة. على الهاتف لا نفعل ذلك حتى لا تُفتح لوحة المفاتيح فوراً.
  bool get _isDesktop =>
      defaultTargetPlatform == TargetPlatform.windows ||
      defaultTargetPlatform == TargetPlatform.linux ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // التركيز في حقل الباركود على الحاسوب ليعمل القارئ السلكي؛ ومهما
      // كان التركيز فإن Focus الجدّ يلتقط الاختصارات.
      _focusNode.requestFocus();
    });
  }

  void _refocusBarcodeField() {
    if (_isScannerOpen || !mounted) return;
    // Keep the scanner/search workflow continuous after every lookup. The
    // post-frame callback also works when the lookup changed the grid.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isScannerOpen) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _focusNode.dispose();
    _shortcutFocus.dispose();
    super.dispose();
  }

  /// يبحث عن المنتج بالباركود ثم بالاسم، ويضيفه إلى السلة.
  ///
  /// الترتيب مقصود: البحث في القائمة المحمّلة **أولاً** لأنه فوري ولا
  /// يحتاج شبكة. الاستعلام من الخادم كان أولاً، فإن كانت الشبكة بطيئة أو
  /// مقطوعة تأخّر أو رمى استثناءً فلا يصل الأمر إلى البحث المحلّي أصلاً،
  /// فيظهر «المنتج غير موجود» رغم وجوده.
  ///
  /// والبحث يشمل **كل** المخزون — العادي والخاص والإلكتروني — لأن الملصق
  /// الملصوق على القطعة لا يعرف في أي قسم وضعها صاحب المحل.
  Future<void> _processBarcode(String query) async {
    final text = BarcodeMatcher.normalize(query);
    if (text.isEmpty) {
      _refocusBarcodeField();
      return;
    }

    // باركود وصل (كاميرا الهاتف أو كتابة يدوية): نفتح فاتورته.
    final receipt = ReceiptCode.decode(text);
    if (receipt != null) {
      _barcodeController.clear();
      setState(() => _searchQuery = '');
      await openReceipt(ref, receipt);
      return;
    }

    // بطاقة عامل مُسحت بكاميرا الهاتف: حضور لا منتج.
    final employee = employeeForBadge(
        ref.read(employeesListProvider).value ?? const [], text);
    if (employee != null) {
      _barcodeController.clear();
      setState(() => _searchQuery = '');
      await recordBadge(ref.read(storeIdProvider) ?? '', employee);
      return;
    }

    final all = ref.read(allProductsProvider).value ?? const <Product>[];

    // 1) مطابقة الباركود محلياً (تشمل الصيغ المتكافئة: أصفار بادئة،
    //    UPC-A ⇄ EAN-13) — فورية بلا شبكة.
    Product? product = BarcodeMatcher.find(all, text);

    // When the scanner reads the complete code (or only a visible prefix),
    // use the shortest prefix that uniquely identifies one product. This
    // makes a one-digit/half-label read sufficient when the store's barcode
    // list guarantees that the prefix is unique.
    product ??= BarcodeMatcher.findByShortestUniquePrefix(all, text);

    // 2) الخادم: للمنتجات التي أُضيفت من جهاز آخر ولم تصل بعد.
    if (product == null) {
      try {
        product = await ref
            .read(productRepositoryProvider)
            .getProductByBarcode(text);
      } catch (e) {
        // انقطاع الشبكة لا يمنع البيع: نُكمل بالبحث بالاسم.
        debugPrint('_processBarcode: lookup failed -> $e');
      }
    }

    // 3) بحث بالاسم أو بجزء من الباركود (الكتابة اليدوية).
    if (product == null) {
      final prefixMatches = BarcodeMatcher.searchBarcodePrefix(all, text);
      if (prefixMatches.length == 1) {
        product = prefixMatches.first;
      } else if (prefixMatches.length > 1) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${prefixMatches.length} منتجات تحمل بداية الباركود — أكمل القراءة أو اختر من القائمة',
              ),
            ),
          );
        }
        _refocusBarcodeField();
        return;
      }
    }

    if (product == null) {
      final matches = BarcodeMatcher.search(all, text);
      if (matches.length == 1) {
        product = matches.first;
      } else if (matches.length > 1) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${matches.length} منتجات مطابقة — اختر من القائمة بالأسفل',
              ),
            ),
          );
        }
        _refocusBarcodeField();
        return;
      }
    }

    if (product != null) {
      ref.read(cartProvider.notifier).addProduct(product);
      _barcodeController.clear();
      setState(() => _searchQuery = '');
    } else if (mounted) {
      // نعرض ما قُرئ فعلاً: إن كان الرقم غير رقم الملصق فالمشكلة في قراءة
      // الباركود لا في المخزون، وهذا يوفّر تخميناً طويلاً.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('لا يوجد منتج بالباركود «$text»'),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 4),
        ),
      );
    }

    _refocusBarcodeField();
  }

  /// يتحقّق أن الجلسة صالحة للبيع قبل تسجيله.
  ///
  /// بدون هذا كان البيع يُسجَّل باسم «unknown» أو على متجر فارغ حين لا
  /// تكون بيانات المستخدم قد وصلت بعد، فلا يظهر في التقارير ولا في مبيعات
  /// العامل — والبائع يرى «تمّت العملية بنجاح».
  String? _saleBlockedReason() {
    final storeId = ref.read(storeIdProvider);
    if (storeId == null || storeId.trim().isEmpty) {
      return 'لم تُحمَّل بيانات المحل بعد — انتظر لحظة ثم أعد المحاولة';
    }
    final uid = ref.read(currentUserProvider).value?.uid;
    if (uid == null || uid.trim().isEmpty) {
      return 'لم يُعرف المستخدم — أعد تسجيل الدخول';
    }
    return null;
  }

  /// معرّف البائع الحالي. يُستدعى بعد [_saleBlockedReason] فيكون مضموناً.
  String get _cashierId => ref.read(currentUserProvider).value?.uid ?? '';

  /// يُطلق كتابة متفائلة ويُبلغ بوضوح إن فشلت.
  ///
  /// الكتابة بلا انتظار مقصودة (السرعة أمام الزبونة)، لكن تركها بلا معالج
  /// خطأ كان يبتلع الفشل: الفاتورة تختفي والبائع يظنّها سُجّلت.
  void _fireWrite(Future<void> future, String what) {
    future.catchError((Object error) {
      debugPrint('sale write failed [$what] -> $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('⚠ لم تُحفظ $what — أعد العملية. $error'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 10),
            action: SnackBarAction(
              label: 'حسناً',
              textColor: Colors.white,
              onPressed: () =>
                  ScaffoldMessenger.of(context).hideCurrentSnackBar(),
            ),
          ),
        );
    });
  }

  /// إضافة منتج بالنقر على شبكة المنتجات.
  ///
  /// تفريغ خانة البحث هنا مقصود: ما دام فيها نصّ فإن Enter و Space يذهبان
  /// للبحث لا لتأكيد البيع، وهذا كان يجعل الاختصارين يبدوان معطّلين بعد
  /// البحث عن منتج بالاسم.
  void _addFromGrid(Product product) {
    ref.read(cartProvider.notifier).addProduct(product);
    _barcodeController.clear();
    setState(() => _searchQuery = '');
    _refocusBarcodeField();
  }

  /// الزر الرئيسي = بيع نقدي فوري بلا أي نافذة إطلاقاً.
  ///
  /// حُذفت بطاقة اسم الزبون منه بطلب صاحب المحل: البيع النقدي العادي لا
  /// يحتاج اسماً، والانتظار أمام الزبونة يُبطئ الطابور. من أراد ربط
  /// البيع باسم فليستعمل «كريدي» أو «فارسمون».
  void _checkout() => _startSale('نقدًا', askCustomer: false);

  /// Enter: بيع نقدي فوري بلا اسم زبون وبلا طباعة.
  void _quickSaleNoPrint() =>
      _startSale('نقدًا', print: false, askCustomer: false);

  /// Space: بيع نقدي فوري مع الطباعة.
  void _quickSaleWithPrint() => _startSale('نقدًا', askCustomer: false);

  Future<void> _startSale(
    String paymentMethod, {
    bool print = true,
    bool askCustomer = true,
  }) async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

    final blocked = _saleBlockedReason();
    if (blocked != null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(blocked),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
      return;
    }

    final subtotal = ref.read(cartProvider.notifier).totalAmount;
    final manualDiscount = ref.read(globalDiscountProvider);

    // وضع القرعة: كل مشتريات، أياً كان نوعها، تظهر لها بطاقة القرعة. الرقم
    // إجباري في الكريدي والفارسمون (بلا رقم لا تتم العملية)، واختياري في
    // البيع العادي (بلا رقم لا يدخل الزبون القرعة). الكريدي والفارسمون يسألان عن الاسم أولاً،
    // فتأتي البطاقة بعدهما والاسم مكتوب فيها. خارج هذا الوضع لا شيء يتغيّر.
    final lottery = ref.read(lotteryProvider).value ?? LotterySession.idle;
    var lotteryChoice = const LotteryNameChoice('');

    // Enter السريع يبيع نقداً بلا اسم زبون وبلا طباعة.
    CustomerSelection? selection;
    if (askCustomer) {
      // كل نوع طلب يعرض أسماء حساباته هو فقط.
      List<String>? suggestions;
      var label = 'زبائن سابقون';
      if (paymentMethod == 'كريدي') {
        suggestions =
            (ref.read(creditAccountsProvider).value ?? const [])
                .map((a) => a.customerName)
                .where((n) => n.trim().isNotEmpty)
                .toSet()
                .toList()
              ..sort();
        label = 'حسابات الكريدي';
      } else if (paymentMethod == 'فارسمون') {
        suggestions =
            (ref.read(reservationsProvider).value ?? const [])
                .map((r) => r.customerName)
                .where((n) => n.trim().isNotEmpty)
                .toSet()
                .toList()
              ..sort();
        label = 'حسابات الفارسمون';
      }

      selection = await showCustomerSelectDialog(
        context,
        paymentMethod: paymentMethod,
        allowSkip: paymentMethod == 'نقدًا',
        nameSuggestions: suggestions,
        suggestionsLabel: label,
      );
      if (selection == null || !mounted) return;
    } else {
      selection = const CustomerSelection(name: '', isVip: false);
    }

    if (lottery.active) {
      final choice = await showLotteryNameCard(
        context,
        method: paymentMethod,
        participants: groupTickets(lottery.entries),
        initialName: selection.name,
        initialPhone: _knownPhone(paymentMethod, selection),
        phoneRequired: paymentMethod != 'نقدًا',
      );
      if (choice == null || !mounted) return;
      lotteryChoice = choice;
    }

    // تخفيض VIP يُضاف فوق أي تخفيض يدوي.
    double discount = manualDiscount;
    double vipDiscount = 0;
    if (selection.isVip) {
      final percent = ref.read(vipDiscountPercentProvider);
      if (percent > 0) {
        vipDiscount = subtotal * percent / 100;
        discount += vipDiscount;
      }
    }
    if (discount > subtotal) discount = subtotal;
    final total = subtotal - discount;

    if (vipDiscount > 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('تخفيض VIP: ${vipDiscount.toStringAsFixed(2)} د.ج'),
          backgroundColor: const Color(0xFFB8860B),
          duration: const Duration(seconds: 2),
        ),
      );
    }

    switch (paymentMethod) {
      case 'كريدي':
        await _processCreditSale(
          total,
          cart,
          discount,
          selection,
          lottery: lotteryChoice,
        );
        break;
      case 'فارسمون':
        await _processReservationSale(
          total,
          cart,
          selection,
          lottery: lotteryChoice,
        );
        break;
      default:
        await _processCashSale(
          paymentMethod,
          total,
          cart,
          discount,
          selection,
          print: print,
          lottery: lotteryChoice,
        );
    }
  }

  /// تعليق السلة باسم زبونة لتعود إليها لاحقاً.
  Future<void> _holdCart() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

    final nameController = TextEditingController();
    final noteController = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.pause_circle_outline, color: Colors.blue),
            SizedBox(width: 8),
            Text('تعليق السلة'),
          ],
        ),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'تُحفظ المنتجات باسم الزبونة وتخرج من المخزون، وتستعيدها متى عادت.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: nameController,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'اسم الزبونة',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => Navigator.pop(ctx, true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteController,
                decoration: const InputDecoration(
                  labelText: 'ملاحظة (اختياري)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('تعليق'),
          ),
        ],
      ),
    );

    if (ok != true || !mounted) return;
    final name = nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('الرجاء كتابة اسم الزبونة')));
      return;
    }

    try {
      await ref
          .read(heldCartRepositoryProvider)
          .hold(
            customerName: name,
            items: cart,
            discount: ref.read(globalDiscountProvider),
            note: noteController.text,
          );
      ref.read(cartProvider.notifier).clearCart();
      ref.read(globalDiscountProvider.notifier).updateDiscount(0);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('عُلّقت سلة «$name» ✓'),
            backgroundColor: Colors.blue,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('خطأ: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// عرض السلال المعلّقة واستعادة إحداها.
  Future<void> _showHeldCarts() async {
    String query = '';
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => Consumer(
          builder: (ctx, ref2, _) {
            final all =
                ref2.watch(heldCartsProvider).value ?? const <HeldCart>[];
            // البحث بالاسم أو الملاحظة أو اسم منتج داخل السلة.
            final q = query.trim().toLowerCase();
            final carts = q.isEmpty
                ? all
                : all
                      .where(
                        (c) =>
                            c.customerName.toLowerCase().contains(q) ||
                            c.note.toLowerCase().contains(q) ||
                            c.items.any(
                              (i) => i.product.name.toLowerCase().contains(q),
                            ),
                      )
                      .toList();
            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.pause_circle_outline, color: Colors.blue),
                  const SizedBox(width: 8),
                  Text('سلال معلّقة (${carts.length})'),
                ],
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (all.isNotEmpty)
                      SectionSearchField(
                        hint: 'ابحث بالاسم أو الملاحظة أو المنتج...',
                        onChanged: (v) => setDlg(() => query = v),
                      ),
                    if (all.any((c) => !c.stockTaken))
                      OldStockBanner(
                        count: all.where((c) => !c.stockTaken).length,
                        onTake: () => _takeHeldStock(
                          all.where((c) => !c.stockTaken).toList(),
                        ),
                      ),
                    if (all.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 30),
                        child: Text(
                          'لا توجد سلال معلّقة',
                          style: TextStyle(color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      )
                    else if (carts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 30),
                        child: Text(
                          'لا توجد سلة مطابقة للبحث',
                          style: TextStyle(color: Colors.grey),
                          textAlign: TextAlign.center,
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 340),
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: carts.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, i) {
                            final held = carts[i];
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Colors.blue.withOpacity(0.12),
                                child: const Icon(
                                  Icons.person,
                                  color: Colors.blue,
                                  size: 18,
                                ),
                              ),
                              title: Text(
                                held.customerName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                '${held.itemCount} قطعة • ${held.total.toStringAsFixed(2)} د.ج'
                                '${held.note.isNotEmpty ? ' • ${held.note}' : ''}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.restore,
                                      color: Colors.green,
                                    ),
                                    tooltip: 'استعادة إلى السلة',
                                    onPressed: () async {
                                      Navigator.pop(ctx);
                                      await _restoreHeld(held);
                                    },
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: Colors.red,
                                    ),
                                    tooltip: 'حذف',
                                    onPressed: () => _deleteHeld(ctx, held),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('إغلاق'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<void> _deleteHeld(BuildContext ctx, HeldCart held) async {
    final ok = await showDialog<bool>(
      context: ctx,
      builder: (c) => AlertDialog(
        title: const Text('حذف السلة المعلّقة'),
        content: Text(
          held.stockTaken
              ? 'تُحذف سلة «${held.customerName}» وتعود منتجاتها إلى المخزون.'
              : 'تُحذف سلة «${held.customerName}».',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('رجوع'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.read(heldCartRepositoryProvider).remove(held);
  }

  /// السلال التي عُلّقت قبل أن يصير التعليق يُخرج من المخزون.
  Future<void> _takeHeldStock(List<HeldCart> old) async {
    var done = 0;
    String? error;
    for (final h in old) {
      try {
        await ref.read(heldCartRepositoryProvider).takeStock(h);
        done++;
      } catch (e) {
        error = '${h.customerName}: $e'.replaceAll('Exception: ', '');
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(error ?? 'أُخرجت بضاعة $done سلة من المخزون ✓'),
        backgroundColor: error == null ? Colors.green : Colors.red,
      ),
    );
  }

  Future<void> _restoreHeld(HeldCart held) async {
    final current = ref.read(cartProvider);
    if (current.isNotEmpty) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('السلة الحالية غير فارغة'),
          content: const Text('هل تستبدلها بالسلة المعلّقة؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('استبدال'),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }

    // تعود البضاعة إلى المخزون أولاً، ثم يُخرجها البيع كالعادة.
    await ref.read(heldCartRepositoryProvider).remove(held);
    ref.read(cartProvider.notifier).replaceAll(held.items);
    ref.read(globalDiscountProvider.notifier).updateDiscount(held.discount);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('استُعيدت سلة «${held.customerName}» ✓'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  /// ينشئ الزبون (أو يجلبه إن كان موجوداً) ويحدّث حالة VIP عند الحاجة.
  Future<Customer?> _resolveCustomer(CustomerSelection selection) async {
    if (!selection.hasName) return null;
    return ref
        .read(customerRepositoryProvider)
        .ensureCustomer(
          name: selection.name,
          isVip: selection.isVip,
          knownCustomers: ref.read(customersProvider).value,
        );
  }

  /// طباعة تلقائية للوصل دون أي نافذة تأكيد.
  ///
  /// على الهاتف لا طابعة: يُرسَل الأمر إلى حاسوب المحل فيطبع هو الوصل.
  Future<void> _printReceiptSafely(
    Sale sale, {
    String title = 'وصل بيع',
    List<MapEntry<String, String>> extraTotals = const [],
  }) async {
    try {
      final where = await RemotePrint.run(
        ref,
        kind: PrintJobKind.receipt,
        refId: sale.id,
        title: title,
        localPrint: () => ReceiptService.printReceipt(
          sale,
          settings: ref.read(printSettingsProvider),
          title: title,
          extraTotals: extraTotals,
          design: ref.read(printDesignProvider),
        ),
      );
      if (mounted && where != PrintTarget.local) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              where == PrintTarget.sentToPc
                  ? 'أُرسل الوصل إلى طابعة الحاسوب 🖨'
                  : 'تعذّر إرسال الوصل إلى الحاسوب',
            ),
            backgroundColor: where == PrintTarget.sentToPc
                ? Colors.blueGrey
                : Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تعذّرت الطباعة: $e'),
            backgroundColor: Colors.orange,
          ),
        );
      }
    }
  }

  void _finishSale(String message) {
    ref.read(cartProvider.notifier).clearCart();
    ref.read(globalDiscountProvider.notifier).updateDiscount(0.0);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.green),
      );
    }
  }

  /// رقم الزبون المسجّل من قبل (خانة الزبائن، حساب الكريدي، حجز سابق)، حتى
  /// لا يُكتب من جديد في بطاقة القرعة.
  String _knownPhone(String method, CustomerSelection selection) {
    final name = Customer.normalizeName(selection.name);
    if (name.isEmpty) return '';
    bool same(String other) => Customer.normalizeName(other) == name;
    return _firstPhone([
      selection.existing?.phoneNumber,
      for (final c in ref.read(customersProvider).value ?? const <Customer>[])
        if (same(c.name)) c.phoneNumber,
      if (method == 'كريدي')
        for (final a
            in ref.read(creditAccountsProvider).value ??
                const <CreditAccount>[])
          if (same(a.customerName)) a.phoneNumber,
      if (method == 'فارسمون')
        for (final r
            in ref.read(reservationsProvider).value ?? const <Reservation>[])
          if (same(r.customerName)) r.phoneNumber,
    ]);
  }

  /// أول رقم غير فارغ من القائمة.
  static String _firstPhone(List<String?> phones) {
    for (final p in phones) {
      if (p != null && p.trim().isNotEmpty) return p.trim();
    }
    return '';
  }

  /// يسجّل مشاركة في القرعة لمشتريات تمّت فعلاً (يُستدعى بعد نجاحها فقط).
  /// بلا اسم أو بلا رقم = لا مشاركة.
  void _enterLottery(LotteryNameChoice choice, String method, double total) {
    if (!choice.joins) return;
    unawaited(
      ref.read(lotteryRepositoryProvider).addEntry(
            name: choice.name,
            phone: choice.phone,
            method: method,
            total: total,
          ),
    );
  }

  Future<void> _processCashSale(
    String paymentMethod,
    double total,
    List<SaleItem> cart,
    double discount,
    CustomerSelection selection, {
    bool print = true,
    LotteryNameChoice lottery = const LotteryNameChoice(''),
  }) async {
    setState(() => _isProcessing = true);
    try {
      final customer = await _resolveCustomer(selection);

      final sale = Sale(
        id: const Uuid().v4(),
        items: cart,
        totalAmount: total,
        discount: discount,
        tax: 0,
        paymentMethod: paymentMethod,
        timestamp: DateTime.now(),
        cashierId: _cashierId,
        customerId: customer?.id,
        customerName: customer?.name,
        customerIsVip: customer?.isVip ?? false,
      );

      _fireWrite(
        ref.read(salesRepositoryProvider).processSale(sale),
        'الفاتورة',
      );

      if (customer != null) {
        ref
            .read(customerRepositoryProvider)
            .registerPurchase(
              customerId: customer.id,
              amount: total,
              at: sale.timestamp,
            );
      }

      _finishSale(print ? 'تمت عملية البيع بنجاح' : 'تمت البيعة بلا طباعة');
      _enterLottery(lottery, paymentMethod, total);
      if (print) unawaited(_printReceiptSafely(sale));
    } catch (e) {
      if (mounted) {
        String errorMessage = e.toString().replaceAll('Exception: ', '');
        if (e is FirebaseException) {
          errorMessage = e.message ?? errorMessage;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('خطأ: $errorMessage'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
        _focusNode.requestFocus();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = _screen(context);
    if (!_isDesktop) return screen;
    // على الحاسوب يعود المؤشر إلى خانة البحث بعد ثانية من السكون.
    return IdleRefocus(
      focusNode: _focusNode,
      canRefocus: () => !_isScannerOpen,
      child: screen,
    );
  }

  Widget _screen(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final subtotal = ref.watch(cartProvider.notifier).totalAmount;
    final isMobile = MediaQuery.sizeOf(context).width < 768;

    // اختصارات لوحة المفاتيح للبائع السريع:
    //   Enter  → بيع نقدي فوري بلا اسم زبون وبلا طباعة
    //   Space  → بيع نقدي فوري مع الطباعة
    //
    // Focus جدّ للشاشة كلّها: أي مفتاح لم يستهلكه العنصر المركَّز يصعد
    // إليه. هكذا يعمل الاختصار أينما كان التركيز — في حقل البحث، أو على
    // زر، أو حتى إن لم يلمس البائع الفأرة إطلاقاً.
    return Focus(
      focusNode: _shortcutFocus,
      skipTraversal: true,
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        // حقل البحث فيه كتابة ⇒ المفتاح له، لا للبيع.
        if (_focusNode.hasFocus && _barcodeController.text.trim().isNotEmpty) {
          return KeyEventResult.ignored;
        }
        return _runShortcut(event.logicalKey)
            ? KeyEventResult.handled
            : KeyEventResult.ignored;
      },
      child: Scaffold(
        extendBodyBehindAppBar: true,
        drawer: const AppNavigationDrawer(),
        appBar: AppBar(
          title: const Text(
            'نقطة البيع',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          backgroundColor: Colors.white.withOpacity(0.5),
          flexibleSpace: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(color: Colors.transparent),
            ),
          ),
          actions: [
            const LotteryButton(),
            IconButton(
              icon: const Icon(
                Icons.assignment_return_outlined,
                color: Color(0xFFA2829F),
              ),
              tooltip: 'إرجاع منتج',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ProductHistoryScreen()),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_sweep, color: Color(0xFFFF3B30)),
              onPressed: () {
                ref.read(cartProvider.notifier).clearCart();
                ref.read(globalDiscountProvider.notifier).updateDiscount(0.0);
                _focusNode.requestFocus();
              },
              tooltip: 'تفريغ السلة',
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: Container(
          color: Colors.transparent,
          child: Stack(
            children: [
              // Radial Gradients for Liquid Glass effect
              Positioned(
                top: -100,
                left: -50,
                child: Container(
                  width: 600,
                  height: 600,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFA2829F).withOpacity(0.15),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.6],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -150,
                right: -100,
                child: Container(
                  width: 700,
                  height: 700,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFFC6A449).withOpacity(0.12),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.55],
                    ),
                  ),
                ),
              ),

              // Main Content
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  // ملاحظة: نعتمد على عرض الشاشة الكامل (MediaQuery) وليس على
                  // ارتفاع الـ LayoutBuilder. الارتفاع يتقلّص عند فتح لوحة
                  // المفاتيح، وكان ذلك يبدّل شجرة الواجهة فيفقد حقل البحث
                  // التركيز وتُغلق لوحة المفاتيح فوراً بعد فتحها.
                  child: isMobile
                      ? SingleChildScrollView(
                          child: Column(
                            children: [
                              const LotteryBanner(),
                              SizedBox(
                                height: 340,
                                child: _buildProductsArea(context),
                              ),
                              const SizedBox(height: 16),
                              // ارتفاع تلقائي: يضمن ظهور زر "دفع / إنهاء" دائماً.
                              _buildCartArea(
                                context,
                                cart,
                                subtotal,
                                scrollable: true,
                              ),
                              const SizedBox(height: 16),
                            ],
                          ),
                        )
                      : Column(
                          children: [
                            const LotteryBanner(),
                            Expanded(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _buildProductsArea(context)),
                                  const SizedBox(width: 16),
                                  SizedBox(
                                    width: 360,
                                    child: _buildCartArea(
                                      context,
                                      cart,
                                      subtotal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCartArea(
    BuildContext context,
    List cart,
    double subtotal, {
    bool scrollable = false,
  }) {
    final discount = ref.watch(globalDiscountProvider);
    final total = subtotal - discount;

    return GlassContainer(
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisSize: scrollable ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'السلة',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDF2F8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${cart.length}',
                  style: const TextStyle(
                    color: Color(0xFFBE185D),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // أنواع البيع الأخرى + الانتظار — خارج زر التأكيد ليصل إليها
          // البائع بضغطة واحدة.
          _buildCartActions(cart),
          const Divider(height: 20),
          // في الهاتف: ارتفاع محدود بحدّ أقصى مع تمرير داخلي، حتى يبقى
          // المجموع وزر الدفع ظاهرين تحت القائمة مهما كثرت المنتجات.
          _cartItemsContainer(
            scrollable: scrollable,
            child: cart.isEmpty
                ? const Center(
                    child: Text(
                      'السلة فارغة',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: scrollable,
                    physics: scrollable ? const ClampingScrollPhysics() : null,
                    itemCount: cart.length,
                    separatorBuilder: (_, __) => const Divider(height: 16),
                    itemBuilder: (context, index) {
                      final item = cart[index];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.product.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      icon: const Icon(
                                        Icons.local_offer,
                                        size: 18,
                                        color: Colors.orange,
                                      ),
                                      onPressed: () => _showItemDiscountDialog(
                                        context,
                                        ref,
                                        item,
                                        index,
                                      ),
                                    ),
                                  ],
                                ),
                                // السعر مع زرَّي رفع وخفض بمئة دينار.
                                // الفائدة لا تُعرض في السلة إطلاقاً — بطلب صاحب المحل.
                                Row(
                                  children: [
                                    Text(
                                      '${item.unitPrice} د.ج',
                                      style: const TextStyle(
                                        color: Colors.grey,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _priceStepButton(
                                      icon: Icons.remove,
                                      color: const Color(0xFFFF3B30),
                                      onTap: () {
                                        final next = item.unitPrice - 100;
                                        ref
                                            .read(cartProvider.notifier)
                                            .updatePriceAt(
                                              index,
                                              next < 0 ? 0 : next,
                                            );
                                      },
                                    ),
                                    const SizedBox(width: 4),
                                    const Text(
                                      '100',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: Colors.grey,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    _priceStepButton(
                                      icon: Icons.add,
                                      color: const Color(0xFF30D158),
                                      onTap: () => ref
                                          .read(cartProvider.notifier)
                                          .updatePriceAt(
                                            index,
                                            item.unitPrice + 100,
                                          ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.remove_circle_outline,
                                  color: Color(0xFFFF3B30),
                                ),
                                onPressed: () => ref
                                    .read(cartProvider.notifier)
                                    .updateQuantityAt(index, item.quantity - 1),
                              ),
                              Text(
                                '${item.quantity}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.add_circle_outline,
                                  color: Color(0xFF30D158),
                                ),
                                onPressed: () => ref
                                    .read(cartProvider.notifier)
                                    .updateQuantityAt(index, item.quantity + 1),
                              ),
                            ],
                          ),
                        ],
                      );
                    },
                  ),
          ),
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('المجموع', style: TextStyle(fontSize: 16)),
              Text(
                '${subtotal.toStringAsFixed(2)} د.ج',
                style: const TextStyle(fontSize: 18),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text(
                    'التخفيض',
                    style: TextStyle(fontSize: 16, color: Colors.red),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit, size: 18, color: Colors.blue),
                    onPressed: () => _showGlobalDiscountDialog(context, ref),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              Text(
                '- ${discount.toStringAsFixed(2)} د.ج',
                style: const TextStyle(fontSize: 18, color: Colors.red),
              ),
            ],
          ),
          const Divider(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'الإجمالي',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              Text(
                '${total.toStringAsFixed(2)} د.ج',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFA2829F),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              gradient: const LinearGradient(
                colors: [Color(0xFFB59AB2), Color(0xFFA2829F)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x520A84FF),
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: cart.isEmpty || _isProcessing ? null : _checkout,
                child: Center(
                  child: _isProcessing
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : const Text(
                          'دفع / إنهاء',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
            ),
          ),
          // تذكير بالاختصارين حتى يعرف البائع أنهما موجودان ومتى يعملان.
          if (_isDesktop)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                cart.isEmpty
                    ? 'أضف منتجاً ثم اضغط Enter للبيع بلا طباعة أو Space مع الطباعة'
                    : 'Enter = بيع فوري بلا طباعة  ·  Space = بيع فوري مع الطباعة',
                style: TextStyle(
                  fontSize: 11,
                  color: cart.isEmpty ? Colors.grey : const Color(0xFF2E7D32),
                  fontWeight: cart.isEmpty
                      ? FontWeight.normal
                      : FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  /// زر صغير لتعديل سعر المنتج بمئة دينار في كل ضغطة.
  Widget _priceStepButton({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: 14, color: color),
      ),
    );
  }

  /// أزرار أعلى السلة: كريدي · فارسمون · انتظار.
  Widget _buildCartActions(List cart) {
    final hasItems = cart.isNotEmpty;
    final heldCount = ref.watch(heldCartsCountProvider);

    return Row(
      children: [
        Expanded(
          child: _cartActionButton(
            label: 'كريدي',
            icon: Icons.handshake,
            color: Colors.orange,
            enabled: hasItems && !_isProcessing,
            onTap: () => _startSale('كريدي'),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _cartActionButton(
            label: 'فارسمون',
            icon: Icons.bookmark,
            color: Colors.purple,
            enabled: hasItems && !_isProcessing,
            onTap: () => _startSale('فارسمون'),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: _cartActionButton(
            label: 'انتظار',
            icon: Icons.pause_circle_outline,
            color: Colors.blue,
            // يبقى مفعّلاً بلا سلة لعرض السلال المعلّقة السابقة.
            enabled: !_isProcessing,
            badge: heldCount,
            onTap: hasItems ? _holdCart : _showHeldCarts,
            onLongPress: _showHeldCarts,
          ),
        ),
      ],
    );
  }

  Widget _cartActionButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool enabled,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
    int badge = 0,
  }) {
    return Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: color.withOpacity(0.10),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          onLongPress: enabled ? onLongPress : null,
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color.withOpacity(0.35)),
            ),
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon, color: color, size: 17),
                      const SizedBox(height: 2),
                      Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                if (badge > 0)
                  Positioned(
                    top: 3,
                    right: 3,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$badge',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// حاوية قائمة السلة:
  /// - على الحاسوب: `Expanded` تأخذ كل المساحة المتبقّية.
  /// - على الهاتف (داخل تمرير): ارتفاع مرن بحدّ أقصى، حتى لا تبتلع القائمة
  ///   مساحة المجموع وزر الدفع.
  Widget _cartItemsContainer({
    required bool scrollable,
    required Widget child,
  }) {
    if (!scrollable) return Expanded(child: child);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 60, maxHeight: 260),
      child: child,
    );
  }

  Widget _buildProductsArea(BuildContext context) {
    return GlassContainer(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.8),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white),
                  ),
                  child: TextField(
                    controller: _barcodeController,
                    focusNode: _focusNode,
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(color: Color(0xFF4A3546)),
                    decoration: InputDecoration(
                      hintText: 'ابحث بالاسم أو الباركود...',
                      hintStyle: const TextStyle(color: Colors.grey),
                      border: InputBorder.none,
                      prefixIcon: const Icon(Icons.search, color: Colors.grey),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear, color: Colors.grey),
                              onPressed: () {
                                _barcodeController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                    onChanged: _onBarcodeChanged,
                    onSubmitted: _processBarcode,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GlassContainer(
                width: 52,
                height: 52,
                borderRadius: BorderRadius.circular(12),
                child: IconButton(
                  icon: const Icon(
                    Icons.qr_code_scanner,
                    color: Color(0xFFA2829F),
                  ),
                  tooltip: 'مسح بالكاميرا',
                  onPressed: () async {
                    // مسح متواصل: كل منتج يُمسح يدخل السلة مباشرة، والسلة
                    // تُزامَن آنياً مع بقية الأجهزة (الهاتف ↔ الحاسوب).
                    // قراءة واحدة ثم تُغلق الكاميرا. كانت تُعاد فتحها
                    // تلقائياً لمسح منتج آخر، وهو سلوك مزعج أمام الزبونة.
                    _isScannerOpen = true;
                    final code = await c_dialog.scanBarcodeOnce(context);
                    _isScannerOpen = false;
                    if (code != null && code.isNotEmpty) {
                      await _processBarcode(code);
                    }
                    _refocusBarcodeField();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            _searchQuery.trim().isEmpty ? 'المنتجات السريعة' : 'نتائج البحث',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _QuickProductsGrid(
              query: _searchQuery,
              onPick: _addFromGrid,
            ),
          ),
        ],
      ),
    );
  }

  void _onBarcodeChanged(String value) {
    final normalized = BarcodeMatcher.normalize(value);
    if (normalized != value) {
      _barcodeController.value = _barcodeController.value.copyWith(
        text: normalized,
        selection: TextSelection.collapsed(offset: normalized.length),
        composing: TextRange.empty,
      );
    }
    setState(() => _searchQuery = normalized);
  }

  void _showGlobalDiscountDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController(
      text: ref.read(globalDiscountProvider).toString(),
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تخفيض على إجمالي السلة'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'قيمة التخفيض (د.ج)'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              final val = double.tryParse(controller.text) ?? 0.0;
              ref.read(globalDiscountProvider.notifier).updateDiscount(val);
              Navigator.pop(ctx);
            },
            child: const Text('تطبيق'),
          ),
        ],
      ),
    );
  }

  void _showItemDiscountDialog(
    BuildContext context,
    WidgetRef ref,
    SaleItem item,
    int index,
  ) {
    final controller = TextEditingController(text: item.unitPrice.toString());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تعديل سعر المنتج'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('السعر الأصلي: ${item.product.sellPrice} د.ج'),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'السعر الجديد بعد التخفيض',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () {
              final newPrice =
                  double.tryParse(controller.text) ?? item.unitPrice;
              ref.read(cartProvider.notifier).updatePriceAt(index, newPrice);
              Navigator.pop(ctx);
            },
            child: const Text('تطبيق'),
          ),
        ],
      ),
    );
  }

  Future<void> _processCreditSale(
    double total,
    List<SaleItem> cart,
    double discount,
    CustomerSelection selection, {
    LotteryNameChoice lottery = const LotteryNameChoice(''),
  }) async {
    final amountPaid = await showDialog<double>(
      context: context,
      builder: (context) =>
          _CreditAmountDialog(total: total, customerName: selection.name),
    );
    if (amountPaid == null || !mounted) return;

    setState(() => _isProcessing = true);
    try {
      final customer = await _resolveCustomer(selection);

      // البحث عن حساب كريدي بنفس الاسم، وإلا ننشئ حساباً جديداً.
      final accounts =
          ref.read(creditAccountsProvider).value ?? const <CreditAccount>[];
      final normalized = selection.name.trim().toLowerCase();
      CreditAccount? existingAccount;
      for (final account in accounts) {
        if (account.customerName.trim().toLowerCase() == normalized) {
          existingAccount = account;
          break;
        }
      }

      final String finalAccountId = existingAccount?.id ?? const Uuid().v4();

      if (existingAccount == null) {
        final account = CreditAccount(
          id: finalAccountId,
          customerName: selection.name.trim(),
          // رقم الزبون (من خانة الزبائن أو بطاقة القرعة) لرسائل الدين.
          phoneNumber: _firstPhone([lottery.phone, customer?.phoneNumber]),
          totalDebt: total,
          paidAmount: amountPaid,
          createdAt: DateTime.now(),
        );
        _fireWrite(
          ref.read(creditRepositoryProvider).createAccount(account),
          'حساب الكريدي',
        );
      } else {
        final storeId = ref.read(storeIdProvider) ?? '';
        FirebaseFirestore.instance
            .collection('stores')
            .doc(storeId)
            .collection('credit_accounts')
            .doc(finalAccountId)
            .update({
              'totalDebt': FieldValue.increment(total),
              'paidAmount': FieldValue.increment(amountPaid),
              // حساب بلا رقم، أو كُتب له رقم جديد الآن: نحفظه.
              if ((existingAccount.phoneNumber.trim().isEmpty ||
                      lottery.phone.isNotEmpty) &&
                  _firstPhone([lottery.phone, customer?.phoneNumber])
                      .isNotEmpty)
                'phoneNumber':
                    _firstPhone([lottery.phone, customer?.phoneNumber]),
            });
      }

      final cashierId = _cashierId;

      final sale = Sale(
        id: const Uuid().v4(),
        items: cart,
        totalAmount: total,
        discount: discount,
        tax: 0,
        paymentMethod: 'كريدي',
        timestamp: DateTime.now(),
        cashierId: cashierId,
        customerId: customer?.id,
        customerName: customer?.name ?? selection.name.trim(),
        customerIsVip: customer?.isVip ?? selection.isVip,
        creditAccountId: finalAccountId,
      );
      _fireWrite(
        ref.read(salesRepositoryProvider).processSale(sale),
        'الفاتورة',
      );

      if (customer != null) {
        ref
            .read(customerRepositoryProvider)
            .registerPurchase(
              customerId: customer.id,
              amount: total,
              at: sale.timestamp,
            );
      }

      if (amountPaid > 0) {
        final storeId = ref.read(storeIdProvider) ?? '';
        FirebaseFirestore.instance
            .collection('stores')
            .doc(storeId)
            .collection('cashbox_transactions')
            .doc(const Uuid().v4())
            .set({
              'type': 'Income',
              'amount': amountPaid,
              'note': 'دفعة أولى لكريدي مبيعات',
              'saleId': sale.id,
              'creditAccountId': finalAccountId,
              'costRatio': total > 0 ? saleCost(sale) / total : 0,
              'timestamp': DateTime.now().toIso8601String(),
              'userId': cashierId,
            });
      }

      _finishSale('تم البيع (كريدي) بنجاح');
      _enterLottery(lottery, 'كريدي', total);
      final debtBefore = existingAccount?.remainingAmount ?? 0;
      unawaited(
        ref.read(smsEventsProvider).creditSale(
              saleId: sale.id,
              name: selection.name.trim(),
              phone: _firstPhone([
                // الرقم المكتوب الآن أحدث من كل رقم محفوظ.
                lottery.phone,
                existingAccount?.phoneNumber,
                customer?.phoneNumber,
              ]),
              customerId: customer?.id ?? '',
              amount: total - amountPaid,
              remainingAfter: debtBefore + total - amountPaid,
            ),
      );
      unawaited(
        _printReceiptSafely(
          sale,
          title: 'وصل بيع بالكريدي',
          extraTotals: [
            MapEntry('المدفوع الآن (د.ج)', amountPaid.toStringAsFixed(2)),
            MapEntry(
              'الباقي في الذمة (د.ج)',
              (total - amountPaid).toStringAsFixed(2),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
        _focusNode.requestFocus();
      }
    }
  }

  Future<void> _processReservationSale(
    double total,
    List<SaleItem> cart,
    CustomerSelection selection, {
    LotteryNameChoice lottery = const LotteryNameChoice(''),
  }) async {
    final depositAmount = await showDialog<double>(
      context: context,
      builder: (context) =>
          _ReservationDepositDialog(total: total, customerName: selection.name),
    );
    if (depositAmount == null || !mounted) return;

    setState(() => _isProcessing = true);
    try {
      final customer = await _resolveCustomer(selection);

      final res = Reservation(
        id: const Uuid().v4(),
        customerName: customer?.name ?? selection.name.trim(),
        phoneNumber: _firstPhone([lottery.phone, customer?.phoneNumber]),
        items: cart,
        depositAmount: depositAmount,
        totalAmount: total,
        createdAt: DateTime.now(),
        customerId: customer?.id ?? '',
        customerIsVip: customer?.isVip ?? selection.isVip,
      );

      // نقص الكمية يوقف الحجز هنا: قبل الوصل والرسالة وتفريغ السلة.
      final write = await ref
          .read(reservationRepositoryProvider)
          .prepareReservation(res, userId: _cashierId);
      _fireWrite(write.commit(), 'الفارسمون');

      // وصل الحجز يُبنى من نفس بيانات الفاتورة حتى يحمل اسم المحل واسم الزبون.
      final voucher = Sale(
        id: res.id,
        items: cart,
        totalAmount: total,
        discount: 0,
        tax: 0,
        paymentMethod: 'فارسمون',
        timestamp: res.createdAt,
        cashierId: _cashierId,
        customerId: customer?.id,
        customerName: res.customerName,
        customerIsVip: res.customerIsVip,
      );

      _finishSale('تم حجز الفارسمون بنجاح');
      _enterLottery(lottery, 'فارسمون', total);
      unawaited(
        ref.read(smsEventsProvider).deposit(
              reservationId: res.id,
              name: res.customerName,
              phone: res.phoneNumber,
              customerId: res.customerId,
              deposit: depositAmount,
              total: total,
            ),
      );
      unawaited(
        _printReceiptSafely(
          voucher,
          title: 'وصل حجز (فارسمون)',
          extraTotals: [
            MapEntry('العربون المدفوع (د.ج)', depositAmount.toStringAsFixed(2)),
            MapEntry(
              'الباقي (د.ج)',
              (total - depositAmount).toStringAsFixed(2),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('خطأ: $e')));
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
        _focusNode.requestFocus();
      }
    }
  }
}

class _QuickProductsGrid extends ConsumerWidget {
  /// نص البحث: فارغ = عرض المنتجات السريعة فقط.
  final String query;

  /// النقر على منتج يمرّ عبر الشاشة لتُفرغ خانة البحث أيضاً،
  /// وإلّا بقي نص البحث فعطّل اختصاري Enter و Space.
  final void Function(Product product) onPick;

  const _QuickProductsGrid({this.query = '', required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inventoryAsync = ref.watch(inventoryProvider);
    final search = query.trim().toLowerCase();

    return inventoryAsync.when(
      data: (allProducts) {
        if (allProducts.isEmpty) {
          return const Center(
            child: Text('لا توجد منتجات', style: TextStyle(color: Colors.grey)),
          );
        }

        // البحث يشمل كل المخزون بالاسم أو بالباركود. بدون بحث نعرض أول 20
        // منتجاً كاختصار سريع فقط.
        final List<Product> products;
        if (search.isEmpty) {
          products = allProducts.take(20).toList();
        } else {
          products = allProducts
              .where(
                (p) =>
                    p.name.toLowerCase().contains(search) ||
                    p.barcode.toLowerCase().contains(search),
              )
              .toList();
        }

        if (products.isEmpty) {
          return const Center(
            child: Text(
              'لا يوجد منتج مطابق للبحث',
              style: TextStyle(color: Colors.grey),
            ),
          );
        }

        return GridView.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 180,
            childAspectRatio: 0.9,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount: products.length,
          itemBuilder: (context, index) {
            final product = products[index];
            return GlassContainer(
              padding: const EdgeInsets.all(12),
              child: InkWell(
                onTap: () => onPick(product),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFDF2F8),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.inventory_2_outlined,
                          color: Color(0xFFBE185D),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      product.name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${product.sellPrice} د.ج',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Color(0xFFA2829F),
                        fontSize: 14,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, st) => Center(child: Text('خطأ: $e')),
    );
  }
}

class _CreditAmountDialog extends StatefulWidget {
  final double total;
  final String customerName;

  const _CreditAmountDialog({required this.total, required this.customerName});

  @override
  State<_CreditAmountDialog> createState() => _CreditAmountDialogState();
}

class _CreditAmountDialogState extends State<_CreditAmountDialog> {
  final _amountController = TextEditingController();
  double _remaining = 0;

  @override
  void initState() {
    super.initState();
    _remaining = widget.total;
    _amountController.addListener(_updateRemaining);
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _updateRemaining() {
    final paid = double.tryParse(_amountController.text) ?? 0.0;
    setState(() => _remaining = widget.total - paid);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('البيع كـ كريدي'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الزبون: ${widget.customerName}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'الإجمالي: ${widget.total.toStringAsFixed(2)} د.ج',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'المبلغ المدفوع الآن (إن وجد)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'الباقي في الذمة:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                  Text(
                    '${_remaining.toStringAsFixed(2)} د.ج',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            final amount = double.tryParse(_amountController.text) ?? 0.0;
            Navigator.pop(context, amount);
          },
          child: const Text('تأكيد البيع'),
        ),
      ],
    );
  }
}

/// بطاقة إدخال العربون في حجز الفارسمون.
class _ReservationDepositDialog extends StatefulWidget {
  final double total;
  final String customerName;

  const _ReservationDepositDialog({
    required this.total,
    required this.customerName,
  });

  @override
  State<_ReservationDepositDialog> createState() =>
      _ReservationDepositDialogState();
}

class _ReservationDepositDialogState extends State<_ReservationDepositDialog> {
  final _amountController = TextEditingController();
  double _remaining = 0;

  @override
  void initState() {
    super.initState();
    _remaining = widget.total;
    _amountController.addListener(_updateRemaining);
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  void _updateRemaining() {
    final paid = double.tryParse(_amountController.text) ?? 0.0;
    setState(() => _remaining = widget.total - paid);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('حجز فارسمون'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'الزبون: ${widget.customerName}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'الإجمالي: ${widget.total.toStringAsFixed(2)} د.ج',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'العربون المدفوع',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'كم بقي:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                    ),
                  ),
                  Text(
                    '${_remaining.toStringAsFixed(2)} د.ج',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () {
            final amount = double.tryParse(_amountController.text) ?? 0.0;
            if (amount <= 0 || amount > widget.total) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    amount <= 0
                        ? 'الرجاء إدخال العربون المدفوع'
                        : 'العربون أكبر من ثمن البضاعة',
                  ),
                ),
              );
              return;
            }
            Navigator.pop(context, amount);
          },
          child: const Text('تأكيد الحجز'),
        ),
      ],
    );
  }
}
