import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/models/user_model.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(FirebaseAuth.instance, FirebaseFirestore.instance);
});

class AuthRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  AuthRepository(this._auth, this._firestore);

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// مسار مجموعة المستخدمين لمتجر معين
  CollectionReference _storeUsers(String storeId) =>
      _firestore.collection('stores').doc(storeId).collection('users');

  Future<UserModel?> getUserData(String uid) async {
    // نحاول أولاً قراءة المستخدم من stores/{uid}/users/{uid} (حالة الأدمن)
    final adminDoc = await _storeUsers(uid).doc(uid).get();
    if (adminDoc.exists) {
      return UserModel.fromMap(adminDoc.data() as Map<String, dynamic>, uid);
    }
    // إذا لم يوجد كأدمن، ابحث عنه في Firestore بوصفه موظفاً في أي متجر
    // (هذا للموظفين الذين نعرف storeId الخاص بهم)
    return null;
  }

  /// قراءة بيانات مستخدم بعد معرفة storeId الخاص بمتجره
  Future<UserModel?> getUserDataWithStore(String uid, String storeId) async {
    final doc = await _storeUsers(storeId).doc(uid).get();
    if (doc.exists) {
      return UserModel.fromMap(doc.data() as Map<String, dynamic>, uid);
    }
    return null;
  }

  Stream<UserModel?> streamUserData(String uid) async* {
    // الخطوة 1: user_store_map هي المرجع الأول — تعمل للأدمن والموظف معاً.
    // نبدأ بها أولاً قبل أي شيء آخر.
    final metaDoc = await _firestore
        .collection('user_store_map')
        .doc(uid)
        .get();
    if (metaDoc.exists) {
      final data = metaDoc.data() as Map<String, dynamic>;
      final storeId = (data['storeId'] as String?) ?? uid;
      yield* _storeUsers(storeId).doc(uid).snapshots().map((doc) {
        if (doc.exists) {
          final map = doc.data() as Map<String, dynamic>;
          // user_store_map is the authoritative link for employees.  Older
          // employee documents can contain a missing or stale storeId; using
          // it here would make the employee read a different store's
          // products (or an empty store) even though authentication succeeds.
          return UserModel.fromMap({...map, 'storeId': storeId}, uid);
        }
        return null;
      });
      return;
    }

    // لا يوجد user_store_map → هذا مستخدم أدمن جديد أو حساب قديم.
    // نحاول الإعداد التلقائي للأدمن مع تجاهل أي خطأ (Firestore permissions).
    try {
      await checkAndSetupFirstAdmin();
    } catch (_) {
      // إذا فشل الإعداد (مثلاً موظف بدون خريطة)، نكمل دون توقف.
    }

    // نعيد قراءة user_store_map بعد الإعداد — قد يكون أُنشئ الآن.
    final metaDocAfter = await _firestore
        .collection('user_store_map')
        .doc(uid)
        .get();
    if (metaDocAfter.exists) {
      final data = metaDocAfter.data() as Map<String, dynamic>;
      final storeId = (data['storeId'] as String?) ?? uid;
      yield* _storeUsers(storeId).doc(uid).snapshots().map((doc) {
        if (doc.exists) {
          final map = doc.data() as Map<String, dynamic>;
          return UserModel.fromMap({...map, 'storeId': storeId}, uid);
        }
        return null;
      });
      return;
    }

    // حلّ احتياطي للحسابات القديمة جداً التي لا تملك user_store_map.
    final adminDoc = await _storeUsers(uid).doc(uid).get();
    if (adminDoc.exists) {
      yield* _storeUsers(uid).doc(uid).snapshots().map((doc) {
        if (doc.exists) {
          return UserModel.fromMap(doc.data() as Map<String, dynamic>, uid);
        }
        return null;
      });
      return;
    }

    yield null;
  }

  Future<void> signIn(String email, String password) async {
    await _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  // Used by admin to create employees without signing out the admin
  /// ينشئ حساب عامل جديد داخل متجر الأدمن.
  ///
  /// حساب Firebase الجديد يُنشأ على تطبيق ثانوي حتى لا يُسجَّل خروج الأدمن
  /// (إنشاء مستخدم يُسجّل دخوله تلقائياً على نفس التطبيق).
  ///
  /// أمّا كتابة المستندين فيقوم بها الأدمن بجلسته هو — النسخة السابقة كانت
  /// تكتب `user_store_map` عبر Firestore التطبيق الثانوي، وهذا مصدر أعطال
  /// كثيرة (رمز العامل قد لا يكون جاهزاً بعد، ونسخة Firestore ثانية على
  /// نفس الجهاز). قاعدة `user_store_map` الآن تسمح لصاحب المحل بإنشاء
  /// خريطة عامله الجديد فقط.
  Future<void> createEmployeeAccount({
    required String email,
    required String password,
    required String name,
    required List<String> allowedScreens,
    required double salary,
    required String salaryType,
    List<String> shifts = const [],
    required String adminStoreId, // storeId الأدمن الذي يضيف الموظف
  }) async {
    if (adminStoreId.trim().isEmpty) {
      throw Exception('لم يُعرف المتجر — أعد تسجيل الدخول ثم حاول مجدداً');
    }

    // اسم فريد لكل محاولة: لو بقي تطبيق ثانوي من محاولة فاشلة سابقة لم
    // نصطدم به، ولم نرث جلسته.
    final appName = 'EmployeeSignup_${DateTime.now().microsecondsSinceEpoch}';

    FirebaseApp? secondaryApp;
    User? createdUser;

    try {
      secondaryApp = await Firebase.initializeApp(
        name: appName,
        options: Firebase.app().options,
      );

      final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
      final credential = await secondaryAuth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      createdUser = credential.user;
      if (createdUser == null) {
        throw Exception('تعذّر إنشاء الحساب — حاول مرّة أخرى');
      }
      final employeeUid = createdUser.uid;

      final employee = UserModel(
        uid: employeeUid,
        email: email.trim(),
        name: name.trim(),
        role: 'employee',
        allowedScreens: allowedScreens,
        salary: salary,
        salaryType: salaryType,
        shifts: shifts,
        createdAt: DateTime.now(),
        storeId: adminStoreId,
      );

      // الكتابتان بجلسة الأدمن وفي دفعة واحدة: إمّا أن ينجحا معاً أو لا
      // يُكتب شيء، فلا يبقى عامل بلا خريطة متجر ولا خريطة بلا عامل.
      final batch = _firestore.batch();
      batch.set(_storeUsers(adminStoreId).doc(employeeUid), employee.toMap());
      batch.set(_firestore.collection('user_store_map').doc(employeeUid), {
        'storeId': adminStoreId,
        'role': 'employee',
      });
      await batch.commit();
    } on FirebaseAuthException catch (e) {
      throw Exception(_authErrorMessage(e));
    } on FirebaseException catch (e) {
      // فشلت كتابة Firestore بعد إنشاء الحساب: نحذف الحساب حتى لا يبقى
      // بريد محجوز بحساب لا يعمل، فيستطيع صاحب المحل إعادة المحاولة.
      await _deleteOrphanAccount(createdUser);
      throw Exception(_firestoreErrorMessage(e));
    } catch (e) {
      await _deleteOrphanAccount(createdUser);
      rethrow;
    } finally {
      // الحذف في finally حتى لا يبقى تطبيق ثانوي معلّقاً عند أي فشل.
      try {
        await secondaryApp?.delete();
      } catch (_) {}
    }
  }

  Future<void> _deleteOrphanAccount(User? user) async {
    if (user == null) return;
    try {
      await user.delete();
    } catch (_) {
      // لا نُخفي الخطأ الأصلي إن تعذّر الحذف.
    }
  }

  String _authErrorMessage(FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'هذا البريد مستعمل في حساب آخر — اختر بريداً غيره';
      case 'invalid-email':
        return 'صيغة البريد غير صحيحة';
      case 'weak-password':
        return 'كلمة المرور ضعيفة — اجعلها 6 أحرف على الأقل';
      case 'operation-not-allowed':
        return 'تسجيل الدخول بالبريد غير مفعّل في إعدادات Firebase';
      case 'network-request-failed':
        return 'لا يوجد اتصال بالإنترنت — الحساب يحتاج اتصالاً لإنشائه';
      case 'too-many-requests':
        return 'محاولات كثيرة متتالية — انتظر قليلاً ثم أعد المحاولة';
      default:
        return 'خطأ في إنشاء الحساب (${e.code}): ${e.message ?? ''}';
    }
  }

  String _firestoreErrorMessage(FirebaseException e) {
    if (e.code == 'permission-denied') {
      return 'قواعد Firestore ترفض إضافة العامل. تأكّد من نشر آخر نسخة من '
          'firestore.rules، ومن أن حسابك هو صاحب هذا المحل.';
    }
    if (e.code == 'unavailable') {
      return 'تعذّر الوصول إلى قاعدة البيانات — تحقّق من الاتصال';
    }
    return 'خطأ في حفظ بيانات العامل (${e.code}): ${e.message ?? ''}';
  }

  // Auto-setup users created from Firebase Console as Admin
  Future<void> checkAndSetupFirstAdmin() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    final uid = currentUser.uid;

    // تحقق أولاً: هل هو موظف في متجر آخر؟
    final metaDoc = await _firestore
        .collection('user_store_map')
        .doc(uid)
        .get();
    if (metaDoc.exists) {
      // هو موظف - لا تنشئ له متجراً جديداً
      return;
    }

    // تحقق ثانياً: هل سبق إنشاء مستنده كأدمن؟
    final userDoc = await _storeUsers(uid).doc(uid).get();
    if (!userDoc.exists) {
      // أي مستخدم أنشئ مباشرةً من Firebase Auth (بدون doc) يصبح Admin
      // ويكون storeId = uid الخاص به
      final newUser = UserModel(
        uid: uid,
        email: currentUser.email ?? '',
        name: currentUser.email?.split('@')[0] ?? 'Admin',
        role: 'admin',
        allowedScreens: [], // Admins have full access
        salary: 0,
        createdAt: DateTime.now(),
        storeId: uid, // Admin's storeId = uid
      );

      await _storeUsers(uid).doc(uid).set(newUser.toMap());

      // سجّل في الخريطة أيضاً (للتوافق)
      await _firestore.collection('user_store_map').doc(uid).set({
        'storeId': uid,
        'role': 'admin',
      });
    }
  }
}
