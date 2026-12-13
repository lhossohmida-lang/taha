/**
 * لوحة صاحب الموقع: يضع تصاميمه الخاصة، مستقلّةً عن مخزون تطبيق المحل.
 * الدخول بحساب صاحب المحل نفسه، وقواعد Firestore ترفض الكتابة من غيره.
 */
import { onAuthStateChanged, signInWithEmailAndPassword, signOut } from 'firebase/auth';
import { doc, setDoc, writeBatch } from 'firebase/firestore';
import { useEffect, useState } from 'react';
import { Link } from 'react-router-dom';
import { db, STORE_ID } from '../../firebase';
import { useOrders } from '../../lib/adminOrders';
import { auth } from '../../lib/auth';
import {
  absoluteUrl,
  autoplaySeconds,
  formatPrice,
  lookDocument,
  looksRef,
  optimizedImage,
  settingsRef,
  useAllLooks,
  useSettings,
} from '../../lib/catalog';
import { addAdminManifest, useInstall } from '../../lib/install';
import { pendingCount } from '../../lib/orderView';
import { SAMPLE_LOOKS } from '../../lib/sample';
import { stockDoc } from '../../lib/stock';
import BulkAdd from './BulkAdd';
import Delivery from './Delivery';
import LookEditor, { input } from './LookEditor';
import Orders from './Orders';

/** البريد يبقى في الخانة بعد الخروج وإعادة الفتح. كلمة السر لا تُحفظ أبداً. */
const EMAIL_KEY = 'admin.email';
const savedEmail = () => {
  try {
    return localStorage.getItem(EMAIL_KEY) || '';
  } catch {
    return '';
  }
};
const rememberEmail = (email) => {
  try {
    localStorage.setItem(EMAIL_KEY, email);
  } catch {
    // تصفّح خاص: لا حفظ، ولا ضرر.
  }
};

function Login() {
  const [email, setEmail] = useState(savedEmail);
  const [password, setPassword] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  const submit = async (e) => {
    e.preventDefault();
    setBusy(true);
    setError('');
    rememberEmail(email.trim());
    try {
      await signInWithEmailAndPassword(auth, email.trim(), password);
    } catch (err) {
      setError(
        err.code === 'auth/network-request-failed'
          ? 'لا يوجد اتصال بالإنترنت'
          : err.code === 'auth/too-many-requests'
            ? 'محاولات كثيرة. انتظر قليلاً.'
            : 'البريد أو كلمة السر غير صحيحة',
      );
      setBusy(false);
    }
  };

  return (
    <form onSubmit={submit} className="mx-auto mt-10 max-w-sm space-y-3 rounded-lg bg-white p-6 shadow-sm">
      <h1 className="text-center text-lg font-bold text-ink">دخول صاحب الموقع</h1>
      <p className="text-center text-xs text-muted">نفس بريد وكلمة سر حساب المدير في تطبيق المحل</p>
      <input
        className={input}
        type="email"
        name="email"
        placeholder="البريد الإلكتروني"
        autoComplete="username"
        dir="ltr"
        value={email}
        onChange={(e) => setEmail(e.target.value)}
        required
      />
      <input
        className={input}
        type="password"
        name="password"
        placeholder="كلمة السر"
        autoComplete="current-password"
        dir="ltr"
        value={password}
        onChange={(e) => setPassword(e.target.value)}
        required
      />
      {error && <p className="text-sm text-red-600" role="alert">{error}</p>}
      <button type="submit" disabled={busy} className="min-h-12 w-full rounded bg-ink text-sm font-bold text-white disabled:opacity-50">
        {busy ? 'جارٍ الدخول…' : 'دخول'}
      </button>
    </form>
  );
}

function Settings() {
  const settings = useSettings();
  const [draft, setDraft] = useState(null);
  const [message, setMessage] = useState('');
  const value = draft || settings;

  const save = async () => {
    setMessage('');
    try {
      await setDoc(settingsRef(), {
        title: value.title.trim(),
        subtitle: value.subtitle.trim(),
        autoplay: autoplaySeconds(value.autoplay),
      });
      setDraft(null);
      setMessage('حُفظ');
    } catch (err) {
      setMessage(`تعذّر الحفظ: ${err.message}`);
    }
  };

  return (
    <details className="rounded-lg bg-white p-4 shadow-sm">
      <summary className="cursor-pointer text-sm font-bold text-ink">عنوان الصفحة الرئيسية وحركة العرض</summary>
      <div className="mt-3 space-y-2">
        <input className={input} value={value.title} onChange={(e) => setDraft({ ...value, title: e.target.value })} />
        <textarea
          className={input}
          rows={3}
          value={value.subtitle}
          onChange={(e) => setDraft({ ...value, subtitle: e.target.value })}
        />
        <label className="block text-sm text-ink">
          ينتقل العرض وحده إلى الموديل التالي كل (ثوانٍ)
          <input
            className={`${input} mt-1 max-w-32`}
            type="number"
            inputMode="decimal"
            min="0"
            max="60"
            step="0.5"
            value={value.autoplay}
            onChange={(e) => setDraft({ ...value, autoplay: e.target.value })}
          />
          <span className="mt-1 block text-xs text-muted">0 = لا ينتقل إلا حين تحرّكه الزبونة.</span>
        </label>
        <button type="button" onClick={save} className="rounded bg-ink px-5 py-2 text-sm text-white">
          حفظ
        </button>
        {message && <span className="ms-3 text-sm text-muted">{message}</span>}
      </div>
    </details>
  );
}

function Tab({ active, onClick, children }) {
  return (
    <button
      type="button"
      role="tab"
      aria-selected={active}
      onClick={onClick}
      className={`min-h-11 flex-1 rounded px-4 text-sm font-bold ${
        active ? 'bg-ink text-white' : 'bg-white text-ink shadow-sm'
      }`}
    >
      {children}
    </button>
  );
}

function Panel() {
  const { looks, loading, error, unsynced } = useAllLooks();
  const orders = useOrders();

  // كميات كُتبت قبل نظام المخزون: تُنشأ لها وثائق مخزون مرة واحدة، فتبدأ بالنقصان مع الطلبات.
  useEffect(() => {
    if (!unsynced.length) return;
    const batch = writeBatch(db);
    unsynced.forEach((e) => batch.set(stockDoc(e.id), e.data));
    batch.commit().catch((err) => console.error('stock sync failed', err));
  }, [unsynced]);
  const [tab, setTab] = useState('looks');
  const [editing, setEditing] = useState(null);
  const [bulk, setBulk] = useState(false);
  const [moveError, setMoveError] = useState('');

  const nextOrder = looks.reduce((max, l) => Math.max(max, l.order), 0) + 1;

  const create = () =>
    setEditing({ look: { id: doc(looksRef()).id }, isNew: true, order: nextOrder });

  /** كل صورة نموذجية تصير موديلاً حقيقياً بلا سعر، يسعّره صاحب الموقع. */
  const adoptSample = async () => {
    setMoveError('');
    try {
      const batch = writeBatch(db);
      SAMPLE_LOOKS.forEach((sample, i) => {
        const figures = sample.figures.map((f) => ({ ...f, url: absoluteUrl(f.url) }));
        batch.set(doc(looksRef()), lookDocument({ ...sample, figures, order: i + 1 }));
      });
      await batch.commit();
    } catch (err) {
      setMoveError(`تعذّر الإضافة: ${err.message}`);
    }
  };

  const move = async (index, delta) => {
    const next = [...looks];
    const to = index + delta;
    if (to < 0 || to >= next.length) return;
    [next[index], next[to]] = [next[to], next[index]];
    setMoveError('');
    try {
      const batch = writeBatch(db);
      next.forEach((l, i) => batch.update(doc(looksRef(), l.id), { order: i + 1 }));
      await batch.commit();
    } catch (err) {
      setMoveError(`تعذّر الترتيب: ${err.message}`);
    }
  };

  if (bulk) {
    return <BulkAdd order={nextOrder} count={looks.length} onClose={() => setBulk(false)} />;
  }

  if (editing) {
    return <LookEditor key={editing.look.id} {...editing} onClose={() => setEditing(null)} />;
  }

  const pending = pendingCount(orders.orders);
  const tabs = (
    <div role="tablist" className="flex gap-2">
      <Tab active={tab === 'looks'} onClick={() => setTab('looks')}>
        الموديلات ({looks.length})
      </Tab>
      <Tab active={tab === 'orders'} onClick={() => setTab('orders')}>
        الطلبات
        {pending > 0 && (
          <span className="ms-2 rounded-full bg-amber-400 px-2 py-0.5 text-xs text-ink" aria-label={`${pending} بانتظار التأكيد`}>
            {pending}
          </span>
        )}
      </Tab>
      <Tab active={tab === 'delivery'} onClick={() => setTab('delivery')}>
        التوصيل
      </Tab>
    </div>
  );

  if (tab !== 'looks') {
    return (
      <div className="space-y-4">
        {tabs}
        {tab === 'orders' ? <Orders {...orders} /> : <Delivery />}
      </div>
    );
  }

  return (
    <div className="space-y-4">
      {tabs}
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="text-xl font-bold text-ink">موديلاتي ({looks.length})</h1>
        <div className="flex flex-wrap gap-2">
          <button type="button" onClick={() => setBulk(true)} className="min-h-11 rounded bg-ink px-5 text-sm font-bold text-white">
            رفع موديلات
          </button>
          <button type="button" onClick={create} className="min-h-11 rounded border border-ink/30 px-4 text-sm">
            + موديل بتفاصيله
          </button>
        </div>
      </div>
      <Settings />
      {loading && <p className="text-sm text-muted">جارٍ التحميل…</p>}
      {(error || moveError) && <p className="text-sm text-red-600">{moveError || error}</p>}

      {!loading && !looks.length && (
        <div className="rounded-lg bg-white p-6 text-center shadow-sm">
          <p className="text-sm leading-relaxed text-muted">
            لا توجد موديلات بعد. الموقع يعرض الآن الموديلات النموذجية بلا أسعار.
          </p>
          <button type="button" onClick={adoptSample} className="mt-3 rounded border border-ink px-5 py-2 text-sm">
            اعتماد النموذجية لأسعّرها
          </button>
        </div>
      )}

      <ul className="space-y-2">
        {looks.map((l, i) => (
          <li key={l.id} className="flex items-center gap-3 rounded-lg bg-white p-2 shadow-sm">
            <div className="h-20 w-14 shrink-0 overflow-hidden rounded bg-ivory">
              {l.images[0] && (
                <img src={optimizedImage(l.images[0], 160)} alt="" className="h-full w-full object-contain" />
              )}
            </div>
            <div className="min-w-0 flex-1">
              <p className="truncate text-sm font-bold text-ink">{l.name}</p>
              <p className="text-xs text-muted">{formatPrice(l.price)}</p>
              <p className="text-[11px] text-muted">
                {l.hidden && 'مخفي • '}
                {!l.inStock && 'نفد • '}
                {!l.figures.length
                  ? 'لا يظهر في العرض (بلا صورة قوام)'
                  : l.colors.length > 1
                    ? `الألوان: ${l.colors.join('، ')}`
                    : l.figures.length > 1
                      ? `${l.figures.length} صور`
                      : ''}
              </p>
            </div>
            <div className="flex flex-col text-lg leading-none text-muted">
              <button type="button" onClick={() => move(i, -1)} aria-label="رفع" className="px-2 py-1">▲</button>
              <button type="button" onClick={() => move(i, 1)} aria-label="إنزال" className="px-2 py-1">▼</button>
            </div>
            <button
              type="button"
              onClick={() => setEditing({ look: l, isNew: false, order: l.order })}
              className="min-h-11 rounded border border-ink/20 px-4 text-sm"
            >
              تعديل
            </button>
          </li>
        ))}
      </ul>
    </div>
  );
}

/** تثبيت اللوحة تطبيقاً على هذا الجهاز. */
function InstallApp() {
  const { canInstall, install, installed, ios } = useInstall();
  if (installed) return null;
  if (canInstall) {
    return (
      <button type="button" onClick={install} className="mb-4 min-h-12 w-full rounded bg-ink text-sm font-bold text-white">
        ثبّت لوحة الإدارة كتطبيق على هذا الجهاز
      </button>
    );
  }
  return (
    <p className="mb-4 rounded-lg bg-white p-3 text-center text-xs leading-relaxed text-muted shadow-sm">
      {ios
        ? 'للتثبيت على الآيفون: اضغط زر المشاركة في Safari ثم «إضافة إلى الشاشة الرئيسية».'
        : 'للتثبيت كتطبيق: افتح قائمة المتصفّح ثم «تثبيت التطبيق» أو «إضافة إلى الشاشة الرئيسية».'}
    </p>
  );
}

export default function Admin() {
  const [user, setUser] = useState(undefined);
  useEffect(() => onAuthStateChanged(auth, setUser), []);
  useEffect(() => addAdminManifest(), []);

  useEffect(() => {
    document.title = 'لوحة الموقع — محل طه';
    return () => {
      document.title = 'محل طه للألبسة النسائية الشرعية';
    };
  }, []);

  return (
    <div className="min-h-[100dvh] bg-ivory">
      <header className="flex items-center justify-between border-b border-ink/10 bg-white px-4 py-3">
        <Link to="/" className="text-sm text-ink underline">
          عرض الموقع
        </Link>
        {user && (
          <button type="button" onClick={() => signOut(auth)} className="text-sm text-muted">
            خروج
          </button>
        )}
      </header>
      <main className="mx-auto max-w-3xl p-4">
        <InstallApp />
        {user === undefined && <p className="text-center text-sm text-muted">…</p>}
        {user === null && <Login />}
        {user && user.uid !== STORE_ID && (
          <p className="mt-10 text-center text-sm text-red-600">
            هذا الحساب ليس حساب صاحب المحل. سجّل الخروج وادخل بحساب المدير.
          </p>
        )}
        {user && user.uid === STORE_ID && <Panel />}
      </main>
    </div>
  );
}
