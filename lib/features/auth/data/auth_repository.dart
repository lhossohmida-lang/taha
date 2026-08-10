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
    // الخطوة 1: نحدد storeId أولاً
    // نبحث في stores/{uid}/users/{uid} أولاً (Admin)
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

    // إذا لم يكن أدمن، نبحث في الـ meta collection للعثور على storeId الخاص به
    final metaDoc = await _firestore.collection('user_store_map').doc(uid).get();
    if (metaDoc.exists) {
      final storeId = (metaDoc.data() as Map<String, dynamic>)['storeId'] as String;
      yield* _storeUsers(storeId).doc(uid).snapshots().map((doc) {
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
  Future<void> createEmployeeAccount({
    required String email,
    required String password,
    required String name,
    required List<String> allowedScreens,
    required double salary,
    required String salaryType,
    required String adminStoreId, // storeId الأدمن الذي يضيف الموظف
  }) async {
    // We use a secondary Firebase App to avoid signing out the current Admin
    FirebaseApp secondaryApp;
    try {
      secondaryApp = Firebase.app('SecondaryApp');
    } catch (e) {
      secondaryApp = await Firebase.initializeApp(
        name: 'SecondaryApp',
        options: Firebase.app().options,
      );
    }

    final secondaryAuth = FirebaseAuth.instanceFor(app: secondaryApp);
    
    final userCredential = await secondaryAuth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    if (userCredential.user != null) {
      final employeeUid = userCredential.user!.uid;
      final employee = UserModel(
        uid: employeeUid,
        email: email,
        name: name,
        role: 'employee',
        allowedScreens: allowedScreens,
        salary: salary,
        salaryType: salaryType,
        createdAt: DateTime.now(),
        storeId: adminStoreId, // الموظف ينتمي لمتجر الأدمن
      );
      
      // ترتيب الكتابتين مقصود، وكلٌّ بجلسة مختلفة، لأن قواعد Firestore
      // تسمح لكلٍّ منهما بجهة واحدة فقط:
      //
      // 1) stores/{storeId}/users/{uid} — يكتبها الأدمن (belongsToStore).
      //    العامل لا يستطيع لأن مستنده لم يُنشأ بعد.
      await _storeUsers(adminStoreId).doc(employeeUid).set(employee.toMap());

      // 2) user_store_map/{uid} — يكتبها العامل نفسه فقط
      //    (allow write: request.auth.uid == uid).
      //    جلسة secondaryAuth مسجّلة الآن باسم العامل بعد إنشائه، فنستعمل
      //    نسخة Firestore المرتبطة بها.
      await FirebaseFirestore.instanceFor(app: secondaryApp)
          .collection('user_store_map')
          .doc(employeeUid)
          .set({
        'storeId': adminStoreId,
        'role': 'employee',
      });
    }

    // Clean up
    await secondaryApp.delete();
  }

  // Auto-setup users created from Firebase Console as Admin
  Future<void> checkAndSetupFirstAdmin() async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    final uid = currentUser.uid;

    // تحقق أولاً: هل هو موظف في متجر آخر؟
    final metaDoc = await _firestore.collection('user_store_map').doc(uid).get();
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
