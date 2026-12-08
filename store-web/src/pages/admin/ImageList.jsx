import { ArrowLeft, ArrowRight, RotateCw, Trash2, Upload } from 'lucide-react';
import { useState } from 'react';
import { optimizedImage } from '../../lib/catalog';
import { rotateImage } from '../../lib/images';

const CHECKER = {
  backgroundImage:
    'repeating-conic-gradient(#e9eef3 0% 25%, #fff 0% 50%)',
  backgroundSize: '16px 16px',
};

/**
 * قائمة صور بلا حدّ: رفع عدّة ملفات، ترتيب، تدوير، حذف.
 * [upload] يستقبل ملفاً ويُرجع مصفوفة عناصر جديدة.
 */
export default function ImageList({ items, onChange, upload, srcOf, withUrl, onBusy, addLabel, extra }) {
  const [status, setStatus] = useState('');
  const [error, setError] = useState('');

  const run = async (work) => {
    setError('');
    onBusy(1);
    try {
      await work();
    } catch (e) {
      console.error(e);
      setError(e.message || 'حدث خطأ');
    } finally {
      setStatus('');
      onBusy(-1);
    }
  };

  const pick = (e) => {
    const files = [...e.target.files];
    e.target.value = '';
    if (!files.length) return;
    run(async () => {
      const failed = [];
      for (let i = 0; i < files.length; i += 1) {
        const label = `${i + 1}/${files.length}`;
        setStatus(`${label} جارٍ الرفع…`);
        try {
          const added = await upload(files[i], (s) => setStatus(`${label} ${s}`));
          onChange((list) => [...list, ...added]);
        } catch (err) {
          failed.push(`${files[i].name}: ${err.message}`);
        }
      }
      if (failed.length) throw new Error(failed.join('\n'));
    });
  };

  const move = (index, delta) =>
    onChange((list) => {
      const to = index + delta;
      if (to < 0 || to >= list.length) return list;
      const next = [...list];
      [next[index], next[to]] = [next[to], next[index]];
      return next;
    });

  const rotate = (index) =>
    run(async () => {
      setStatus('جارٍ التدوير…');
      const item = items[index];
      const turned = await rotateImage(srcOf(item));
      onChange((list) => list.map((x) => (x === item ? withUrl(item, turned) : x)));
    });

  const button = 'grid h-9 flex-1 place-items-center text-muted hover:text-ink';

  return (
    <div>
      <div className="grid grid-cols-3 gap-2 sm:grid-cols-4 md:grid-cols-6">
        {items.map((item, i) => (
          <figure key={`${srcOf(item)}-${i}`} className="overflow-hidden rounded border border-ink/10 bg-white">
            <div className="relative aspect-[3/4]" style={CHECKER}>
              <img
                src={optimizedImage(srcOf(item), 300)}
                alt={`صورة ${i + 1}`}
                loading="lazy"
                className="h-full w-full object-contain"
              />
              <span className="absolute start-1 top-1 rounded bg-black/60 px-1.5 text-[11px] text-white">
                {i + 1}
              </span>
            </div>
            <div className="flex">
              <button type="button" className={button} onClick={() => move(i, -1)} aria-label="تقديم">
                <ArrowRight size={15} />
              </button>
              <button type="button" className={button} onClick={() => move(i, 1)} aria-label="تأخير">
                <ArrowLeft size={15} />
              </button>
              <button type="button" className={button} onClick={() => rotate(i)} aria-label="تدوير">
                <RotateCw size={15} />
              </button>
              <button
                type="button"
                className={`${button} !text-red-600`}
                onClick={() => onChange((list) => list.filter((_, k) => k !== i))}
                aria-label="حذف"
              >
                <Trash2 size={15} />
              </button>
            </div>
            {extra?.(item, i)}
          </figure>
        ))}

        <label className="grid aspect-[3/4] cursor-pointer place-items-center rounded border-2 border-dashed border-ink/20 bg-white p-2 text-center text-xs text-muted hover:border-ink/50">
          <span>
            <Upload size={20} className="mx-auto mb-1" />
            {addLabel}
          </span>
          <input type="file" accept="image/*" multiple className="sr-only" onChange={pick} />
        </label>
      </div>
      {status && <p className="mt-2 text-sm text-ink" role="status">{status}</p>}
      {error && <p className="mt-2 whitespace-pre-line text-sm text-red-600" role="alert">{error}</p>}
    </div>
  );
}
