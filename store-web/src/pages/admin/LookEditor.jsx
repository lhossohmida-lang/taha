import { deleteDoc, doc, serverTimestamp, setDoc } from 'firebase/firestore';
import { useState } from 'react';
import { isBadPrice, lookDocument, looksRef, optimizedImage, splitList } from '../../lib/catalog';
import { uploadFigures, uploadPhoto } from '../../lib/images';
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

export default function LookEditor({ look, isNew, order, onClose }) {
  const [form, setForm] = useState({
    name: look.name || '',
    category: look.category || '',
    price: look.price ? String(look.price) : '',
    description: look.description || '',
    sizes: (look.sizes || []).join('، '),
    // ألوان بلا صورة فقط؛ ألوان الصور تُكتب تحت صورها وتُضاف عند الحفظ.
    colors: (look.colors || []).filter((c) => !(look.figures || []).some((f) => f.color === c)).join('، '),
    inStock: look.inStock !== false,
    hidden: look.hidden === true,
  });
  const [figures, setFigures] = useState(look.figures || []);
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

    setSaving(true);
    setError('');
    try {
      await setDoc(doc(looksRef(), look.id), {
        ...lookDocument({
          name: form.name.trim(),
          category: form.category.trim(),
          price: form.price,
          description: form.description.trim(),
          sizes: splitList(form.sizes),
          colors: splitList(form.colors),
          inStock: form.inStock,
          hidden: form.hidden,
          figures,
          images: gallery,
          pieces,
          order,
        }),
        updatedAt: serverTimestamp(),
      });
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
      await deleteDoc(doc(looksRef(), look.id));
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
          <Field label="المقاسات (افصل بفاصلة أو نقطة)">
            <input className={input} value={form.sizes} onChange={set('sizes')} placeholder="38، 40، 42" />
            <Chips text={form.sizes} />
          </Field>
          <Field label="ألوان أخرى بلا صورة (افصل بفاصلة أو _)">
            <input className={input} value={form.colors} onChange={set('colors')} placeholder="كحلي، بيج" />
            <Chips text={form.colors} />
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
        title={`القوامات في منصة العرض (${figures.length})`}
        hint="صور هذا المنتج كاملة بخلفية شفافة أو بيضاء أو «مربعات»، والخلفية تُزال تلقائياً. إن كان بعدّة ألوان: صورة لكل لون، واكتب اسم اللون تحتها. بلا قوام لا يظهر في منصة العرض."
      >
        <ImageList
          items={figures}
          onChange={setFigures}
          upload={uploadFigures}
          srcOf={(f) => f.url}
          withUrl={(item, turned) => ({ ...item, ...turned })}
          extra={(item, i) => (
            <input
              className="w-full border-t border-ink/10 px-2 py-1.5 text-center text-base outline-none focus:bg-ivory"
              value={item.color || ''}
              placeholder="اللون"
              aria-label={`لون الصورة ${i + 1}`}
              onChange={(e) =>
                setFigures((list) => list.map((f, k) => (k === i ? { ...f, color: e.target.value } : f)))
              }
            />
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
