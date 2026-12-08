import { doc, serverTimestamp, writeBatch } from 'firebase/firestore';
import { Trash2, Upload } from 'lucide-react';
import { useState } from 'react';
import { db } from '../../firebase';
import { isBadPrice, lookDocument, looksRef, optimizedImage, splitList } from '../../lib/catalog';
import { uploadFigures } from '../../lib/images';
import { input } from './LookEditor';

/**
 * يجمع المسودّات في منتجات: صورة «لون آخر» تنضمّ إلى المنتج الذي قبلها.
 * يُرجع [{lead, drafts, number}] بترتيب الرفع.
 */
function groupDrafts(drafts, count) {
  const groups = [];
  drafts.forEach((d) => {
    const last = groups[groups.length - 1];
    if (d.joined && last) last.drafts.push(d);
    else groups.push({ lead: d, drafts: [d], number: count + groups.length + 1 });
  });
  return groups;
}

/**
 * رفع موديلات دفعة واحدة: كل صورة منتج مستقل باسمه وسعره، إلا إن كانت
 * «نفس المنتج السابق بلون آخر». ورقة فيها عدّة عارضات تُقطَّع. لا يُنشر شيء
 * قبل الضغط على «نشر».
 */
export default function BulkAdd({ order, count, onClose }) {
  const [drafts, setDrafts] = useState([]);
  const [category, setCategory] = useState('');
  const [sizes, setSizes] = useState('');
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');
  const [busy, setBusy] = useState(false);

  const pick = async (e) => {
    const files = [...e.target.files];
    e.target.value = '';
    if (!files.length) return;
    setBusy(true);
    setError('');
    const failed = [];
    for (let i = 0; i < files.length; i += 1) {
      const label = `${i + 1}/${files.length}`;
      try {
        const figures = await uploadFigures(files[i], (s) => setStatus(`${label} ${s}`));
        setDrafts((list) => [
          ...list,
          ...figures.map((figure) => ({
            id: doc(looksRef()).id,
            figure,
            name: '',
            price: '',
            color: '',
            joined: false,
          })),
        ]);
      } catch (err) {
        failed.push(`${files[i].name}: ${err.message}`);
      }
    }
    setStatus('');
    setError(failed.join('\n'));
    setBusy(false);
  };

  const set = (id, patch) =>
    setDrafts((list) => list.map((d) => (d.id === id ? { ...d, ...patch } : d)));

  // حذف أول صورة في منتج: التي بعدها تصير أوّله بدل أن تنضمّ إلى منتج آخر.
  const remove = (id) =>
    setDrafts((list) => {
      const i = list.findIndex((d) => d.id === id);
      const next = list.filter((d) => d.id !== id);
      if (i >= 0 && !list[i].joined && next[i]?.joined) next[i] = { ...next[i], joined: false };
      return next;
    });

  const groups = groupDrafts(drafts, count);
  const nameOf = (g) => g.lead.name.trim() || `موديل ${g.number}`;

  const publish = async () => {
    if (groups.some((g) => isBadPrice(g.lead.price))) return setError('السعر أرقام فقط، مثل 4500');
    const unnamed = groups.find((g) => g.drafts.length > 1 && g.drafts.some((d) => !d.color.trim()));
    if (unnamed) return setError(`اكتب لون كل صورة من «${nameOf(unnamed)}»`);

    setBusy(true);
    setError('');
    try {
      const batch = writeBatch(db);
      groups.forEach((g, i) => {
        batch.set(doc(looksRef(), g.lead.id), {
          ...lookDocument({
            name: nameOf(g),
            category: category.trim(),
            price: g.lead.price,
            sizes: splitList(sizes),
            figures: g.drafts.map((d) => ({ ...d.figure, color: d.color })),
            order: order + i,
          }),
          updatedAt: serverTimestamp(),
        });
      });
      await batch.commit();
      onClose();
    } catch (err) {
      console.error(err);
      setError(`تعذّر النشر: ${err.message}`);
      setBusy(false);
    }
    return undefined;
  };

  return (
    <div className="space-y-4">
      <div className="flex items-center justify-between">
        <h1 className="text-xl font-bold text-ink">رفع موديلات</h1>
        <button type="button" onClick={onClose} className="text-sm text-muted underline">
          رجوع دون نشر
        </button>
      </div>
      <p className="text-xs leading-relaxed text-muted">
        اختر صورة أو عدّة صور بخلفية شفافة أو بيضاء أو «مربعات». كل صورة منتج مستقل، وإن كانت لنفس
        المنتج بلون آخر فاضغط «لون آخر للسابق».
      </p>

      <label className="grid cursor-pointer place-items-center rounded-lg border-2 border-dashed border-ink/20 bg-white p-6 text-sm text-ink hover:border-ink/50">
        <Upload size={22} className="mb-1" />
        اختر الصور
        <input type="file" accept="image/*" multiple className="sr-only" onChange={pick} disabled={busy} />
      </label>

      {status && <p className="text-sm text-ink" role="status">{status}</p>}
      {error && <p className="whitespace-pre-line rounded bg-red-50 p-3 text-sm text-red-700" role="alert">{error}</p>}

      {drafts.length > 0 && (
        <>
          <div className="grid gap-3 sm:grid-cols-2">
            <input className={input} value={category} onChange={(e) => setCategory(e.target.value)} placeholder="الفئة للكل (اختياري)" />
            <input className={input} value={sizes} onChange={(e) => setSizes(e.target.value)} placeholder="المقاسات للكل (اختياري): 38، 40" />
          </div>

          <ul className="space-y-3">
            {groups.map((g) => (
              <li key={g.lead.id} className="space-y-2 rounded-lg bg-white p-2 shadow-sm">
                {g.drafts.map((d, k) => (
                  <div key={d.id} className={`flex items-center gap-3 ${k ? 'border-t border-ink/10 pt-2' : ''}`}>
                    <img src={optimizedImage(d.figure.url, 160)} alt="" className="h-24 w-14 shrink-0 rounded bg-ivory object-contain" />
                    <div className="min-w-0 flex-1 space-y-2">
                      {k === 0 ? (
                        <>
                          <input
                            className={input}
                            value={d.name}
                            placeholder={`موديل ${g.number}`}
                            aria-label="اسم الموديل"
                            onChange={(e) => set(d.id, { name: e.target.value })}
                          />
                          <input
                            className={input}
                            value={d.price}
                            placeholder="السعر (د.ج)"
                            aria-label="سعر الموديل"
                            inputMode="numeric"
                            onChange={(e) => set(d.id, { price: e.target.value })}
                          />
                        </>
                      ) : (
                        <p className="text-xs text-muted">لون آخر من «{nameOf(g)}»</p>
                      )}
                      <input
                        className={input}
                        value={d.color}
                        placeholder={g.drafts.length > 1 ? 'اللون' : 'اللون (اختياري)'}
                        aria-label="لون الصورة"
                        onChange={(e) => set(d.id, { color: e.target.value })}
                      />
                      {drafts[0].id !== d.id && (
                        <button
                          type="button"
                          className="text-xs text-ink underline underline-offset-4"
                          onClick={() => set(d.id, { joined: !d.joined })}
                        >
                          {d.joined ? 'فصلها كمنتج مستقل' : 'لون آخر للسابق'}
                        </button>
                      )}
                    </div>
                    <button type="button" aria-label="إزالة" className="p-2 text-red-600" onClick={() => remove(d.id)}>
                      <Trash2 size={16} />
                    </button>
                  </div>
                ))}
              </li>
            ))}
          </ul>

          <button
            type="button"
            onClick={publish}
            disabled={busy}
            className="min-h-12 w-full rounded bg-ink text-sm font-bold text-white disabled:opacity-50"
          >
            نشر {groups.length} {groups.length === 1 ? 'منتج' : 'منتجات'}
          </button>
        </>
      )}
    </div>
  );
}
