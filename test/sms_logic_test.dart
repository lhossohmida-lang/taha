import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/sms/domain/sms_logic.dart';
import 'package:taha_boutique/features/sms/domain/sms_models.dart';

void main() {
  group('normalizePhone', () {
    test('يقبل الصيغ الجزائرية الشائعة', () {
      expect(normalizePhone('0550123456'), '0550123456');
      expect(normalizePhone('0661 22 33 44'), '0661223344');
      expect(normalizePhone('+213 771-22-33-44'), '0771223344');
      expect(normalizePhone('00213550123456'), '0550123456');
      expect(normalizePhone('213550123456'), '0550123456');
      expect(normalizePhone('550123456'), '0550123456');
      expect(normalizePhone('٠٥٥٠١٢٣٤٥٦'), '0550123456');
    });

    test('يرفض ما ليس رقماً جوالاً', () {
      expect(normalizePhone(''), isNull);
      expect(normalizePhone('12345'), isNull);
      expect(normalizePhone('021123456'), isNull); // ثابت
      expect(normalizePhone('05501234567'), isNull);
      expect(normalizePhone('abc'), isNull);
    });
  });

  test('القالب يُملأ والمبالغ بلا كسور زائدة', () {
    const s = SmsSettings(shopName: 'محل طه');
    final text = buildSmsText(
      s,
      SmsType.debtPayment,
      name: 'أمينة',
      amount: 2000,
      remaining: 3500.5,
    );
    expect(text, contains('أمينة'));
    expect(text, contains('2000 دج'));
    expect(text, contains('3500.50 دج'));
    expect(text, contains('محل طه'));
    expect(text, isNot(contains('{')));
  });

  test('قالب معدّل يُستعمل، وفارغ يرجع للأصلي', () {
    final s = const SmsSettings().copyWith(
      templates: {'lotteryWinner': 'مبروك {الاسم}', 'deposit': '   '},
    );
    expect(buildSmsText(s, SmsType.lotteryWinner, name: 'هدى'), 'مبروك هدى');
    expect(s.templateFor(SmsType.deposit), SmsType.deposit.defaultTemplate);
  });

  test('عدد أجزاء الرسالة: 70 حرفاً عربياً، 160 لاتينياً', () {
    expect(smsParts(''), 0);
    expect(smsParts('a' * 160), 1);
    expect(smsParts('a' * 161), 2);
    expect(smsParts('ب' * 70), 1);
    expect(smsParts('ب' * 71), 2);
    expect(smsParts('ب' * 134), 2);
    expect(smsParts('ب' * 135), 3);
  });

  test('ساعات الإرسال، ومنها الممتدّة بعد منتصف الليل', () {
    const s = SmsSettings(sendFromHour: 9, sendToHour: 20);
    expect(withinSendingHours(DateTime(2026, 1, 1, 9), s), isTrue);
    expect(withinSendingHours(DateTime(2026, 1, 1, 19, 59), s), isTrue);
    expect(withinSendingHours(DateTime(2026, 1, 1, 20), s), isFalse);
    expect(withinSendingHours(DateTime(2026, 1, 1, 3), s), isFalse);
    const night = SmsSettings(sendFromHour: 22, sendToHour: 2);
    expect(withinSendingHours(DateTime(2026, 1, 1, 23), night), isTrue);
    expect(withinSendingHours(DateTime(2026, 1, 1, 1), night), isTrue);
    expect(withinSendingHours(DateTime(2026, 1, 1, 12), night), isFalse);
  });

  group('تذكير الدين المتأخّر', () {
    const s = SmsSettings(overdueAfterDays: 30, overdueRepeatDays: 7);
    final last = DateTime(2026, 1, 1);

    int? at(int days, {double remaining = 5000}) => overduePeriod(
      remaining: remaining,
      lastActivity: last,
      now: last.add(Duration(days: days)),
      settings: s,
    );

    test('لا تذكير قبل المدة، ثم واحد لكل فترة', () {
      expect(at(29), isNull);
      expect(at(30), 0);
      expect(at(36), 0);
      expect(at(37), 1);
      expect(at(44), 2);
    });

    test('دين مسدَّد لا يُذكَّر به', () {
      expect(at(100, remaining: 0), isNull);
      expect(at(100, remaining: 0.4), isNull);
    });

    test('المعرّف يتغيّر مع الفترة ومع كل دفعة جديدة', () {
      final a = overdueMessageId('acc', last, 0);
      expect(overdueMessageId('acc', last, 0), a);
      expect(overdueMessageId('acc', last, 1), isNot(a));
      expect(
        overdueMessageId('acc', last.add(const Duration(days: 1)), 0),
        isNot(a),
      );
      expect(
        overdueGroup('acc', last),
        isNot(overdueGroup('acc', DateTime(2026, 2, 1))),
      );
    });
  });

  group('SmsSettings', () {
    test('الافتراضي: مطفأ، وعند التشغيل كل رسائل الدفع مشغّلة', () {
      const s = SmsSettings();
      expect(s.enabled, isFalse);
      expect(s.isOn(SmsType.debtPayment), isFalse);
      final on = s.copyWith(enabled: true);
      expect(on.isOn(SmsType.debtPayment), isTrue);
      expect(on.isOn(SmsType.creditSale), isTrue);
      expect(on.isOn(SmsType.deposit), isTrue);
      expect(on.isOn(SmsType.reservationPayment), isTrue);
      expect(on.isOn(SmsType.reservationCompleted), isTrue);
      final off = on.copyWith(typeEnabled: {'creditSale': false});
      expect(off.isOn(SmsType.creditSale), isFalse);
    });

    test('قراءة وثيقة تالفة لا تُسقط شيئاً والقيم تبقى في حدودها', () {
      final s = SmsSettings.fromMap({
        'enabled': 'yes',
        'dailyLimit': -5,
        'overdueRepeatDays': 0,
        'templates': {'deposit': 5, 'debtPayment': 'نص'},
        'typeEnabled': {'deposit': false, 'x': 'y'},
        'shopName': '  ',
      });
      expect(s.enabled, isFalse);
      expect(s.dailyLimit, 1);
      expect(s.overdueRepeatDays, 1);
      expect(s.templates, {'debtPayment': 'نص'});
      expect(s.typeEnabled, {'deposit': false});
      expect(s.shopName, 'محل طه');
    });

    test('الحفظ ثم القراءة يعطي الإعدادات نفسها', () {
      final s = const SmsSettings().copyWith(
        enabled: true,
        senderDeviceId: 'dev',
        senderSimId: 3,
        templates: {'deposit': 'x'},
        typeEnabled: {'creditSale': true},
        overdueAfterDays: 45,
      );
      final back = SmsSettings.fromMap(s.toMap());
      expect(back.toMap(), s.toMap());
    });
  });

  test('الرسالة تُحفظ وتُقرأ', () {
    final m = SmsMessage(
      id: 'deposit_r1',
      type: SmsType.deposit,
      phone: '0550123456',
      text: 'نص',
      customerName: 'هدى',
      createdAt: DateTime(2026, 12, 20, 10),
      group: 'g',
    );
    final back = SmsMessage.fromMap(m.id, m.toMap());
    expect(back.type, SmsType.deposit);
    expect(back.status, SmsStatus.pending);
    expect(back.group, 'g');
    expect(back.createdAt, m.createdAt);
  });
}
