/**
 * Firebase — متجر «محل طه» (حجاب وروب حجاب).
 *
 * يشير إلى نفس مشروع تطبيق المحل (taha-cff7d) لأنه مصدر البيانات.
 * المتجر يقرأ من publicCatalog فقط (مرآة عامة بلا سعر شراء ولا مورّد)،
 * ويكتب في publicOrders فقط. لا يصل أبداً إلى stores/** الخاصة.
 */
import { initializeApp } from 'firebase/app';
import { getFirestore } from 'firebase/firestore';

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

export const STORE_ID = import.meta.env.VITE_STORE_ID;
export const WHATSAPP = import.meta.env.VITE_WHATSAPP || '';
export const INSTAGRAM = import.meta.env.VITE_INSTAGRAM || '';

export const STORE_NAME = 'محل طه — حجاب وروب حجاب';
