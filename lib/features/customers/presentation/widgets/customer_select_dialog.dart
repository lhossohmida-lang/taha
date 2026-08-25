import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/customer_model.dart';
import '../providers/customer_provider.dart';

/// نتيجة بطاقة اختيار الزبون في نقطة البيع.
class CustomerSelection {
  /// اسم الزبون (فارغ = بيع بدون اسم زبون).
  final String name;

  /// هل تم تحديده كزبون VIP.
  final bool isVip;

  /// الزبون الموجود مسبقاً إن تم اختياره من القائمة.
  final Customer? existing;

  const CustomerSelection({
    required this.name,
    required this.isVip,
    this.existing,
  });

  bool get hasName => name.trim().isNotEmpty;
}

/// يعرض بطاقة كتابة اسم الزبون بعد اختيار نوع الطلب.
///
/// - [allowSkip] يسمح بإتمام البيع بدون اسم زبون (البيع النقدي).
/// - يرجع `null` إذا ألغى المستخدم العملية.
/// - [nameSuggestions] إن مُرّرت، عُرضت بدل قائمة الزبائن العامة.
///   الكريدي يعرض أصحاب حسابات الكريدي فقط، والفارسمون أصحاب الحجوزات
///   فقط — إظهار كل الزبائن كان يُربك البائعة.
Future<CustomerSelection?> showCustomerSelectDialog(
  BuildContext context, {
  required String paymentMethod,
  bool allowSkip = true,
  String initialName = '',
  List<String>? nameSuggestions,
  String suggestionsLabel = 'زبائن سابقون',
}) {
  return showDialog<CustomerSelection>(
    context: context,
    barrierDismissible: false,
    builder: (_) => CustomerSelectDialog(
      paymentMethod: paymentMethod,
      allowSkip: allowSkip,
      initialName: initialName,
      nameSuggestions: nameSuggestions,
      suggestionsLabel: suggestionsLabel,
    ),
  );
}

class CustomerSelectDialog extends ConsumerStatefulWidget {
  final String paymentMethod;
  final bool allowSkip;
  final String initialName;

  /// أسماء جاهزة تُعرض بدل قائمة الزبائن (حسابات كريدي أو فارسمون).
  final List<String>? nameSuggestions;
  final String suggestionsLabel;

  const CustomerSelectDialog({
    super.key,
    required this.paymentMethod,
    this.allowSkip = true,
    this.initialName = '',
    this.nameSuggestions,
    this.suggestionsLabel = 'زبائن سابقون',
  });

  @override
  ConsumerState<CustomerSelectDialog> createState() => _CustomerSelectDialogState();
}

class _CustomerSelectDialogState extends ConsumerState<CustomerSelectDialog> {
  late final TextEditingController _nameController;
  bool _isVip = false;
  Customer? _selected;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _nameController.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    // إذا غيّر المستخدم الاسم يدوياً بعد اختيار زبون، نفكّ الارتباط.
    if (_selected != null && _selected!.name != _nameController.text) {
      setState(() => _selected = null);
    } else {
      setState(() {});
    }
  }

  void _selectCustomer(Customer customer) {
    setState(() {
      _selected = customer;
      _isVip = customer.isVip;
      _nameController.value = TextEditingValue(
        text: customer.name,
        selection: TextSelection.collapsed(offset: customer.name.length),
      );
    });
    FocusScope.of(context).unfocus();
  }

  /// أسماء الحسابات المطابقة حين تُمرَّر قائمة خاصة (كريدي / فارسمون).
  List<String> _nameMatches() {
    final all = widget.nameSuggestions ?? const <String>[];
    final query = _nameController.text.trim().toLowerCase();
    if (query.isEmpty) return all.take(8).toList();
    return all.where((n) => n.toLowerCase().contains(query)).take(10).toList();
  }

  List<Customer> _matches(List<Customer> all) {
    final query = _nameController.text.trim().toLowerCase();
    if (query.isEmpty) {
      final recent = [...all]..sort((a, b) {
          final ad = a.lastPurchaseAt ?? a.createdAt;
          final bd = b.lastPurchaseAt ?? b.createdAt;
          return bd.compareTo(ad);
        });
      return recent.take(6).toList();
    }
    return all
        .where((c) => c.name.toLowerCase().contains(query))
        .take(8)
        .toList();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      if (widget.allowSkip) {
        Navigator.pop(context, const CustomerSelection(name: '', isVip: false));
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرجاء كتابة اسم الزبون')),
      );
      return;
    }
    Navigator.pop(
      context,
      CustomerSelection(name: name, isVip: _isVip, existing: _selected),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usingNames = widget.nameSuggestions != null;
    final all = usingNames
        ? const <Customer>[]
        : (ref.watch(customersProvider).value ?? const <Customer>[]);
    final matches = usingNames ? const <Customer>[] : _matches(all);
    final nameMatches = usingNames ? _nameMatches() : const <String>[];
    final isNewCustomer =
        _selected == null && _nameController.text.trim().isNotEmpty;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('اسم الزبون', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(
            'نوع الطلب: ${widget.paymentMethod}',
            style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.normal),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'اكتب اسم الزبون',
                hintText: widget.allowSkip ? 'اتركه فارغاً للبيع بدون اسم' : null,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.person_outline),
                suffixIcon: _nameController.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _nameController.clear();
                          setState(() {
                            _selected = null;
                            _isVip = false;
                          });
                        },
                      ),
              ),
            ),
            const SizedBox(height: 12),

            // زر تحديد الزبون كـ VIP
            _VipToggleButton(
              isVip: _isVip,
              onPressed: () => setState(() => _isVip = !_isVip),
            ),

            if (_selected != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.green.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.green.withOpacity(0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'زبون مسجّل • ${_selected!.purchaseCount} فاتورة سابقة',
                        style: const TextStyle(fontSize: 12, color: Colors.green),
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (isNewCustomer) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.blue.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue.withOpacity(0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.person_add_alt, color: Colors.blue, size: 18),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'زبون جديد — سيُضاف تلقائياً إلى خانة الزبائن',
                        style: TextStyle(fontSize: 12, color: Colors.blue),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            if (usingNames) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  nameMatches.isEmpty
                      ? 'لا يوجد حساب مطابق — سيُفتح حساب جديد بهذا الاسم'
                      : widget.suggestionsLabel,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              if (nameMatches.isNotEmpty) ...[
                const SizedBox(height: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 190),
                  child: Material(
                    color: Colors.transparent,
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: nameMatches.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final name = nameMatches[index];
                        return ListTile(
                          dense: true,
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 8),
                          leading: CircleAvatar(
                            radius: 15,
                            backgroundColor:
                                const Color(0xFFA2829F).withOpacity(0.15),
                            child: const Icon(Icons.badge_outlined,
                                size: 16, color: Color(0xFFA2829F)),
                          ),
                          title:
                              Text(name, style: const TextStyle(fontSize: 13)),
                          onTap: () {
                            setState(() {
                              _selected = null;
                              _nameController.value = TextEditingValue(
                                text: name,
                                selection: TextSelection.collapsed(
                                    offset: name.length),
                              );
                            });
                            FocusScope.of(context).unfocus();
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
            ] else if (matches.isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  _nameController.text.trim().isEmpty ? 'زبائن سابقون' : 'نتائج البحث',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 170),
                child: Material(
                  color: Colors.transparent,
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: matches.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final customer = matches[index];
                      return ListTile(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                        leading: CircleAvatar(
                          radius: 15,
                          backgroundColor: customer.isVip
                              ? const Color(0xFFC6A449).withOpacity(0.2)
                              : Colors.grey.withOpacity(0.15),
                          child: Icon(
                            customer.isVip ? Icons.workspace_premium : Icons.person,
                            size: 16,
                            color: customer.isVip ? const Color(0xFFB8860B) : Colors.grey,
                          ),
                        ),
                        title: Text(customer.name, style: const TextStyle(fontSize: 13)),
                        subtitle: customer.purchaseCount > 0
                            ? Text(
                                '${customer.purchaseCount} فاتورة • ${customer.totalSpent.toStringAsFixed(0)} د.ج',
                                style: const TextStyle(fontSize: 11),
                              )
                            : null,
                        trailing: customer.isVip
                            ? const Text('VIP',
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFB8860B)))
                            : null,
                        onTap: () => _selectCustomer(customer),
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('إلغاء'),
        ),
        if (widget.allowSkip)
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              const CustomerSelection(name: '', isVip: false),
            ),
            child: const Text('بدون اسم'),
          ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}

class _VipToggleButton extends StatelessWidget {
  final bool isVip;
  final VoidCallback onPressed;

  const _VipToggleButton({required this.isVip, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xFFC6A449);
    return SizedBox(
      height: 48,
      child: Material(
        color: isVip ? gold : Colors.white,
        borderRadius: BorderRadius.circular(12),
        elevation: isVip ? 3 : 0,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: isVip ? gold : Colors.grey.shade400, width: 1.4),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isVip ? Icons.workspace_premium : Icons.workspace_premium_outlined,
                  color: isVip ? Colors.white : Colors.grey.shade600,
                ),
                const SizedBox(width: 8),
                Text(
                  isVip ? 'زبون VIP ✓' : 'تحديد كزبون VIP',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isVip ? Colors.white : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
