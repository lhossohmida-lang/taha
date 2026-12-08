/**
 * Firebase — متجر «محل طه للألبسة النسائية الشرعية».
 *
 * نفس مشروع تطبيق المحل (taha-cff7d) لأن الطلبيات تذهب إليه.
 * تصاميم المتجر مستقلّة عن مخزون التطبيق: webStore/{storeId}/** يكتبها صاحب
 * الموقع من صفحة /admin. الزبونة تقرأها وتكتب في publicOrders فقط.
 * لا يصل الموقع أبداً إلى stores/** الخاصة.
 */
import { initializeApp } from 'firebase/app';
import { connectFirestoreEmulator, getFirestore } from 'firebase/firestore';

const firebaseConfig = {
  apiKey: import.meta.env.VITE_FIREBASE_API_KEY,
  authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN,
  projectId: import.meta.env.VITE_FIREBASE_PROJECT_ID,
  storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET,
  messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID,
  appId: import.meta.env.VITE_FIREBASE_APP_ID,
};

export const app = initializeApp(firebaseConfig);
export const db = getFirestore(app);

/** للتجربة على المحاكي المحلي فقط (vite --mode emulator). */
export const USE_EMULATORS = import.meta.env.VITE_USE_EMULATORS === '1';
if (USE_EMULATORS) connectFirestoreEmulator(db, '127.0.0.1', 8089);

// رفع صور التصاميم: Cloudinary بإعداد رفع غير موقّع (قيم عامة بطبيعتها،
// وهي نفسها المستعملة في تطبيق المحل).
export const CLOUDINARY_CLOUD = import.meta.env.VITE_CLOUDINARY_CLOUD || 'klupmytb';
export const CLOUDINARY_PRESET = import.meta.env.VITE_CLOUDINARY_PRESET || 'tahaaa';
export const UPLOAD_URL =
  (USE_EMULATORS && import.meta.env.VITE_UPLOAD_URL) ||
  `https://api.cloudinary.com/v1_1/${CLOUDINARY_CLOUD}/image/upload`;

export const STORE_ID = import.meta.env.VITE_STORE_ID;
// الرقم بصيغة دولية بلا + (wa.me لا يقبل الصفر الأول ولا الرموز).
export const WHATSAPP = import.meta.env.VITE_WHATSAPP || '213699091292';

/// نفس الرقم كما يكتبه الزبون محلياً — يُعرض بجانب كلمة «واتساب».
export const WHATSAPP_DISPLAY =
  import.meta.env.VITE_WHATSAPP_DISPLAY || '0699091292';
export const INSTAGRAM = import.meta.env.VITE_INSTAGRAM || '';

export const STORE_NAME = 'محل طه للألبسة النسائية الشرعية';
