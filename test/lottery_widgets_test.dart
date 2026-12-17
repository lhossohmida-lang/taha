import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/lottery/data/lottery_repository.dart';
import 'package:taha_boutique/features/lottery/domain/lottery_math.dart';
import 'package:taha_boutique/features/lottery/presentation/widgets/lottery_widgets.dart';

LotteryEntry entry(String name) => LotteryEntry(
      id: name,
      name: name,
      method: 'نقدًا',
      total: 1000,
      at: DateTime(2026, 12, 17),
    );

class FakeRepo implements LotteryRepository {
  int starts = 0;
  int draws = 0;
  Object? drawError;
  LotteryDraw? result;

  @override
  String get storeId => 'shop';

  @override
  Stream<LotterySession> watch() => const Stream.empty();

  @override
  Future<void> start() async => starts++;

  @override
  Future<void> addEntry({
    required String name,
    required String method,
    required double total,
  }) async {}

  @override
  Future<LotteryDraw> draw({Random? random}) async {
    draws++;
    if (drawError != null) throw drawError!;
    return result!;
  }
}

Widget host(LotterySession session, FakeRepo repo, Widget child) {
  return ProviderScope(
    overrides: [
      lotteryProvider.overrideWith((ref) => Stream.value(session)),
      lotteryRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      home: Scaffold(
        appBar: AppBar(actions: [child]),
        body: const LotteryBanner(),
      ),
    ),
  );
}

void main() {
  final active = LotterySession(
    active: true,
    entries: [entry('سارة'), entry('ليلى'), entry('سارة')],
  );

  testWidgets('زر القرعة والوضع مغلق: يفعّل ويُعلم البائع', (tester) async {
    final repo = FakeRepo();
    await tester.pumpWidget(host(LotterySession.idle, repo, const LotteryButton()));
    await tester.pump();

    expect(find.byKey(const Key('lottery-banner')), findsNothing);
    await tester.tap(find.byKey(const Key('lottery-button')));
    await tester.pump();

    expect(repo.starts, 1);
    expect(find.textContaining('القرعة مفعّلة'), findsOneWidget);
  });

  testWidgets('الوضع مفعّل: شريط بعدد المشاركات وشارة على الزر', (tester) async {
    await tester.pumpWidget(host(active, FakeRepo(), const LotteryButton()));
    await tester.pump();

    expect(find.byKey(const Key('lottery-banner')), findsOneWidget);
    expect(find.text('3 مشاركة • 2 زبون'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('lottery-count')), matching: find.text('3')), findsOneWidget);
  });

  testWidgets('الضغطة الثانية تطلب تأكيداً ولا تسحب قبله', (tester) async {
    final repo = FakeRepo();
    await tester.pumpWidget(host(active, repo, const LotteryButton()));
    await tester.pump();

    await tester.tap(find.byKey(const Key('lottery-button')));
    await tester.pumpAndSettle();
    expect(find.text('إغلاق القرعة؟'), findsOneWidget);
    expect(repo.draws, 0);

    await tester.tap(find.text('رجوع'));
    await tester.pumpAndSettle();
    expect(repo.draws, 0);
    expect(find.byKey(const Key('lottery-winner')), findsNothing);
  });

  testWidgets('بعد التأكيد يُسحب الفائز وتقف الحركة عليه', (tester) async {
    final repo = FakeRepo()
      ..result = LotteryDraw(
        drawWinner(active.entries, Random(1))!,
        active.entries,
      );
    final winner = repo.result!.winner!.name;
    await tester.pumpWidget(host(active, repo, const LotteryButton()));
    await tester.pump();

    await tester.tap(find.byKey(const Key('lottery-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lottery-confirm-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.draws, 1);
    expect(find.text('جارٍ السحب…'), findsOneWidget);
    expect(find.byKey(const Key('lottery-done')), findsNothing);

    await tester.pump(const Duration(seconds: 12));
    await tester.pump();
    expect(find.text('الفائز في القرعة'), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('lottery-winner'))).data, winner);
    expect(find.byKey(const Key('lottery-done')), findsOneWidget);

    await tester.tap(find.byKey(const Key('lottery-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('lottery-winner')), findsNothing);
  });

  testWidgets('«إظهار الفائز الآن» يوقف الحركة فوراً', (tester) async {
    final repo = FakeRepo()
      ..result = LotteryDraw(
        drawWinner(active.entries, Random(3))!,
        active.entries,
      );
    final winner = repo.result!.winner!.name;
    await tester.pumpWidget(host(active, repo, const LotteryButton()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('lottery-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lottery-confirm-close')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    await tester.tap(find.byKey(const Key('lottery-reveal')));
    await tester.pump();
    expect(tester.widget<Text>(find.byKey(const Key('lottery-winner'))).data, winner);
    expect(find.byKey(const Key('lottery-done')), findsOneWidget);
    // لا مؤقّت معلّق بعد الإظهار
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('فشل السحب (بلا إنترنت): رسالة واضحة والقرعة تبقى مفعّلة', (tester) async {
    final repo = FakeRepo()..drawError = Exception('unavailable');
    await tester.pumpWidget(host(active, repo, const LotteryButton()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('lottery-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('lottery-confirm-close')));
    await tester.pumpAndSettle();

    expect(find.textContaining('تحتاج اتصالاً بالإنترنت'), findsOneWidget);
    expect(find.byKey(const Key('lottery-winner')), findsNothing);
    expect(find.byKey(const Key('lottery-banner')), findsOneWidget);
  });

  testWidgets('إغلاق بلا مشاركين لا يعرض فائزاً', (tester) async {
    final repo = FakeRepo()..result = const LotteryDraw(null, []);
    await tester.pumpWidget(
      host(const LotterySession(active: true), repo, const LotteryButton()),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('lottery-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('بلا فائز'), findsOneWidget);
    await tester.tap(find.byKey(const Key('lottery-confirm-close')));
    await tester.pumpAndSettle();

    expect(find.text('أُغلقت القرعة بلا مشاركين'), findsOneWidget);
    expect(find.byKey(const Key('lottery-winner')), findsNothing);
  });

  testWidgets('ضغطة مطوّلة بعد الإغلاق تعرض آخر نتيجة بلا حركة', (tester) async {
    final done = LotterySession(
      entries: [entry('سارة'), entry('ليلى')],
      winner: LotteryWinner(
        name: 'ليلى',
        tickets: 1,
        totalTickets: 2,
        participants: 2,
        at: DateTime(2026, 12, 17),
      ),
    );
    await tester.pumpWidget(host(done, FakeRepo(), const LotteryButton()));
    await tester.pump();

    await tester.longPress(find.byKey(const Key('lottery-button')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('lottery-winner'))).data, 'ليلى');
    expect(find.text('الفائز في القرعة'), findsOneWidget);
  });

  group('بطاقة اسم الزبون', () {
    testWidgets('الاسم المكتوب يُرجَع عند «تسجيل»', (tester) async {
      LotteryNameChoice? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showLotteryNameCard(context, method: 'نقدًا'),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('lottery-name-field')), '  أمينة  ');
      await tester.tap(find.byKey(const Key('lottery-submit')));
      await tester.pumpAndSettle();
      expect(result!.name, 'أمينة');
      expect(result!.joins, isTrue);
    });

    testWidgets('Enter في الحقل يسجّل الاسم', (tester) async {
      LotteryNameChoice? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showLotteryNameCard(context, method: 'نقدًا'),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('lottery-name-field')), 'ليلى');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(result!.name, 'ليلى');
    });

    testWidgets('اسم فارغ لا يُغلق البطاقة ولا يسجّل', (tester) async {
      LotteryNameChoice? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showLotteryNameCard(context, method: 'نقدًا'),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lottery-submit')));
      await tester.pump();
      expect(find.textContaining('اكتب اسم الزبون'), findsWidgets);
      expect(find.byKey(const Key('lottery-name-field')), findsOneWidget);
      expect(result, isNull);
    });

    testWidgets('«بدون مشاركة» يُتمّ البيع بلا اسم، و«إلغاء» يلغيه', (tester) async {
      LotteryNameChoice? result;
      var closed = false;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showLotteryNameCard(context, method: 'نقدًا');
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lottery-skip')));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(result, isNotNull);
      expect(result!.joins, isFalse);

      closed = false;
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lottery-cancel')));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(result, isNull);
    });

    testWidgets('أسماء القرعة تُقترح وتُملأ بنقرة', (tester) async {
      LotteryNameChoice? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showLotteryNameCard(
              context,
              method: 'نقدًا',
              suggestions: const ['سارة', 'ليلى'],
            ),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(ActionChip, 'سارة'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('lottery-name-field')), 'لي');
      await tester.pump();
      expect(find.widgetWithText(ActionChip, 'سارة'), findsNothing);
      await tester.tap(find.widgetWithText(ActionChip, 'ليلى'));
      await tester.pump();
      await tester.tap(find.byKey(const Key('lottery-submit')));
      await tester.pumpAndSettle();
      expect(result!.name, 'ليلى');
    });
  });
}
