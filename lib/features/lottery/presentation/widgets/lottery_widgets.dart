import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sms/domain/sms_logic.dart';
import '../../data/lottery_repository.dart';
import '../../domain/lottery_math.dart';
import '../screens/lottery_screen.dart';

/// يوحّد رقم الهاتف المكتوب في بطاقة القرعة (أو `null` إن لم يكن صالحاً).
String? normalizeLotteryPhone(String raw) => normalizePhone(raw);

const _gold = Color(0xFFC6A449);
const _goldDark = Color(0xFFB8860B);

/// يفتح قسم القرعة.
void openLotteryScreen(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const LotteryScreen()));
}

/// زر القرعة في شريط نقطة البيع: اختصار لقسم القرعة.
///
/// ذهبي ممتلئ حين يكون وضع القرعة مشغّلاً، وعليه عدد المشاركات.
class LotteryButton extends ConsumerWidget {
  const LotteryButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(lotteryProvider).value ?? LotterySession.idle;
    final active = session.active;

    return Tooltip(
      message: active ? 'القرعة (الوضع مشغّل)' : 'القرعة',
      child: InkResponse(
        key: const Key('lottery-button'),
        radius: 26,
        onTap: () => openLotteryScreen(context),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? _gold : Colors.transparent,
                  ),
                  child: Icon(
                    Icons.card_giftcard,
                    color: active ? Colors.white : _goldDark,
                    size: 22,
                  ),
                ),
                if (active && session.entries.isNotEmpty)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      key: const Key('lottery-count'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFA2829F),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        '${session.entries.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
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
}

/// شريط يذكّر أن القرعة مفعّلة، وعدد المشاركات. الضغط يعرض المشاركين.
class LotteryBanner extends ConsumerWidget {
  const LotteryBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(lotteryProvider).value ?? LotterySession.idle;
    if (!session.active) return const SizedBox.shrink();
    final rows = groupTickets(session.entries);
    final tickets = rows.fold<int>(0, (sum, r) => sum + r.tickets);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        key: const Key('lottery-banner'),
        color: _gold.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openLotteryScreen(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _gold.withValues(alpha: 0.5)),
            ),
            child: Row(
              children: [
                const Icon(Icons.card_giftcard, color: _goldDark, size: 20),
                const SizedBox(width: 10),
                const Text(
                  'القرعة مفعّلة',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: _goldDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tickets == 0
                        ? 'لا مشاركات بعد'
                        : '$tickets مشاركة • ${rows.length} زبون',
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
                const Icon(Icons.chevron_left, color: _goldDark),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ما يختاره البائع في بطاقة القرعة. [name] فارغ = بيع بلا مشاركة.
class LotteryNameChoice {
  final String name;

  /// رقم الهاتف (اختياري، موحّد بصيغة 0XXXXXXXXX أو فارغ).
  final String phone;
  const LotteryNameChoice(this.name, [this.phone = '']);
  bool get joins => name.trim().isNotEmpty;
}

/// بطاقة كتابة اسم الزبون (ورقمه اختيارياً) لمشتريات في وضع القرعة.
///
/// يرجع `null` إن أُلغيت العملية (لا يُتمّ البيع)، و[LotteryNameChoice] بالاسم،
/// أو باسم فارغ إن اختار البائع إتمام البيع بلا مشاركة. [initialName] يملأ
/// الاسم مسبقاً (الكريدي والفارسمون سألا عنه قبلها).
Future<LotteryNameChoice?> showLotteryNameCard(
  BuildContext context, {
  required String method,
  List<LotteryRow> participants = const [],
  String initialName = '',
  String initialPhone = '',
}) {
  return showDialog<LotteryNameChoice>(
    context: context,
    barrierDismissible: false,
    builder: (_) => LotteryNameCard(
      method: method,
      participants: participants,
      initialName: initialName,
      initialPhone: initialPhone,
    ),
  );
}

class LotteryNameCard extends StatefulWidget {
  final String method;

  /// من سبق تسجيلهم في هذه القرعة، لإعادة زبونة اشترت من قبل بنقرة
  /// (يُملأ رقمها أيضاً إن كان مسجّلاً).
  final List<LotteryRow> participants;
  final String initialName;
  final String initialPhone;

  const LotteryNameCard({
    super.key,
    required this.method,
    this.participants = const [],
    this.initialName = '',
    this.initialPhone = '',
  });

  @override
  State<LotteryNameCard> createState() => _LotteryNameCardState();
}

class _LotteryNameCardState extends State<LotteryNameCard> {
  late final _name = TextEditingController(text: widget.initialName.trim());
  late final _phone = TextEditingController(text: widget.initialPhone.trim());
  String? _phoneError;

  @override
  void initState() {
    super.initState();
    // زبونة سبق أن سجّلت رقمها في هذه القرعة: نملؤه تلقائياً.
    if (_phone.text.isEmpty && _name.text.isNotEmpty) {
      final known = _rowFor(_name.text);
      if (known != null && known.hasPhone) _phone.text = known.phone;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  LotteryRow? _rowFor(String name) {
    final key = nameKey(name);
    for (final r in widget.participants) {
      if (nameKey(r.name) == key) return r;
    }
    return null;
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اكتب اسم الزبون، أو اضغط «بدون مشاركة»')),
      );
      return;
    }
    final rawPhone = _phone.text.trim();
    String phone = '';
    if (rawPhone.isNotEmpty) {
      final normalized = normalizeLotteryPhone(rawPhone);
      if (normalized == null) {
        setState(
          () =>
              _phoneError = 'رقم غير صحيح (مثال: 0550123456) — أو اتركه فارغاً',
        );
        return;
      }
      phone = normalized;
    }
    Navigator.pop(context, LotteryNameChoice(name, phone));
  }

  List<LotteryRow> _matches() {
    final query = nameKey(_name.text);
    return widget.participants
        .where((r) => query.isEmpty || nameKey(r.name).contains(query))
        .where((r) => nameKey(r.name) != query)
        .take(6)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches();
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.card_giftcard, color: _goldDark, size: 22),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'القرعة — اسم الزبون',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            'نوع الطلب: ${widget.method}',
            style: const TextStyle(
              fontSize: 12,
              color: Colors.grey,
              fontWeight: FontWeight.normal,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('lottery-name-field'),
                controller: _name,
                autofocus: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: 'اكتب اسم الزبون',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('lottery-phone-field'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                onChanged: (_) {
                  if (_phoneError != null) setState(() => _phoneError = null);
                },
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'رقم الهاتف (اختياري)',
                  hintText: '0550123456',
                  errorText: _phoneError,
                  errorMaxLines: 2,
                  border: const OutlineInputBorder(),
                  prefixIcon: const Icon(Icons.phone_outlined),
                ),
              ),
              if (matches.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text(
                  'مشاركون في هذه القرعة',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final row in matches)
                      ActionChip(
                        label: Text(row.name),
                        avatar: row.hasPhone
                            ? const Icon(Icons.phone, size: 14)
                            : null,
                        onPressed: () => setState(() {
                          _name.value = TextEditingValue(
                            text: row.name,
                            selection: TextSelection.collapsed(
                              offset: row.name.length,
                            ),
                          );
                          if (row.hasPhone) _phone.text = row.phone;
                          _phoneError = null;
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('lottery-cancel'),
          onPressed: () => Navigator.pop(context, null),
          child: const Text('إلغاء'),
        ),
        TextButton(
          key: const Key('lottery-skip'),
          onPressed: () => Navigator.pop(context, const LotteryNameChoice('')),
          child: const Text('بدون مشاركة'),
        ),
        ElevatedButton(
          key: const Key('lottery-submit'),
          onPressed: _submit,
          child: const Text('تسجيل'),
        ),
      ],
    );
  }
}
