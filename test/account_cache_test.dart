import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taha_boutique/features/auth/data/account_cache.dart';
import 'package:taha_boutique/features/auth/domain/models/user_model.dart';

final _owner = UserModel(
  uid: 'u1',
  email: 'a@b.com',
  name: 'مدير',
  role: 'admin',
  createdAt: DateTime(2026, 1, 1),
);

Stream<AccountSnapshot> _events(List<AccountSnapshot> list) =>
    Stream.fromIterable(list);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('بلا إنترنت: يفتح من المحفوظ دون انتظار الخادم', () async {
    await AccountCache.save(_owner);
    final never = StreamController<AccountSnapshot>();
    String? storeAsked;

    final first = await accountStream('u1', (cached) {
      storeAsked = cached?.storeId;
      return never.stream;
    }).first.timeout(const Duration(seconds: 1));

    expect(first?.name, 'مدير');
    expect(first?.isAdmin, isTrue);
    expect(storeAsked, isNull, reason: 'لم يُطلب الخادم بعد');
  });

  test('خطأ شبكة أو ذاكرة فارغة لا يمحوان الحساب المحفوظ', () async {
    await AccountCache.save(_owner);
    final seen = await accountStream(
      'u1',
      (_) => _events([(user: null, fromCache: true)]),
    ).toList();
    expect(seen.map((u) => u?.uid), ['u1']);

    final afterError = await accountStream(
      'u1',
      (_) => Stream.error('unavailable'),
    ).toList();
    expect(afterError.map((u) => u?.uid), ['u1']);
    expect(await AccountCache.load('u1'), isNotNull);
  });

  test('الخادم يقول إن الحساب أُزيل: يُمحى المحفوظ', () async {
    await AccountCache.save(_owner);
    final seen = await accountStream(
      'u1',
      (_) => _events([(user: null, fromCache: false)]),
    ).toList();
    expect(seen.last, isNull);
    expect(await AccountCache.load('u1'), isNull);
  });

  test('أول دخول يحفظ ما يصل من الخادم بكل حقوله', () async {
    final employee = UserModel(
      uid: 'e1',
      email: 'e@b.com',
      name: 'عامل',
      role: 'employee',
      allowedScreens: ['/sales'],
      salary: 1500,
      salaryType: 'daily',
      shifts: ['sat_am'],
      badgeCode: '99123456',
      createdAt: DateTime(2026, 2, 2),
      storeId: 'shop',
    );
    await accountStream(
      'e1',
      (_) => _events([(user: employee, fromCache: false)]),
    ).drain<void>();

    final saved = await AccountCache.load('e1');
    expect(saved?.toMap(), employee.toMap());
  });

  test('بلا محفوظ ولا إنترنت يبقى الخطأ ظاهراً', () {
    expect(
      accountStream('u1', (_) => Stream.error('unavailable')).toList(),
      throwsA('unavailable'),
    );
  });
}
