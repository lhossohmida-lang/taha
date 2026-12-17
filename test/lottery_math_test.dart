import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/lottery/domain/lottery_math.dart';

LotteryEntry entry(String name, {String method = 'نقدًا'}) => LotteryEntry(
      id: name,
      name: name,
      method: method,
      total: 1000,
      at: DateTime(2026, 12, 17),
    );

void main() {
  group('nameKey', () {
    test('يوحّد الهمزات والمسافات وحالة الحروف', () {
      expect(nameKey('  أمينة   بن صالح '), nameKey('امينة بن صالح'));
      expect(nameKey('AMINA'), nameKey('amina'));
      expect(nameKey('إيمان'), nameKey('ايمان'));
    });

    test('لا يدمج اسمين مختلفين', () {
      expect(nameKey('سارة'), isNot(nameKey('سارا')));
      expect(nameKey('فاطمة'), isNot(nameKey('فاطمه')));
    });
  });

  group('groupTickets', () {
    test('يعدّ مشاركات كل اسم، الأكثر أولاً ثم حسب الظهور', () {
      final rows = groupTickets([
        entry('سارة'),
        entry('أمينة'),
        entry('امينة'),
        entry('ليلى'),
        entry('أمينة'),
        entry('سارة'),
      ]);
      expect(rows.map((r) => r.name), ['أمينة', 'سارة', 'ليلى']);
      expect(rows.map((r) => r.tickets), [3, 2, 1]);
    });

    test('يتجاهل الأسماء الفارغة', () {
      expect(groupTickets([entry('  '), entry('')]), isEmpty);
    });
  });

  group('drawWinner', () {
    test('بلا مشاركات: لا فائز', () {
      expect(drawWinner(const [], Random(1)), isNull);
      expect(drawWinner([entry(' ')], Random(1)), isNull);
    });

    test('مشارك واحد هو الفائز', () {
      final w = drawWinner([entry('سارة')], Random(1))!;
      expect(w.name, 'سارة');
      expect(w.tickets, 1);
      expect(w.totalTickets, 1);
      expect(w.participants, 1);
    });

    test('الفائز دائماً من المشاركين، ومعه عدد حظوظه', () {
      final entries = [entry('أ'), entry('ب'), entry('ب'), entry('ج')];
      final random = Random(7);
      for (var i = 0; i < 200; i++) {
        final w = drawWinner(entries, random)!;
        expect(['أ', 'ب', 'ج'], contains(w.name));
        expect(w.tickets, w.name == 'ب' ? 2 : 1);
        expect(w.totalTickets, 4);
        expect(w.participants, 3);
      }
    });

    test('كل مشاركة لها الحظ نفسه: من له حظّان يفوز ضعف مرات من له حظّ', () {
      final entries = [entry('أ'), entry('ب'), entry('ب'), entry('ج')];
      final random = Random(2026);
      final wins = {'أ': 0, 'ب': 0, 'ج': 0};
      const rounds = 20000;
      for (var i = 0; i < rounds; i++) {
        final name = drawWinner(entries, random)!.name;
        wins[name] = wins[name]! + 1;
      }
      // المتوقّع: أ 25% ، ب 50% ، ج 25% — هامش 3% لعيّنة 20000.
      expect(wins['أ']! / rounds, closeTo(0.25, 0.03));
      expect(wins['ب']! / rounds, closeTo(0.50, 0.03));
      expect(wins['ج']! / rounds, closeTo(0.25, 0.03));
    });

    test('Random.secure يعمل ويعطي فائزاً صالحاً', () {
      final w = drawWinner([entry('أ'), entry('ب')], Random.secure())!;
      expect(['أ', 'ب'], contains(w.name));
    });
  });

  group('LotterySession', () {
    test('وثيقة غائبة = قرعة مغلقة بلا نتيجة', () {
      final s = LotterySession.fromMap(null);
      expect(s.active, isFalse);
      expect(s.hasResult, isFalse);
      expect(s.entries, isEmpty);
    });

    test('تُقرأ وثيقة مفعّلة بمشاركاتها', () {
      final s = LotterySession.fromMap({
        'active': true,
        'startedAt': '2026-12-17T10:00:00.000',
        'entries': [entry('سارة').toMap(), entry('ليلى').toMap()],
        'winner': null,
      });
      expect(s.active, isTrue);
      expect(s.entries.map((e) => e.name), ['سارة', 'ليلى']);
      expect(s.hasResult, isFalse);
    });

    test('بعد الإغلاق تبقى النتيجة', () {
      final w = drawWinner([entry('سارة')], Random(1))!;
      final s = LotterySession.fromMap({
        'active': false,
        'entries': [entry('سارة').toMap()],
        'winner': w.toMap(),
      });
      expect(s.hasResult, isTrue);
      expect(s.winner!.name, 'سارة');
    });

    test('مشاركات تالفة لا تُسقط القراءة', () {
      final s = LotterySession.fromMap({
        'active': true,
        'entries': ['x', 5, {'name': 'ليلى'}],
      });
      expect(s.entries.single.name, 'ليلى');
    });
  });
}
