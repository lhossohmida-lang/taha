/**
 * أسعار التوصيل: تُجلب من منصة شركة التوصيل بـ token صاحب المحل وتُنشر في المتجر.
 *
 * الـ token يبقى في متصفّح هذا الجهاز فقط: لا يُكتب في القاعدة ولا يصل الزبائن.
 * ما يُنشر هو جدول الأسعار وحده.
 */
import { serverTimestamp, setDoc } from 'firebase/firestore';
import { useState } from 'react';
import { deliveryRef, formatPrice, useDeliveryFees } from '../../lib/catalog';
import { DEFAULT_DELIVERY_URL, parseFees, platformOrigin } from '../../lib/delivery';
import { WILAYAS } from '../../lib/wilayas';
import { input } from './LookEditor';

const URL_KEY = 'admin.delivery.url';
const TOKEN_KEY = 'admin.delivery.token';

const read = (key) => {
  try {
    return localStorage.getItem(key) || '';
  } catch {
    return '';
  }
};
const write = (key, value) => {
  try {
    if (value) localStorage.setItem(key, value);
    else localStorage.removeItem(key);
  } catch {
    // تصفّح خاص: لا حفظ.
  }
};

async function fetchFees(origin, token) {
  let response;
  try {
    response = await fetch(`${origin}/api/v1/get/fees`, {
      headers: { Authorization: `Bearer ${token}`, Accept: 'application/json' },
    });
  } catch {
    throw new Error('تعذّر الاتصال بمنصة التوصيل. تحقّق من الإنترنت ومن رابط المنصة.');
  }
  if (response.status === 401 || response.status === 403) {
    throw new Error('الـ token غير صحيح، أو لا يخصّ هذه المنصة.');
  }
  if (response.status === 404) throw new Error('رابط المنصة غير صحيح.');
  if (response.status === 429) throw new Error('طلبات كثيرة على المنصة، انتظر دقيقة ثم أعد المحاولة.');
  if (!response.ok) throw new Error(`ردّت المنصة بخطأ ${response.status}.`);
  return parseFees(await response.json().catch(() => null));
}

export default function Delivery() {
  const fees = useDeliveryFees();
  const [url, setUrl] = useState(() => read(URL_KEY) || DEFAULT_DELIVERY_URL);
  const [token, setToken] = useState(() => read(TOKEN_KEY));
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  const [error, setError] = useState('');
  const codes = Object.keys(fees)
    .map(Number)
    .sort((a, b) => a - b);

  const sync = async (e) => {
    e.preventDefault();
    setMessage('');
    setError('');
    const origin = platformOrigin(url);
    if (!origin) return setError('اكتب رابط المنصة كاملاً، ويبدأ بـ https');
    const key = token.trim();
    if (!key) return setError('ألصق الـ token الذي أعطتك إياه شركة التوصيل');
    write(URL_KEY, origin);
    write(TOKEN_KEY, key);
    setBusy(true);
    try {
      const next = await fetchFees(origin, key);
      const count = Object.keys(next).length;
      if (!count) throw new Error('لم تُرجع المنصة أي سعر توصيل لهذا الحساب.');
      await setDoc(deliveryRef(), { fees: next, source: origin, syncedAt: serverTimestamp() });
      setMessage(`تم: أسعار ${count} ولاية ظاهرة الآن في المتجر.`);
    } catch (err) {
      console.error(err);
      setError(err.message);
    } finally {
      setBusy(false);
    }
    return undefined;
  };

  return (
    <div className="space-y-4">
      <form onSubmit={sync} noValidate className="space-y-3 rounded-lg bg-white p-4 shadow-sm">
        <h1 className="text-lg font-bold text-ink">أسعار التوصيل</h1>
        <p className="text-xs leading-relaxed text-muted">
          تُجلب من منصة شركة التوصيل وتظهر للزبونة حين تختار ولايتها. أعد الجلب كلما تغيّرت الأسعار.
        </p>
        <label className="block">
          <span className="mb-1 block text-xs text-muted">رابط المنصة</span>
          <input className={input} dir="ltr" value={url} onChange={(e) => setUrl(e.target.value)} />
        </label>
        <label className="block">
          <span className="mb-1 block text-xs text-muted">API token</span>
          <input
            className={input}
            dir="ltr"
            type="password"
            autoComplete="off"
            value={token}
            onChange={(e) => {
              setToken(e.target.value);
              if (!e.target.value) write(TOKEN_KEY, '');
            }}
          />
          <span className="mt-1 block text-[11px] text-muted">
            يُحفظ على هذا الجهاز فقط، ولا يظهر للزبائن.
          </span>
        </label>
        <button
          type="submit"
          disabled={busy}
          className="min-h-12 w-full rounded bg-ink px-6 text-sm font-bold text-white disabled:opacity-50"
        >
          {busy ? 'جارٍ الجلب…' : 'جلب أسعار التوصيل'}
        </button>
        {message && <p className="rounded bg-green-50 p-3 text-sm text-green-800" role="status">{message}</p>}
        {error && <p className="rounded bg-red-50 p-3 text-sm text-red-700" role="alert">{error}</p>}
      </form>

      {codes.length > 0 && (
        <table className="w-full rounded-lg bg-white text-sm shadow-sm">
          <thead>
            <tr className="border-b border-ink/10 text-xs text-muted">
              <th className="p-2 text-start font-normal">الولاية</th>
              <th className="p-2 text-start font-normal">للمنزل</th>
              <th className="p-2 text-start font-normal">للمكتب</th>
            </tr>
          </thead>
          <tbody>
            {codes.map((code) => (
              <tr key={code} className="border-b border-ink/5 text-ink">
                <td className="p-2">
                  {code} — {WILAYAS[code - 1]}
                </td>
                <td className="p-2">{fees[code].home ? formatPrice(fees[code].home) : '—'}</td>
                <td className="p-2">{fees[code].desk ? formatPrice(fees[code].desk) : '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </div>
  );
}
