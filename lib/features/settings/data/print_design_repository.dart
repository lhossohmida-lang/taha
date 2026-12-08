import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/models/print_design.dart';

const _kLocalKey = 'print_design_v1';

/// تصميم الوصل والتيكت المشترك بين أجهزة المحل.
///
/// المصدر Firestore (`stores/{id}/settings/print_design`) فيطبع الحاسوب ما
/// رُسم على الهاتف، مع نسخة محلية تُقرأ فوراً عند التشغيل وبلا إنترنت.
class PrintDesignNotifier extends Notifier<PrintDesign> {
  bool _remote = false;

  DocumentReference<Map<String, dynamic>>? _doc(String? storeId) =>
      storeId == null || storeId.isEmpty
          ? null
          : FirebaseFirestore.instance
              .collection('stores')
              .doc(storeId)
              .collection('settings')
              .doc('print_design');

  @override
  PrintDesign build() {
    final doc = _doc(ref.watch(storeIdProvider));
    _remote = false;
    _loadLocal();
    if (doc != null) {
      final sub = doc.snapshots().listen((snap) {
        if (!snap.exists) return;
        _remote = true;
        final design = PrintDesign.fromMap(snap.data());
        state = design;
        _saveLocal(design);
      }, onError: (Object e) => debugPrint('print design watch failed -> $e'));
      ref.onDispose(sub.cancel);
    }
    return const PrintDesign();
  }

  Future<void> _loadLocal() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_kLocalKey);
      // ما وصل من Firestore أحدث من النسخة المحلية.
      if (raw != null && !_remote) state = PrintDesign.fromJson(raw);
    } catch (e) {
      debugPrint('print design local load failed -> $e');
    }
  }

  Future<void> _saveLocal(PrintDesign design) async {
    try {
      await (await SharedPreferences.getInstance())
          .setString(_kLocalKey, design.toJson());
    } catch (e) {
      debugPrint('print design local save failed -> $e');
    }
  }

  /// يحفظ التصميم لكل الأجهزة. بلا await للشبكة: بلا إنترنت يُرفع عند عودتها.
  void save(PrintDesign design) {
    state = design;
    _saveLocal(design);
    _doc(ref.read(storeIdProvider))
        ?.set(design.toMap())
        .catchError((Object e) => debugPrint('print design save failed -> $e'));
  }
}

final printDesignProvider =
    NotifierProvider<PrintDesignNotifier, PrintDesign>(PrintDesignNotifier.new);
