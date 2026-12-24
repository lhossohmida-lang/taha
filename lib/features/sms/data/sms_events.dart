import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../customers/domain/models/customer_model.dart';
import '../../customers/presentation/providers/customer_provider.dart';
import '../../lottery/domain/lottery_math.dart';
import '../domain/sms_logic.dart';
import '../domain/sms_models.dart';
import 'sms_repository.dart';

final smsEventsProvider = Provider<SmsEvents>((ref) => SmsEvents(ref));

/// يحوّل أحداث المحل (دفعة، عربون، سحب قرعة…) إلى رسائل في الطابور.
///
/// لا يرسل شيئاً بنفسه: يكتب الرسالة فقط، والهاتف المختار يرسلها. كل رسالة
/// معرّفها من الحدث نفسه، فالحدث الواحد لا يُنتج رسالتين. ولا شيء يُكتب أصلاً
/// إن كان النظام أو نوع الرسالة مطفأ، أو لم يكن للزبون رقم صالح.
class SmsEvents {
  final Ref _ref;
  SmsEvents(this._ref);

  Future<SmsSettings?> _settings() async {
    final now = _ref.read(smsSettingsProvider).value;
    if (now != null) return now;
    try {
      return await _ref
          .read(smsSettingsProvider.future)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      return null;
    }
  }

  /// رقم الزبون: المكتوب صراحةً، وإلا رقمه في خانة الزبائن.
  String? phoneFor({
    String phone = '',
    String name = '',
    String customerId = '',
  }) {
    final direct = normalizePhone(phone);
    if (direct != null) return direct;
    final customers = _ref.read(customersProvider).value ?? const <Customer>[];
    if (customerId.isNotEmpty) {
      for (final c in customers) {
        if (c.id == customerId) {
          final p = normalizePhone(c.phoneNumber);
          if (p != null) return p;
        }
      }
    }
    final key = Customer.normalizeName(name);
    if (key.isEmpty) return null;
    for (final c in customers) {
      if (c.searchName == key) {
        final p = normalizePhone(c.phoneNumber);
        if (p != null) return p;
      }
    }
    return null;
  }

  Future<bool> _queue({
    required SmsType type,
    required String id,
    required String? phone,
    required String name,
    required String Function(SmsSettings s) text,
  }) async {
    if (phone == null) return false;
    final settings = await _settings();
    if (settings == null || !settings.isOn(type)) return false;
    try {
      return await _ref
          .read(smsRepositoryProvider)
          .enqueue(
            SmsMessage(
              id: id,
              type: type,
              phone: phone,
              text: text(settings),
              customerName: name,
              createdAt: DateTime.now(),
            ),
          );
    } catch (e) {
      debugPrint('sms queue failed: $e');
      return false;
    }
  }

  /// رسالة لكل فائز له رقم.
  Future<int> lotteryWinners(String drawId, List<LotteryWinner> winners) async {
    var n = 0;
    for (var i = 0; i < winners.length; i++) {
      final w = winners[i];
      final ok = await _queue(
        type: SmsType.lotteryWinner,
        id: 'lotteryWinner_${drawId}_$i',
        phone: phoneFor(phone: w.phone, name: w.name),
        name: w.name,
        text: (s) => buildSmsText(s, SmsType.lotteryWinner, name: w.name),
      );
      if (ok) n++;
    }
    return n;
  }

  /// دفعة من دين: «دفعة» أو «تسديد كامل» حسب ما بقي.
  Future<bool> debtPayment({
    required String paymentId,
    required String name,
    required String phone,
    required double amount,
    required double remainingAfter,
  }) {
    final cleared = remainingAfter < 1;
    final type = cleared ? SmsType.debtCleared : SmsType.debtPayment;
    return _queue(
      type: type,
      id: '${type.id}_$paymentId',
      phone: phoneFor(phone: phone, name: name),
      name: name,
      text: (s) => buildSmsText(
        s,
        type,
        name: name,
        amount: amount,
        remaining: remainingAfter < 0 ? 0 : remainingAfter,
      ),
    );
  }

  /// عربون عند حجز سلعة (دفع جزء من سعرها).
  Future<bool> deposit({
    required String reservationId,
    required String name,
    String phone = '',
    String customerId = '',
    required double deposit,
    required double total,
  }) {
    if (deposit <= 0) return Future.value(false);
    return _queue(
      type: SmsType.deposit,
      id: 'deposit_$reservationId',
      phone: phoneFor(phone: phone, name: name, customerId: customerId),
      name: name,
      text: (s) => buildSmsText(
        s,
        SmsType.deposit,
        name: name,
        amount: deposit,
        total: total,
        remaining: total - deposit,
      ),
    );
  }

  /// دفعة أخرى من ثمن سلعة محجوزة.
  Future<bool> reservationPayment({
    required String paymentId,
    required String name,
    String phone = '',
    String customerId = '',
    required double amount,
    required double total,
    required double remainingAfter,
  }) {
    return _queue(
      type: SmsType.reservationPayment,
      id: 'reservationPayment_$paymentId',
      phone: phoneFor(phone: phone, name: name, customerId: customerId),
      name: name,
      text: (s) => buildSmsText(
        s,
        SmsType.reservationPayment,
        name: name,
        amount: amount,
        total: total,
        remaining: remainingAfter,
      ),
    );
  }

  Future<bool> reservationCompleted({
    required String reservationId,
    required String name,
    String phone = '',
    String customerId = '',
    required double total,
  }) {
    return _queue(
      type: SmsType.reservationCompleted,
      id: 'reservationCompleted_$reservationId',
      phone: phoneFor(phone: phone, name: name, customerId: customerId),
      name: name,
      text: (s) => buildSmsText(
        s,
        SmsType.reservationCompleted,
        name: name,
        total: total,
      ),
    );
  }

  Future<bool> creditSale({
    required String saleId,
    required String name,
    String phone = '',
    String customerId = '',
    required double amount,
    required double remainingAfter,
  }) {
    if (amount < 1) return Future.value(false);
    return _queue(
      type: SmsType.creditSale,
      id: 'creditSale_$saleId',
      phone: phoneFor(phone: phone, name: name, customerId: customerId),
      name: name,
      text: (s) => buildSmsText(
        s,
        SmsType.creditSale,
        name: name,
        amount: amount,
        remaining: remainingAfter,
      ),
    );
  }

  /// رسالة تجربة إلى رقم يكتبه البائع (تُرسل حتى لو كان المفتاح الرئيسي
  /// مطفأ، لأن البائع طلبها بنفسه).
  Future<String?> test(String rawPhone) async {
    final phone = normalizePhone(rawPhone);
    if (phone == null) return 'رقم غير صالح';
    final settings = await _settings() ?? const SmsSettings();
    if (!settings.hasSender) return 'اختر أولاً الهاتف الذي يرسل';
    final now = DateTime.now();
    await _ref
        .read(smsRepositoryProvider)
        .enqueue(
          SmsMessage(
            id: 'test_${now.millisecondsSinceEpoch}',
            type: SmsType.test,
            phone: phone,
            text: buildSmsText(settings, SmsType.test),
            customerName: 'تجربة',
            createdAt: now,
          ),
        );
    return null;
  }
}
