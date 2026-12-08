import {
  browserLocalPersistence,
  connectAuthEmulator,
  indexedDBLocalPersistence,
  initializeAuth,
} from 'firebase/auth';
import { app, USE_EMULATORS } from '../firebase';

// دخول بالبريد وكلمة السر فقط: initializeAuth لا يحمّل إطار النوافذ المنبثقة
// الذي يؤخّر ظهور اللوحة ثواني.
export const auth = initializeAuth(app, {
  persistence: [indexedDBLocalPersistence, browserLocalPersistence],
});
if (USE_EMULATORS) connectAuthEmulator(auth, 'http://127.0.0.1:9099', { disableWarnings: true });
