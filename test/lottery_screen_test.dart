import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/lottery/data/lottery_repository.dart';
import 'package:taha_boutique/features/lottery/domain/lottery_math.dart';
import 'package:taha_boutique/features/lottery/presentation/screens/lottery_screen.dart';
import 'package:taha_boutique/features/sms/data/sms_events.dart';

LotteryEntry e(String name, {String phone = ''}) => LotteryEntry(
  id: name,
  name: name,
  method: 'نقدًا',
  total: 1000,
  at: DateTime(2026, 12, 20),
  phone: phone,
);

class FakeRepo implements LotteryRepository {
  FakeRepo(this.session);
  LotterySession session;
  final _changes = StreamController<LotterySession>.broadcast();
  final actives = <bool>[];
  int resets = 0;
  final draws = <(int, bool)>[];
  Object? drawError;

  @override
  String get storeId => 'shop';

  @override
  Stream<LotterySession> watch() async* {
    yield session;
    yield* _changes.stream;
  }

  void _emit(LotterySession s) {
    session = s;
    _changes.add(s);
  }

  @override
  Future<void> setActive(bool active) async {
    actives.add(active);
    _emit(
      LotterySession(
        active: active,
        entries: session.entries,
        draws: session.draws,
      ),
    );
  }

  @override
  Future<void> reset() async {
    resets++;
    _emit(LotterySession(active: session.active));
  }

  @override
  Future<void> addEntry({
    required String name,
    required String method,
    required double total,
    String phone = '',
  }) async {}

  @override
  Future<LotteryDraw> drawWinners(
    int count, {
    bool excludePrevious = true,
    Random? random,
  }) async {
    draws.add((count, excludePrevious));
    if (drawError != null) throw drawError!;
    final winners = pickWinners(
      session.entries,
      count,
      Random(5),
      exclude: excludePrevious ? session.previousWinners : const [],
    );
    final record = LotteryDrawRecord(
      id: 'd${draws.length}',
      at: DateTime(2026, 12, 20),
      winners: winners,
    );
    _emit(
      LotterySession(
        active: session.active,
        entries: session.entries,
        draws: [...session.draws, record],
      ),
    );
    return LotteryDraw(winners, session.entries, id: record.id);
  }
}

class FakeSms implements SmsEvents {
  final calls = <(String, List<String>)>[];
  @override
  Future<int> lotteryWinners(String drawId, List<LotteryWinner> winners) async {
    calls.add((drawId, winners.map((w) => w.name).toList()));
    return winners.length;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final overflows = <String>[];

Future<void> open(
  WidgetTester tester,
  FakeRepo repo,
  FakeSms sms, {
  Size size = const Size(1300, 900),
}) async {
  final original = FlutterError.onError;
  overflows.clear();
  FlutterError.onError = (d) {
    if (d.exceptionAsString().contains('overflowed')) {
      overflows.add(d.exceptionAsString());
      return;
    }
    original?.call(d);
  };
  addTearDown(() => FlutterError.onError = original);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        lotteryRepositoryProvider.overrideWithValue(repo),
        smsEventsProvider.overrideWithValue(sms),
      ],
      child: const MaterialApp(
        home: LotteryScreen(pauseBetween: Duration(milliseconds: 300)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  final participants = [
    e('سارة', phone: '0550000001'),
    e('ليلى'),
    e('سارة'),
    e('أمينة', phone: '0660000002'),
  ];

  testWidgets('الزبائن المسجّلون يظهرون بعدد مشاركاتهم وعلامة الرقم', (
    tester,
  ) async {
    await open(
      tester,
      FakeRepo(LotterySession(active: true, entries: participants)),
      FakeSms(),
    );

    expect(find.text('الزبائن المسجّلون (3)'), findsOneWidget);
    expect(find.text('4 مشاركة'), findsOneWidget);
    expect(find.text('2 مشاركات'), findsOneWidget);
    expect(find.byIcon(Icons.phone), findsNWidgets(2));
    expect(find.byIcon(Icons.phone_disabled), findsOneWidget);
    // الأرقام نفسها لا تظهر في القائمة.
    expect(find.text('0550000001'), findsNothing);
  });

  testWidgets('زر التشغيل يشغّل الوضع ويوقفه دون مسح المشاركين', (
    tester,
  ) async {
    final repo = FakeRepo(LotterySession(entries: participants));
    await open(tester, repo, FakeSms());

    await tester.tap(find.byKey(const Key('lottery-switch')));
    await tester.pump();
    await tester.pump();
    expect(repo.actives, [true]);
    expect(find.textContaining('وضع القرعة مشغّل'), findsOneWidget);

    await tester.tap(find.byKey(const Key('lottery-switch')));
    await tester.pump();
    await tester.pump();
    expect(repo.actives, [true, false]);
    expect(repo.session.entries, hasLength(4));
  });

  testWidgets('السحب: اختيار العدد، 7 ثوانٍ لكل فائز، بطاقة تنقلب للرقم', (
    tester,
  ) async {
    final repo = FakeRepo(LotterySession(active: true, entries: participants));
    final sms = FakeSms();
    await open(tester, repo, sms);

    await tester.tap(find.byKey(const Key('lottery-draw')));
    await tester.pumpAndSettle();
    expect(find.text('كم فائز؟'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lottery-count-plus')));
    await tester.pump();
    expect(find.text('2'), findsWidgets);
    await tester.tap(find.byKey(const Key('lottery-start-draw')));
    await tester.pump();
    await tester.pump();

    expect(repo.draws.single.$1, 2);
    // العجلة تدور: لا بطاقة قبل انتهاء 7 ثوانٍ.
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(const Key('winner-card-0')), findsNothing);
    expect(find.byKey(const Key('lottery-skip-spin')), findsOneWidget);

    await tester.pump(const Duration(seconds: 1, milliseconds: 100));
    expect(find.byKey(const Key('winner-card-0')), findsOneWidget);
    expect(find.byKey(const Key('winner-card-1')), findsNothing);

    // الفائز الثاني بعد استراحة ودوران جديد.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 7, milliseconds: 100));
    expect(find.byKey(const Key('winner-card-1')), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lottery-draw')), findsOneWidget);

    final winners = repo.session.lastDraw!.winners;
    expect(sms.calls.single.$2, winners.map((w) => w.name).toList());

    // البطاقة تُظهر الاسم فقط؛ الضغط يقلبها للرقم.
    final first = winners.first;
    expect(
      find.descendant(
        of: find.byKey(const Key('winner-front-0')),
        matching: find.text(first.name),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('winner-card-0')));
    await tester.pumpAndSettle();
    final back = find.byKey(const Key('winner-back-0'));
    expect(back, findsOneWidget);
    expect(
      find.descendant(
        of: back,
        matching: find.text(
          first.phone.isEmpty ? 'لم يُسجَّل رقم' : first.phone,
        ),
      ),
      findsOneWidget,
    );
    // ضغطة ثانية تعيدها.
    await tester.tap(find.byKey(const Key('winner-card-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('winner-front-0')), findsOneWidget);
  });

  testWidgets('«إظهار النتيجة الآن» يوقف العجلة ويُظهر كل الفائزين', (
    tester,
  ) async {
    final repo = FakeRepo(LotterySession(active: true, entries: participants));
    await open(tester, repo, FakeSms());

    await tester.tap(find.byKey(const Key('lottery-draw')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lottery-count-plus')));
    await tester.tap(find.byKey(const Key('lottery-count-plus')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('lottery-start-draw')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('lottery-skip-spin')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('winner-card-2')), findsOneWidget);
    expect(find.byKey(const Key('lottery-draw')), findsOneWidget);
  });

  testWidgets('السحب الثاني يستبعد من فاز من قبل افتراضياً', (tester) async {
    final first = LotteryDrawRecord(
      id: 'x',
      at: DateTime(2026),
      winners: pickWinners([e('سارة')], 1, Random(1)),
    );
    final repo = FakeRepo(
      LotterySession(active: true, entries: participants, draws: [first]),
    );
    await open(tester, repo, FakeSms());

    // الفائز السابق عليه كأس في القائمة، وبطاقته ظاهرة.
    expect(find.byIcon(Icons.emoji_events), findsWidgets);
    expect(find.byKey(const Key('winner-card-0')), findsOneWidget);

    await tester.tap(find.byKey(const Key('lottery-draw')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lottery-exclude')), findsOneWidget);
    expect(find.text('من بين 2 زبون يمكن أن يفوز'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lottery-start-draw')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(repo.draws.single.$2, isTrue);
    expect(repo.session.lastDraw!.winners.single.name, isNot('سارة'));
  });

  testWidgets('فشل السحب بلا إنترنت: رسالة واضحة ولا فائز', (tester) async {
    final repo = FakeRepo(LotterySession(active: true, entries: participants))
      ..drawError = Exception('offline');
    final sms = FakeSms();
    await open(tester, repo, sms);
    await tester.tap(find.byKey(const Key('lottery-draw')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lottery-start-draw')));
    await tester.pumpAndSettle();

    expect(find.textContaining('يحتاج اتصالاً بالإنترنت'), findsOneWidget);
    expect(find.byKey(const Key('winner-card-0')), findsNothing);
    expect(sms.calls, isEmpty);
    expect(find.byKey(const Key('lottery-draw')), findsOneWidget);
  });

  testWidgets('بلا مشاركين: زر السحب معطّل', (tester) async {
    await open(tester, FakeRepo(const LotterySession(active: true)), FakeSms());
    final button = tester.widget<ElevatedButton>(
      find.ancestor(
        of: find.text('سحب'),
        matching: find.byWidgetPredicate((w) => w is ElevatedButton),
      ),
    );
    expect(button.onPressed, isNull);
    expect(find.textContaining('لا مشاركين بعد'), findsOneWidget);
  });

  testWidgets('قرعة جديدة تطلب تأكيداً ثم تمسح', (tester) async {
    final repo = FakeRepo(LotterySession(active: true, entries: participants));
    await open(tester, repo, FakeSms());
    await tester.tap(find.byKey(const Key('lottery-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قرعة جديدة (مسح المشاركين)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('سيُمسح 3 مشارك'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lottery-confirm-reset')));
    await tester.pumpAndSettle();
    expect(repo.resets, 1);
    expect(find.text('الزبائن المسجّلون (0)'), findsOneWidget);
  });

  for (final entry in {
    'هاتف': const Size(375, 760),
    'حاسوب': const Size(1300, 800),
  }.entries) {
    testWidgets('لا فيضان على شاشة ${entry.key}، والعجلة والبطاقات ظاهرة', (
      tester,
    ) async {
      final many = [
        for (var i = 0; i < 25; i++)
          e(
            'زبونة رقم $i بنت فلان',
            phone: i.isEven ? '05500000${i.toString().padLeft(2, '0')}' : '',
          ),
      ];
      final draw = LotteryDrawRecord(
        id: 'x',
        at: DateTime(2026),
        winners: pickWinners(many, 4, Random(2)),
      );
      await open(
        tester,
        FakeRepo(LotterySession(active: true, entries: many, draws: [draw])),
        FakeSms(),
        size: entry.value,
      );
      expect(find.byKey(const Key('lottery-wheel')), findsOneWidget);
      expect(find.byKey(const Key('winner-card-3')), findsOneWidget);
      expect(overflows, isEmpty);
    });
  }
}
