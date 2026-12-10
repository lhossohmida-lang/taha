import { doc, serverTimestamp, writeBatch } from 'firebase/firestore';
import { Trash2 } from 'lucide-react';
import { useRef, useState } from 'react';
import { db } from '../../firebase';
import { isBadPrice, lookDocument, looksRef, optimizedImage, splitList } from '../../lib/catalog';
import { uploadFigures, uploadPhoto } from '../../lib/images';
import { writeStock } from '../../lib/stock';
import { isBadQty, toQty } from '../../lib/variants';
import ImageList from './ImageList';

export const input =
  'w-full rounded border border-ink/20 bg-white px-3 py-2.5 text-base text-ink outline-none focus:border-ink';

function Section({ title, hint, children }) {
  return (
    <section className="rounded-lg bg-white p-4 shadow-sm">
      <h2 className="text-base font-bold text-ink">{title}</h2>
      {hint && <p className="mb-3 mt-1 text-xs leading-relaxed text-muted">{hint}</p>}
      {children}
    </section>
  );
}

function Field({ label, children }) {
  return (
    <label className="block">
      <span className="mb-1 block text-xs text-muted">{label}</span>
      {children}
    </label>
  );
}

/** الأزرار كما ستراها الزبونة، ليتأكّد صاحب المتجر من الفصل. */
function Chips({ text }) {
  const list = splitList(text);
  if (!list.length) return null;
  return (
    <span className="mt-2 flex flex-wrap gap-1">
      {list.map((value) => (
        <span key={value} className="rounded border border-ink/15 bg-ivory px-2 py-0.5 text-xs text-ink">
          {value}
        </span>
      ))}
    </span>
  );
}

/**
 * ألوان المنتج: لكل لون صفّ فيه اسمه وكميته والمقاسات المتوفّرة فيه.
 * كل صفّ له مفتاح ثابت (key) ترتبط به صور القوامات، فتغيير اسم اللون أو حذفه
 * لا يُبقي صورة على اسم قديم.
 */
function ColorRows({ rows, onChange }) {
  const set = (key, patch) =>
    onChange((list) => list.map((r) => (r.key === key ? { ...r, ...patch } : r)));
  const field =
    'w-full rounded border border-ink/20 bg-white px-3 py-2.5 text-base text-ink outline-none focus:border-ink';

  return (
    <div className="space-y-3">
      {rows.map((row, i) => (
        <div key={row.key} className="space-y-2 rounded-lg border border-ink/10 bg-ivory/50 p-3" data-color-row>
          <div className="flex items-end gap-2">
            <label className="block min-w-0 flex-1">
              <span className="mb-1 block text-xs text-muted">اللون {i + 1}</span>
              <input
                className={field}
                value={row.name}
                placeholder="أسود"
                aria-label={`اسم اللون ${i + 1}`}
                onChange={(e) => set(row.key, { name: e.target.value })}
              />
            </label>
            <label className="block w-24 shrink-0">
              <span className="mb-1 block text-xs text-muted">الكمية</span>
              <input
                className={field}
                value={row.qty}
                placeholder="—"
                inputMode="numeric"
                dir="ltr"
                aria-label={`كمية اللون ${i + 1}`}
                onChange={(e) => set(row.key, { qty: e.target.value })}
              />
            </label>
            <button
              type="button"
              aria-label={`حذف اللون ${i + 1}`}
              className="grid h-11 w-11 shrink-0 place-items-center rounded border border-red-200 text-red-600"
              onClick={() => onChange((list) => list.filter((r) => r.key !== row.key))}
            >
              <Trash2 size={17} />
            </button>
          </div>
          <label className="block">
            <span className="mb-1 block text-xs text-muted">المقاسات المتوفّرة في هذا اللون (افصل بفاصلة)</span>
            <input
              className={field}
              value={row.sizes}
              placeholder="38، 40، 42"
              aria-label={`مقاسات اللون ${i + 1}`}
              onChange={(e) => set(row.key, { sizes: e.target.value })}
            />
            <Chips text={row.sizes} />
          </label>
        </div>
      ))}
    </div>
  );
}

/** صفّ لون جديد فارغ. */
const blankRow = (key) => ({ key, name: '', qty: '', sizes: '' });

export default function LookEditor({ look, isNew, order, onClose }) {
  const [form, setForm] = useState({
    name: look.name || '',
    category: look.category || '',
    price: look.price ? String(look.price) : '',
    description: look.description || '',
    inStock: look.inStockFlag !== false,
    hidden: look.hidden === true,
  });
  // رقم الصفّ التالي: ثابت لا يتكرّر حتى بعد الحذف.
  const nextKey = useRef(0);
  const newKey = () => {
    nextKey.current += 1;
    return nextKey.current;
  };
  const [rows, setRows] = useState(() => {
    const saved = (look.variants || []).map((v) => ({
      key: newKey(),
      name: v.name,
      qty: v.qty === null ? '' : String(v.qty),
      sizes: v.sizes.join('، '),
    }));
    return saved.length ? saved : [blankRow(newKey())];
  });
  // كل صورة قوام تحمل colorKey = مفتاح صفّ لونها (لا اسمه)، ويُحوَّل إلى الاسم عند الحفظ.
  const [figures, setFigures] = useState(() =>
    (look.figures || []).map((f) => ({ ...f, colorKey: rows.find((r) => r.name === f.color)?.key })),
  );
  const [gallery, setGallery] = useState(look.gallery || []);
  const [pieces, setPieces] = useState(look.pieces || []);
  const [busy, setBusy] = useState(0);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState('');
  const [confirmDelete, setConfirmDelete] = useState(false);

  const onBusy = (delta) => setBusy((n) => n + delta);
  const set = (key) => (e) => {
    const value = e.target.type === 'checkbox' ? e.target.checked : e.target.value;
    setForm((f) => ({ ...f, [key]: value }));
  };
  const setPiece = (index, patch) =>
    setPieces((list) => list.map((p, i) => (i === index ? { ...p, ...patch } : p)));

  const pieceImage = async (index, e) => {
    const file = e.target.files[0];
    e.target.value = '';
    if (!file) return;
    onBusy(1);
    setError('');
    try {
      const { url } = await uploadPhoto(file);
      setPiece(index, { image: url });
    } catch (err) {
      setError(err.message);
    } finally {
      onBusy(-1);
    }
  };

  const save = async (e) => {
    e.preventDefault();
    if (!form.name.trim()) return setError('اكتب اسم الموديل');
    if ([form.price, ...pieces.map((p) => p.price)].some(isBadPrice)) {
      return setError('السعر أرقام فقط، مثل 4500');
    }
    if (!figures.length && !gallery.length) return setError('أضف صورة واحدة على الأقل');

    // صفّ فارغ تماماً (أُضيف ولم يُملأ) يُهمَل.
    const used = rows.filter((r) => r.name.trim() || r.qty.trim() || r.sizes.trim());
    const bad = used.find((r) => isBadQty(r.qty));
    if (bad) return setError(`كمية اللون «${bad.name.trim() || '؟'}» عدد صحيح فقط، مثل 5`);
    // لون واحد يمكن تركه بلا اسم (مقاسات وكمية فقط)، أما أكثر فلكل لون اسمه.
    if (used.length > 1 && used.some((r) => !r.name.trim())) return setError('اكتب اسم كل لون');
    const names = used.map((r) => r.name.trim()).filter(Boolean);
    const twice = names.find((n, i) => names.indexOf(n) !== i);
    if (twice) return setError(`اللون «${twice}» مكرّر`);

    setSaving(true);
    setError('');
    try {
      const nameOf = new Map(used.map((r) => [r.key, r.name.trim()]));
      const variants = used.map((r) => ({ name: r.name.trim(), qty: toQty(r.qty), sizes: splitList(r.sizes) }));
      const batch = writeBatch(db);
      // الكمية المكتوبة = المتبقّي الآن: وثائق المخزون تُضبط عليها في الحفظ نفسه.
      writeStock(batch, look.id, variants, look.variants || []);
      batch.set(doc(looksRef(), look.id), {
        ...lookDocument({
          name: form.name.trim(),
          category: form.category.trim(),
          price: form.price,
          description: form.description.trim(),
          variants,
          inStock: form.inStock,
          hidden: form.hidden,
          // لون الصورة = اسم صفّ لونها الآن (أو بلا لون إن حُذف صفّه).
          figures: figures.map(({ colorKey, ...figure }) => ({ ...figure, color: nameOf.get(colorKey) || '' })),
          images: gallery,
          pieces,
          order,
        }),
        updatedAt: serverTimestamp(),
      });
      await batch.commit();
      onClose();
    } catch (err) {
      console.error(err);
      setError(`تعذّر الحفظ: ${err.message}`);
      setSaving(false);
    }
    return undefined;
  };

  const remove = async () => {
    setSaving(true);
    try {
      const batch = writeBatch(db);
      writeStock(batch, look.id, [], look.variants || []);
      batch.delete(doc(looksRef(), look.id));
      await batch.commit();
      onClose();
    } catch (err) {
      setError(`تعذّر الحذف: ${err.message}`);
      setSaving(false);
    }
  };

  return (
    <form onSubmit={save} noValidate className="space-y-4">
      <div className="flex items-center justify-between">
        <h1 className="text-xl font-bold text-ink">{isNew ? 'موديل جديد' : 'تعديل الموديل'}</h1>
        <button type="button" onClick={onClose} className="text-sm text-muted underline">
          رجوع دون حفظ
        </button>
      </div>

      <Section title="المعلومات">
        <div className="mt-3 grid gap-3 sm:grid-cols-2">
          <Field label="اسم الموديل *">
            <input className={input} value={form.name} onChange={set('name')} />
          </Field>
          <Field label="السعر (د.ج) — فارغ يعني «عند الطلب»">
            <input className={input} value={form.price} onChange={set('price')} inputMode="numeric" dir="ltr" />
          </Field>
          <Field label="الفئة (تظهر أعلى الموقع)">
            <input className={input} value={form.category} onChange={set('category')} placeholder="فساتين" />
          </Field>
        </div>
        <div className="mt-3">
          <Field label="الوصف">
            <textarea className={input} rows={3} value={form.description} onChange={set('description')} />
          </Field>
        </div>
        <div className="mt-3 flex flex-wrap gap-5 text-sm text-ink">
          <label className="flex items-center gap-2">
            <input type="checkbox" checked={form.inStock} onChange={set('inStock')} className="h-5 w-5" />
            متوفّر
          </label>
          <label className="flex items-center gap-2">
            <input type="checkbox" checked={form.hidden} onChange={set('hidden')} className="h-5 w-5" />
            إخفاؤه من الموقع
          </label>
        </div>
      </Section>

      <Section
        title={`الألوان والمقاسات والكمية (${rows.filter((r) => r.name.trim()).length})`}
        hint="أضف كل لون في صفّ: اسمه وكميته والمقاسات المتوفّرة فيه. الزبونة ترى مقاسات اللون الذي تختاره فقط، واللون الذي كميته 0 يظهر «نفد». اترك الكمية فارغة إن لم تعدّها."
      >
        <ColorRows rows={rows} onChange={setRows} />
        <button
          type="button"
          className="mt-3 rounded border border-ink/20 px-4 py-2 text-sm"
          onClick={() => setRows((list) => [...list, blankRow(newKey())])}
        >
          + إضافة لون
        </button>
      </Section>

      <Section
        title={`القوامات في منصة العرض (${figures.length})`}
        hint="صور هذا المنتج كاملة بخلفية شفافة أو بيضاء أو «مربعات»، والخلفية تُزال تلقائياً. إن كان بعدّة ألوان: صورة لكل لون، واختر لون كل صورة من الألوان التي أضفتها فوق. بلا قوام لا يظهر في منصة العرض."
      >
        <ImageList
          items={figures}
          onChange={setFigures}
          upload={uploadFigures}
          srcOf={(f) => f.url}
          withUrl={(item, turned) => ({ ...item, ...turned })}
          extra={(item, i) => (
            <select
              className="w-full border-t border-ink/10 bg-white px-1 py-2 text-center text-sm outline-none focus:bg-ivory"
              value={item.colorKey ?? ''}
              aria-label={`لون الصورة ${i + 1}`}
              onChange={(e) =>
                setFigures((list) =>
                  list.map((f, k) =>
                    k === i ? { ...f, colorKey: e.target.value === '' ? undefined : Number(e.target.value) } : f,
                  ),
                )
              }
            >
              <option value="">بدون لون</option>
              {rows
                .filter((r) => r.name.trim())
                .map((r) => (
                  <option key={r.key} value={r.key}>
                    {r.name.trim()}
                  </option>
                ))}
            </select>
          )}
          onBusy={onBusy}
          addLabel="أضف قوامات"
        />
      </Section>

      <Section
        title={`صور العرض (${gallery.length})`}
        hint="أي صور للموديل كما هي، بلا حدّ لعددها. تظهر في صفحة الموديل، والأولى هي الغلاف."
      >
        <ImageList
          items={gallery}
          onChange={setGallery}
          upload={async (file) => [(await uploadPhoto(file)).url]}
          srcOf={(url) => url}
          withUrl={(_, turned) => turned.url}
          onBusy={onBusy}
          addLabel="أضف صوراً"
        />
      </Section>

      <Section
        title="قطع الإطلالة (اختياري)"
        hint="قطع تُباع منفردة مثل حقيبة أو خمار. تظهر في العمود الجانبي بدل بطاقة الموديل."
      >
        <div className="space-y-3">
          {pieces.map((piece, i) => (
            <div key={i} className="flex flex-wrap items-center gap-2 rounded border border-ink/10 p-2">
              <label className="grid h-16 w-14 cursor-pointer place-items-center overflow-hidden rounded bg-ivory text-center text-[11px] text-muted">
                {piece.image ? (
                  <img src={optimizedImage(piece.image, 160)} alt="" className="h-full w-full object-contain" />
                ) : (
                  'صورة'
                )}
                <input type="file" accept="image/*" className="sr-only" onChange={(e) => pieceImage(i, e)} />
              </label>
              <input
                className={`${input} min-w-32 flex-1`}
                value={piece.name || ''}
                placeholder="اسم القطعة"
                onChange={(e) => setPiece(i, { name: e.target.value })}
              />
              <input
                className={`${input} !w-28`}
                value={piece.price || ''}
                placeholder="السعر"
                inputMode="numeric"
                dir="ltr"
                onChange={(e) => setPiece(i, { price: e.target.value })}
              />
              <button
                type="button"
                className="px-2 text-sm text-red-600"
                onClick={() => setPieces((list) => list.filter((_, k) => k !== i))}
              >
                حذف
              </button>
            </div>
          ))}
          <button
            type="button"
            className="rounded border border-ink/20 px-4 py-2 text-sm"
            onClick={() => setPieces((list) => [...list, { name: '', price: '', image: '' }])}
          >
            + قطعة
          </button>
        </div>
      </Section>

      {error && <p className="rounded bg-red-50 p-3 text-sm text-red-700" role="alert">{error}</p>}

      <div className="sticky bottom-0 flex flex-wrap gap-2 border-t border-ink/10 bg-ivory py-3">
        <button
          type="submit"
          disabled={saving || busy > 0}
          className="min-h-12 flex-1 rounded bg-ink px-6 text-sm font-bold text-white disabled:opacity-50"
        >
          {busy > 0 ? 'انتظر انتهاء الرفع…' : saving ? 'جارٍ الحفظ…' : 'حفظ ونشر'}
        </button>
        {!isNew &&
          (confirmDelete ? (
            <button type="button" onClick={remove} className="min-h-12 rounded bg-red-600 px-5 text-sm text-white">
              تأكيد الحذف
            </button>
          ) : (
            <button
              type="button"
              onClick={() => setConfirmDelete(true)}
              className="min-h-12 rounded border border-red-300 px-5 text-sm text-red-600"
            >
              حذف الموديل
            </button>
          ))}
      </div>
    </form>
  );
}
