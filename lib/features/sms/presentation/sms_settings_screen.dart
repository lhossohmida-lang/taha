import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../data/sms_background.dart';
import '../data/sms_device_identity.dart';
import '../data/sms_events.dart';
import '../data/sms_repository.dart';
import '../data/sms_transport.dart';
import '../domain/sms_logic.dart';
import '../domain/sms_models.dart';

const _accent = Color(0xFFA2829F);
const _goldDark = Color(0xFFB8860B);

/// معرّف هذا الجهاز (لمعرفة هل هو الهاتف المرسل).
final smsThisDeviceIdProvider = FutureProvider<String>(
  (ref) => SmsDeviceIdentity.id(),
);

/// صفحة «الرسائل التلقائية» في الإعدادات.
class SmsSettingsScreen extends ConsumerWidget {
  const SmsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(smsSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('الرسائل التلقائية (SMS)')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('خطأ: $e')),
        data: (s) => _SmsSettingsBody(settings: s),
      ),
    );
  }
}

class _SmsSettingsBody extends ConsumerWidget {
  final SmsSettings settings;
  const _SmsSettingsBody({required this.settings});

  void _save(WidgetRef ref, SmsSettings next) =>
      ref.read(smsRepositoryProvider).saveSettings(next);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = settings;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _MasterCard(settings: s, onSave: (n) => _save(ref, n)),
        const SizedBox(height: 12),
        _SenderCard(settings: s, onSave: (n) => _save(ref, n)),
        const SizedBox(height: 12),
        _Section(
          icon: Icons.chat_outlined,
          title: 'أنواع الرسائل ونصوصها',
          subtitle:
              'شغّل ما تريد واكتب نصّه. الكلمات بين { } تُستبدل تلقائياً.',
          children: [
            for (final type in SmsType.configurable)
              _TemplateTile(
                key: Key('sms-type-${type.id}'),
                type: type,
                settings: s,
                onSave: (n) => _save(ref, n),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _RulesCard(settings: s, onSave: (n) => _save(ref, n)),
        const SizedBox(height: 12),
        _TestCard(settings: s),
        const SizedBox(height: 12),
        const _LogCard(),
        const SizedBox(height: 24),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;
  const _Section({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.85),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: _accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...children,
          ],
        ),
      ),
    );
  }
}

// ── المفتاح الرئيسي ───────────────────────────────────────────

class _MasterCard extends ConsumerWidget {
  final SmsSettings settings;
  final ValueChanged<SmsSettings> onSave;
  const _MasterCard({required this.settings, required this.onSave});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(smsDevicesProvider).value ?? const <SmsDevice>[];
    SmsDevice? sender;
    for (final d in devices) {
      if (d.id == settings.senderDeviceId) sender = d;
    }
    final now = DateTime.now();
    String status;
    if (!settings.enabled) {
      status = 'مطفأ — لا تُرسل أي رسالة تلقائية.';
    } else if (sender == null) {
      status = 'مشغّل، لكن لم يُختر هاتف يرسل.';
    } else if (sender.onlineAt(now)) {
      status = 'مشغّل — يرسل من «${sender.name}» (متّصل الآن).';
    } else {
      status =
          'مشغّل — «${sender.name}» غير متّصل: الرسائل تنتظر حتى يُفتح '
          'التطبيق فيه (وتُلغى إن انتظرت أكثر من يوم).';
    }

    return Material(
      color: settings.enabled
          ? const Color(0xFFF6EDD6)
          : Colors.white.withValues(alpha: 0.85),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: settings.enabled
              ? _goldDark.withValues(alpha: 0.5)
              : Colors.black12,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: SwitchListTile(
        key: const Key('sms-master'),
        value: settings.enabled,
        activeThumbColor: _goldDark,
        secondary: const Icon(Icons.sms_outlined, color: _goldDark),
        title: const Text(
          'تشغيل الرسائل التلقائية',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(status, style: const TextStyle(fontSize: 12)),
        onChanged: (on) async {
          final messenger = ScaffoldMessenger.of(context);
          if (on && !settings.hasSender) {
            messenger.showSnackBar(
              const SnackBar(
                content: Text(
                  'اختر أولاً الهاتف الذي يرسل الرسائل (في الأسفل)',
                ),
              ),
            );
            return;
          }
          onSave(settings.copyWith(enabled: on));
          if (!on) {
            final n = await ref.read(smsRepositoryProvider).cancelAllPending();
            if (n > 0) {
              messenger.showSnackBar(
                SnackBar(content: Text('أُلغيت $n رسالة كانت تنتظر الإرسال')),
              );
            }
          }
        },
      ),
    );
  }
}

// ── الهاتف المرسل ─────────────────────────────────────────────

class _SenderCard extends ConsumerWidget {
  final SmsSettings settings;
  final ValueChanged<SmsSettings> onSave;
  const _SenderCard({required this.settings, required this.onSave});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(smsDevicesProvider).value ?? const <SmsDevice>[];
    final me = ref.watch(smsThisDeviceIdProvider).value;
    final transport = ref.watch(smsTransportProvider);
    final now = DateTime.now();
    final registered = devices.any((d) => d.id == me);
    final fmt = DateFormat('dd/MM HH:mm');

    return _Section(
      icon: Icons.phone_android,
      title: 'الهاتف الذي يرسل',
      subtitle:
          'الرسائل تخرج من شريحة هاتف أندرويد واحد تختاره. يفتح التطبيق فيه '
          'مرة، ثم يرسل فوراً حتى والشاشة مطفأة (يظهر إشعار دائم).',
      children: [
        if (devices.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: Text(
              'لا يوجد هاتف مسجّل بعد. افتح التطبيق على هاتف أندرويد فيه '
              'شريحة، وادخل إلى هذه الصفحة واضغط «استعمل هذا الهاتف للإرسال».',
              style: TextStyle(fontSize: 12, color: Colors.black54),
            ),
          ),
        RadioGroup<String>(
          groupValue: settings.senderDeviceId,
          onChanged: (id) {
            if (id == null) return;
            onSave(settings.copyWith(senderDeviceId: id, senderSimId: -1));
          },
          child: Column(
            children: [
              for (final d in devices)
                RadioListTile<String>(
                  key: Key('sms-device-${d.id}'),
                  value: d.id,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    d.id == me ? '${d.name} (هذا الجهاز)' : d.name,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    [
                      d.onlineAt(now)
                          ? 'متّصل الآن'
                          : (d.lastSeen == null
                                ? 'لم يظهر بعد'
                                : 'آخر ظهور ${fmt.format(d.lastSeen!.toLocal())}'),
                      if (!d.permissionGranted) 'بلا صلاحية إرسال',
                      if (d.id == settings.senderDeviceId &&
                          settings.senderSimId >= 0 &&
                          d.sims[settings.senderSimId] != null)
                        d.sims[settings.senderSimId]!,
                    ].join(' • '),
                    style: const TextStyle(fontSize: 12),
                  ),
                  secondary: d.id == settings.senderDeviceId
                      ? null
                      : IconButton(
                          tooltip: 'إزالة من القائمة',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () => ref
                              .read(smsRepositoryProvider)
                              .removeDevice(d.id),
                        ),
                ),
            ],
          ),
        ),
        if (transport.supported && me != null) ...[
          const SizedBox(height: 6),
          if (!registered || settings.senderDeviceId != me)
            OutlinedButton.icon(
              key: const Key('sms-use-this-phone'),
              icon: const Icon(Icons.phone_android),
              label: const Text('استعمل هذا الهاتف للإرسال'),
              onPressed: () => _useThisPhone(context, ref, me, devices),
            ),
          if (settings.senderDeviceId == me)
            _SimPicker(settings: settings, onSave: onSave, deviceId: me),
        ] else if (!transport.supported)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'هذا الجهاز لا يرسل الرسائل (الحاسوب لا شريحة فيه). يمكنك من هنا '
              'اختيار الهاتف وتعديل كل شيء، والإرسال يكون من الهاتف.',
              style: TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ),
      ],
    );
  }

  Future<void> _useThisPhone(
    BuildContext context,
    WidgetRef ref,
    String me,
    List<SmsDevice> devices,
  ) async {
    final transport = ref.read(smsTransportProvider);
    final repo = ref.read(smsRepositoryProvider);
    final messenger = ScaffoldMessenger.of(context);
    final granted = await transport.requestPermission();
    if (!granted) {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('لم تُعطَ صلاحية الرسائل'),
          content: const Text(
            'يحتاج التطبيق صلاحية «الرسائل القصيرة» ليرسل من شريحة الهاتف.\n\n'
            'إن لم تظهر نافذة السماح، أو ظهرت عبارة «إعداد مقيَّد»: افتح '
            'إعدادات الهاتف ← التطبيقات ← taha_boutique ← النقاط الثلاث في '
            'الأعلى ← «السماح بالإعدادات المقيّدة»، ثم الأذونات ← الرسائل '
            'القصيرة ← سماح. بعدها اضغط الزر من جديد.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
      return;
    }
    await SmsBackground.allowInBackground();
    if (!context.mounted) return;
    String? existing;
    for (final d in devices) {
      if (d.id == me) existing = d.name;
    }
    final name = await _askName(context, existing ?? 'هاتف المحل');
    if (name == null) return;
    final sims = await transport.sims();
    await repo.saveDevice(
      SmsDevice(
        id: me,
        name: name,
        lastSeen: DateTime.now(),
        permissionGranted: true,
        sims: sims,
      ),
    );
    onSave(settings.copyWith(senderDeviceId: me, senderSimId: -1));
    messenger.showSnackBar(
      SnackBar(content: Text('«$name» هو الآن الهاتف الذي يرسل الرسائل')),
    );
  }

  Future<String?> _askName(BuildContext context, String initial) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم هذا الهاتف'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'هاتف المحل'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(
              ctx,
              c.text.trim().isEmpty ? 'هاتف المحل' : c.text.trim(),
            ),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }
}

/// اختيار الشريحة على الهاتف المرسل نفسه.
class _SimPicker extends ConsumerStatefulWidget {
  final SmsSettings settings;
  final ValueChanged<SmsSettings> onSave;
  final String deviceId;
  const _SimPicker({
    required this.settings,
    required this.onSave,
    required this.deviceId,
  });

  @override
  ConsumerState<_SimPicker> createState() => _SimPickerState();
}

class _SimPickerState extends ConsumerState<_SimPicker> {
  Map<int, String> _sims = const {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final sims = await ref.read(smsTransportProvider).sims();
    if (mounted) setState(() => _sims = sims);
  }

  @override
  Widget build(BuildContext context) {
    if (_sims.length < 2) {
      return const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          'يرسل من الشريحة الافتراضية للرسائل في هذا الهاتف.',
          style: TextStyle(fontSize: 12, color: Colors.black54),
        ),
      );
    }
    final value = _sims.containsKey(widget.settings.senderSimId)
        ? widget.settings.senderSimId
        : -1;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DropdownButtonFormField<int>(
        key: const Key('sms-sim'),
        initialValue: value,
        decoration: const InputDecoration(
          labelText: 'الشريحة التي ترسل',
          border: OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          const DropdownMenuItem(value: -1, child: Text('الافتراضية للرسائل')),
          for (final e in _sims.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value)),
        ],
        onChanged: (v) =>
            widget.onSave(widget.settings.copyWith(senderSimId: v ?? -1)),
      ),
    );
  }
}

// ── نص كل نوع ─────────────────────────────────────────────────

class _TemplateTile extends StatefulWidget {
  final SmsType type;
  final SmsSettings settings;
  final ValueChanged<SmsSettings> onSave;
  const _TemplateTile({
    super.key,
    required this.type,
    required this.settings,
    required this.onSave,
  });

  @override
  State<_TemplateTile> createState() => _TemplateTileState();
}

class _TemplateTileState extends State<_TemplateTile> {
  late final _text = TextEditingController(
    text: widget.settings.templateFor(widget.type),
  );

  @override
  void didUpdateWidget(_TemplateTile old) {
    super.didUpdateWidget(old);
    final saved = widget.settings.templateFor(widget.type);
    if (saved != old.settings.templateFor(widget.type) && saved != _text.text) {
      _text.text = saved;
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _dirty => _text.text != widget.settings.templateFor(widget.type);

  void _saveText(String text) {
    final templates = Map<String, String>.from(widget.settings.templates);
    templates[widget.type.id] = text.trim() == widget.type.defaultTemplate
        ? ''
        : text.trim();
    widget.onSave(widget.settings.copyWith(templates: templates));
  }

  void _insert(String variable) {
    final sel = _text.selection;
    final t = _text.text;
    final at = sel.isValid ? sel.start : t.length;
    final end = sel.isValid ? sel.end : t.length;
    _text.value = TextEditingValue(
      text: t.replaceRange(at, end, variable),
      selection: TextSelection.collapsed(offset: at + variable.length),
    );
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final on = widget.settings.typeOn(type);
    final preview = previewSms(
      widget.settings.copyWith(
        templates: {...widget.settings.templates, type.id: _text.text},
      ),
      type,
    );
    final parts = smsParts(preview);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        leading: Switch(
          key: Key('sms-type-switch-${type.id}'),
          value: on,
          activeThumbColor: _goldDark,
          onChanged: (v) {
            final m = Map<String, bool>.from(widget.settings.typeEnabled);
            m[type.id] = v;
            widget.onSave(widget.settings.copyWith(typeEnabled: m));
          },
        ),
        title: Text(
          type.label,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: on ? null : Colors.grey,
          ),
        ),
        subtitle: Text(type.description, style: const TextStyle(fontSize: 11)),
        childrenPadding: const EdgeInsets.only(bottom: 12),
        children: [
          TextField(
            key: Key('sms-template-${type.id}'),
            controller: _text,
            minLines: 2,
            maxLines: 5,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'نص الرسالة',
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final v in type.variables)
                ActionChip(
                  label: Text(v, style: const TextStyle(fontSize: 12)),
                  onPressed: () => _insert(v),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFF3EEF2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'معاينة (بأسماء ومبالغ تجريبية):',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
                const SizedBox(height: 4),
                Text(preview, key: Key('sms-preview-${type.id}')),
                const SizedBox(height: 4),
                Text(
                  '${preview.runes.length} حرف • '
                  '${parts == 1 ? 'رسالة واحدة' : '$parts رسائل (تُحسب على الرصيد $parts)'}',
                  style: TextStyle(
                    fontSize: 11,
                    color: parts > 2 ? Colors.red : Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  _text.text = type.defaultTemplate;
                  setState(() {});
                },
                child: const Text('النص الأصلي'),
              ),
              const Spacer(),
              ElevatedButton(
                key: Key('sms-save-${type.id}'),
                onPressed: _dirty ? () => _saveText(_text.text) : null,
                child: const Text('حفظ النص'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── القواعد والحدود ───────────────────────────────────────────

class _RulesCard extends StatefulWidget {
  final SmsSettings settings;
  final ValueChanged<SmsSettings> onSave;
  const _RulesCard({required this.settings, required this.onSave});

  @override
  State<_RulesCard> createState() => _RulesCardState();
}

class _RulesCardState extends State<_RulesCard> {
  late final _shop = TextEditingController(text: widget.settings.shopName);

  @override
  void dispose() {
    _shop.dispose();
    super.dispose();
  }

  Widget _pick(
    String label,
    int value,
    List<int> options,
    ValueChanged<int> onChanged, {
    String Function(int)? text,
  }) {
    final list = {...options, value}.toList()..sort();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<int>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
        items: [
          for (final o in list)
            DropdownMenuItem(value: o, child: Text(text?.call(o) ?? '$o')),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final save = widget.onSave;
    String hour(int h) => '${h.toString().padLeft(2, '0')}:00';
    return _Section(
      icon: Icons.rule,
      title: 'القواعد والحماية',
      subtitle: 'متى يُذكَّر صاحب الدين، وحدود تمنع خروج رسائل كثيرة بالخطأ.',
      children: [
        TextField(
          controller: _shop,
          decoration: InputDecoration(
            labelText: 'اسم المحل في الرسائل {المحل}',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: IconButton(
              icon: const Icon(Icons.check),
              onPressed: () => save(s.copyWith(shopName: _shop.text.trim())),
            ),
          ),
          onSubmitted: (v) => save(s.copyWith(shopName: v.trim())),
        ),
        const SizedBox(height: 14),
        const Text(
          'تذكير الدين المتأخّر',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        _pick('أول تذكير بعد (أيام بلا دفعة)', s.overdueAfterDays, [
          7,
          15,
          30,
          45,
          60,
          90,
        ], (v) => save(s.copyWith(overdueAfterDays: v))),
        _pick('ثم يُعاد كل (أيام)', s.overdueRepeatDays, [
          3,
          7,
          10,
          15,
          30,
        ], (v) => save(s.copyWith(overdueRepeatDays: v))),
        _pick('أقصى عدد تذكيرات قبل أن يدفع', s.overdueMaxReminders, [
          1,
          2,
          3,
          4,
          5,
        ], (v) => save(s.copyWith(overdueMaxReminders: v))),
        Row(
          children: [
            Expanded(
              child: _pick(
                'التذكيرات من الساعة',
                s.sendFromHour,
                List.generate(24, (i) => i),
                (v) => save(s.copyWith(sendFromHour: v)),
                text: hour,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _pick(
                'إلى الساعة',
                s.sendToHour,
                List.generate(24, (i) => i + 1),
                (v) => save(s.copyWith(sendToHour: v)),
                text: hour,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text('الحماية', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        _pick('أقصى عدد رسائل في اليوم', s.dailyLimit, [
          20,
          50,
          100,
          200,
          300,
          500,
        ], (v) => save(s.copyWith(dailyLimit: v))),
        _pick('أقصى عدد رسائل لنفس الرقم في اليوم', s.perPhoneDailyLimit, [
          1,
          2,
          3,
          5,
        ], (v) => save(s.copyWith(perPhoneDailyLimit: v))),
        const Text(
          'كل حدث يُنتج رسالة واحدة فقط (دفعة، عربون، سحب…) حتى لو ضُغط مرتين. '
          'والرسالة التي انقطع الهاتف وهو يرسلها لا تُعاد تلقائياً أبداً؛ '
          'تجدها في السجلّ وتعيدها بنفسك إن أردت.',
          style: TextStyle(fontSize: 11, color: Colors.grey),
        ),
      ],
    );
  }
}

// ── رسالة تجربة ───────────────────────────────────────────────

class _TestCard extends ConsumerStatefulWidget {
  final SmsSettings settings;
  const _TestCard({required this.settings});

  @override
  ConsumerState<_TestCard> createState() => _TestCardState();
}

class _TestCardState extends ConsumerState<_TestCard> {
  final _phone = TextEditingController();

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    final error = await ref.read(smsEventsProvider).test(_phone.text);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          error ??
              'وُضعت رسالة التجربة في الطابور — تخرج من الهاتف المرسل خلال لحظات',
        ),
        backgroundColor: error == null ? null : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _Section(
      icon: Icons.science_outlined,
      title: 'رسالة تجربة',
      subtitle: 'اكتب رقمك وأرسل رسالة واحدة للتأكّد أن الهاتف يرسل فعلاً.',
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('sms-test-phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  hintText: '0550123456',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              key: const Key('sms-test-send'),
              onPressed: _send,
              icon: const Icon(Icons.send, size: 16),
              label: const Text('أرسل'),
            ),
          ],
        ),
      ],
    );
  }
}

// ── السجلّ ────────────────────────────────────────────────────

class _LogCard extends ConsumerWidget {
  const _LogCard();

  static IconData _icon(String status) => switch (status) {
    SmsStatus.sent => Icons.check_circle,
    SmsStatus.failed => Icons.error,
    SmsStatus.sending => Icons.help,
    SmsStatus.pending => Icons.schedule,
    _ => Icons.remove_circle_outline,
  };

  static Color _color(String status) => switch (status) {
    SmsStatus.sent => Colors.green,
    SmsStatus.failed => Colors.red,
    SmsStatus.sending => Colors.orange,
    SmsStatus.pending => _accent,
    _ => Colors.grey,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(smsOutboxProvider).value ?? const <SmsMessage>[];
    final fmt = DateFormat('dd/MM HH:mm');
    return _Section(
      icon: Icons.history,
      title: 'سجلّ الرسائل',
      subtitle: 'آخر 100 رسالة: ما أُرسل وما فشل وما ينتظر.',
      children: [
        if (list.isEmpty)
          const Text(
            'لا رسائل بعد.',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        for (final m in list)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              key: Key('sms-log-${m.id}'),
              tilePadding: EdgeInsets.zero,
              leading: Icon(_icon(m.status), color: _color(m.status)),
              title: Text(
                '${m.customerName.isEmpty ? m.phone : m.customerName} • ${m.type.label}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
              subtitle: Text(
                '${SmsStatus.label(m.status)} • ${fmt.format((m.sentAt ?? m.createdAt).toLocal())}',
                style: const TextStyle(fontSize: 11),
              ),
              childrenPadding: const EdgeInsets.only(bottom: 8),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(m.phone, textDirection: TextDirection.ltr),
                const SizedBox(height: 4),
                Text(m.text),
                if (m.error.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    m.error,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ],
                Row(
                  children: [
                    if (m.status == SmsStatus.pending)
                      TextButton(
                        onPressed: () =>
                            ref.read(smsRepositoryProvider).cancel(m.id),
                        child: const Text('إلغاء'),
                      ),
                    if (m.status == SmsStatus.failed ||
                        m.status == SmsStatus.sending ||
                        m.status == SmsStatus.skipped)
                      TextButton(
                        onPressed: () => _retry(context, ref, m),
                        child: const Text('إعادة الإرسال'),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _retry(BuildContext context, WidgetRef ref, SmsMessage m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إعادة الإرسال؟'),
        content: Text(
          m.status == SmsStatus.sending
              ? 'انقطع الهاتف وهو يرسل هذه الرسالة، فقد تكون وصلت فعلاً. '
                    'إعادتها قد توصلها مرتين إلى ${m.phone}.'
              : 'ستُرسل الرسالة مرة أخرى إلى ${m.phone}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('رجوع'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('أعد الإرسال'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(smsRepositoryProvider).retry(m.id, DateTime.now());
    }
  }
}
