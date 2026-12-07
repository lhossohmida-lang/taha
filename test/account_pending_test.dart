import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taha_boutique/shared/widgets/account_pending.dart';

Widget _wrap({required bool loading, VoidCallback? onSignOut}) => MaterialApp(
      home: Scaffold(
        body: AccountPending(
          loading: loading,
          email: 'a@b.com',
          onRetry: () {},
          onSignOut: onSignOut ?? () {},
        ),
      ),
    );

void main() {
  testWidgets('لا يدور إلى الأبد: يظهر السبب وزر الخروج', (tester) async {
    var signedOut = false;
    await tester
        .pumpWidget(_wrap(loading: true, onSignOut: () => signedOut = true));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    expect(find.textContaining('بطيء أو منقطع'), findsOneWidget);
    await tester.tap(find.text('تسجيل الخروج'));
    expect(signedOut, isTrue);
  });

  testWidgets('حساب بلا بيانات يُقال ذلك صراحة', (tester) async {
    await tester.pumpWidget(_wrap(loading: false));
    await tester.pump(const Duration(seconds: 9));
    expect(find.textContaining('لم يُعثر على بيانات'), findsOneWidget);
  });
}
