import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/lottery/domain/lottery_math.dart';

LotteryEntry e(String name, {String phone = ''}) => LotteryEntry(
  id: name,
  name: name,
  method: 'نقدًا',
  total: 1,
  at: DateTime(2026, 12, 20),
  phone: phone,
);

void main() {
  group('pickWinners', () {
    final entries = [e('سارة'), e('ليلى'), e('سارة'), e('أمينة'), e('هدى')];

    test('فائزون مختلفون بالعدد المطلوب', () {
      for (var seed = 0; seed < 50; seed++) {
        final w = pickWinners(entries, 3, Random(seed));
        expect(w, hasLength(3));
        expect(w.map((x) => nameKey(x.name)).toSet(), hasLength(3));
      }
    });

    test('أكثر من عدد المشاركين: يرجع كل من يمكن', () {
      final w = pickWinners(entries, 10, Random(1));
      expect(w, hasLength(4));
    });

    test('من فاز من قبل لا يدخل السحب', () {
      for (var seed = 0; seed < 50; seed++) {
        final w = pickWinners(
          entries,
          2,
          Random(seed),
          exclude: ['سارة', 'ليلى'],
        );
        expect(w.map((x) => x.name).toSet(), {'أمينة', 'هدى'});
      }
    });

    test('الفائز يحمل آخر رقم سُجّل لاسمه', () {
      final w = pickWinners(
        [
          e('ليلى', phone: '0550000001'),
          e('ليلى'),
          e('ليلى', phone: '0660000002'),
        ],
        1,
        Random(2),
      );
      expect(w.single.phone, '0660000002');
      expect(w.single.tickets, 3);
    });
  });

  group('العجلة', () {
    final rows = groupTickets([e('سارة'), e('ليلى'), e('سارة'), e('أمينة')]);

    test('الأجزاء تغطي الدائرة، ومن له مشاركتان ضعف المساحة', () {
      final segs = wheelSegments(rows);
      expect(segs.fold<double>(0, (s, x) => s + x.sweep), closeTo(1, 1e-9));
      final sara = segs.firstWhere((s) => s.name == 'سارة');
      final laila = segs.firstWhere((s) => s.name == 'ليلى');
      expect(sara.sweep, closeTo(2 * laila.sweep, 1e-9));
    });

    test('العجلة تقف دائماً على الفائز وتدور دورات كاملة قبله', () {
      final segs = wheelSegments(rows);
      final random = Random(7);
      var rotation = 0.0;
      for (var i = 0; i < 200; i++) {
        final winner = rows[random.nextInt(rows.length)].name;
        final target = wheelTarget(segs, winner, rotation, random);
        expect(target - rotation, greaterThanOrEqualTo(6));
        expect(segmentAtPointer(segs, target)!.name, winner);
        rotation = target;
      }
    });

    test('مشارك واحد: العجلة كلها له', () {
      final segs = wheelSegments(groupTickets([e('هدى')]));
      expect(segs.single.sweep, 1);
      final t = wheelTarget(segs, 'هدى', 0.3, Random(1));
      expect(segmentAtPointer(segs, t)!.name, 'هدى');
    });
  });

  group('LotterySession', () {
    test('فائز النسخة القديمة يُقرأ كسحبة', () {
      final s = LotterySession.fromMap({
        'active': false,
        'winner': {
          'name': 'ليلى',
          'tickets': 1,
          'totalTickets': 2,
          'participants': 2,
        },
      });
      expect(s.draws, hasLength(1));
      expect(s.winner!.name, 'ليلى');
      expect(s.previousWinners, ['ليلى']);
    });

    test('السحبات والأرقام تُحفظ وتُقرأ', () {
      final record = LotteryDrawRecord(
        id: 'd1',
        at: DateTime(2026, 12, 20),
        winners: pickWinners(
          [e('سارة', phone: '0550000001'), e('ليلى')],
          2,
          Random(1),
        ),
      );
      final s = LotterySession.fromMap({
        'active': true,
        'entries': [e('سارة', phone: '0550000001').toMap(), e('ليلى').toMap()],
        'draws': [record.toMap()],
      });
      expect(s.entries.first.phone, '0550000001');
      expect(s.lastDraw!.winners, hasLength(2));
      final sara = s.lastDraw!.winners.firstWhere((w) => w.name == 'سارة');
      expect(sara.phone, '0550000001');
    });
  });
}
