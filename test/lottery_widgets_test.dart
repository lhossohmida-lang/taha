import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/features/lottery/data/lottery_repository.dart';
import 'package:taha_boutique/features/lottery/domain/lottery_math.dart';
import 'package:taha_boutique/features/lottery/presentation/screens/lottery_screen.dart';
import 'package:taha_boutique/features/lottery/presentation/widgets/lottery_widgets.dart';

LotteryEntry entry(String name) => LotteryEntry(
      id: name,
      name: name,
      method: 'نقدًا',
      total: 1000,
      at: DateTime(2026, 12, 17),
    );

class FakeRepo implements LotteryRepository {
  final actives = <bool>[];

  @override
  String get storeId => 'shop';

  @override
  Stream<LotterySession> watch() => const Stream.empty();

  @override
  Future<void> setActive(bool active) async => actives.add(active);

  @override
  Future<void> reset() async {}

  @override
  Future<void> addEntry({
    required String name,
    required String method,
    required double total,
    String phone = '',
  }) async {}

  @override
  Future<LotteryDraw> drawWinners(int count,
          {bool excludePrevious = true, Random? random}) async =>
      throw UnimplementedError();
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

  testWidgets('زر القرعة اختصار: يفتح قسم القرعة', (tester) async {
    await tester.pumpWidget(host(LotterySession.idle, FakeRepo(), const LotteryButton()));
    await tester.pump();

    expect(find.byKey(const Key('lottery-banner')), findsNothing);
    await tester.tap(find.byKey(const Key('lottery-button')));
    await tester.pumpAndSettle();

    expect(find.byType(LotteryScreen), findsOneWidget);
    expect(find.byKey(const Key('lottery-switch')), findsOneWidget);
  });

  testWidgets('الوضع مفعّل: شريط بعدد المشاركات وشارة على الزر', (tester) async {
    await tester.pumpWidget(host(active, FakeRepo(), const LotteryButton()));
    await tester.pump();

    expect(find.byKey(const Key('lottery-banner')), findsOneWidget);
    expect(find.text('3 مشاركة • 2 زبون'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('lottery-count')), matching: find.text('3')), findsOneWidget);
  });

  testWidgets('الضغط على الشريط يفتح قسم القرعة', (tester) async {
    await tester.pumpWidget(host(active, FakeRepo(), const LotteryButton()));
    await tester.pump();
    await tester.tap(find.byKey(const Key('lottery-banner')));
    await tester.pumpAndSettle();
    expect(find.byType(LotteryScreen), findsOneWidget);
    expect(find.text('الزبائن المسجّلون (2)'), findsOneWidget);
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
      await tester.enterText(find.byKey(const Key('lottery-phone-field')), '0550123456');
      await tester.tap(find.byKey(const Key('lottery-submit')));
      await tester.pumpAndSettle();
      expect(result!.name, 'أمينة');
      expect(result!.joins, isTrue);
    });

    testWidgets('Enter ينتقل من الاسم إلى الرقم ثم يسجّل', (tester) async {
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
      await tester.testTextInput.receiveAction(TextInputAction.next);
      await tester.pumpAndSettle();
      expect(result, isNull);
      await tester.enterText(find.byKey(const Key('lottery-phone-field')), '0661223344');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(result!.name, 'ليلى');
    });

    testWidgets('رقم بلا اسم لا يُغلق البطاقة ولا يسجّل', (tester) async {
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
      await tester.enterText(find.byKey(const Key('lottery-phone-field')), '0550123456');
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
              participants: const [
                LotteryRow('سارة', 1),
                LotteryRow('ليلى', 2, '0661223344'),
              ],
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
      // رقمها المسجّل من قبل يُملأ معها.
      expect(result!.phone, '0661223344');
    });

    testWidgets('الرقم يُوحَّد، والرقم الخاطئ لا يمرّ', (tester) async {
      LotteryNameChoice? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showLotteryNameCard(
              context,
              method: 'كريدي',
              initialName: 'ليلى',
            ),
            child: const Text('open'),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // الاسم مكتوب مسبقاً (جاء من بطاقة الزبون).
      expect(find.text('ليلى'), findsWidgets);

      await tester.enterText(find.byKey(const Key('lottery-phone-field')), '12345');
      await tester.tap(find.byKey(const Key('lottery-submit')));
      await tester.pump();
      expect(result, isNull);
      expect(find.textContaining('رقم غير صحيح'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('lottery-phone-field')), '+213 661 22 33 44');
      await tester.tap(find.byKey(const Key('lottery-submit')));
      await tester.pumpAndSettle();
      expect(result!.name, 'ليلى');
      expect(result!.phone, '0661223344');
    });
  });
}
