/**
 * من الموديلات إلى «صفّ العرض» وبطاقات العمود الجانبي. دالة صِرفة.
 *
 * المنتج مكان واحد في الصفّ، وألوانه (القوامات التي لها لون) بدائل لذلك المكان
 * تتبدّل بدوران العارضة. قوام بلا لون (وقفة أخرى) مكان مستقل.
 * الصفّ يحتاج ستة أماكن على الأقل (جدول العمق)، والعمود ثماني بطاقات على
 * الأقل حتى يدور بلا فراغ — فنكرّر السلسلة عند الحاجة.
 */
/**
 * صور الموديل في الواجهة المتنقلة: قواماته غير المخفيّة، ومعها صور العرض التي
 * اختارها صاحب المحل. موديل بلا قوامات ولم يُختر له شيء بعد تظهر أول صورة عرض،
 * حتى لا يُنشر منتج ولا يُرى في الصفحة الرئيسية.
 */
export function stageFor(figures, gallery, chosen) {
  const auto = !Array.isArray(chosen) && !figures.length ? gallery.slice(0, 1) : [];
  const photos = (Array.isArray(chosen) ? chosen.filter((u) => gallery.includes(u)) : auto).map((url) => ({
    url,
    w: 0,
    h: 0,
    color: '',
    anim: /\.gif($|\?)/i.test(url),
    photo: true,
  }));
  return [...figures.filter((f) => !f.hide), ...photos];
}

const MIN_SLOTS = 6;
const MIN_CARDS = 8;

/** أماكن منتج واحد بترتيب قواماته. */
function slotsOf(look) {
  const slots = [];
  let colored = null;
  // صور الواجهة: القوامات غير المخفيّة وما اختير من صور العرض.
  (look.stage || look.figures).forEach((figure) => {
    if (!figure.color) {
      slots.push({ look, variants: [figure] });
    } else if (!colored) {
      colored = { look, variants: [figure] };
      slots.push(colored);
    } else {
      colored.variants.push(figure);
    }
  });
  return slots;
}

/** بطاقات مكان واحد: قطع الإطلالة إن وُجدت، وإلا بطاقة الموديل نفسه. */
function cardsFor(slot, index) {
  const { look } = slot;
  if (look.pieces.length) {
    return look.pieces.map((p, i) => ({
      look,
      slot: index,
      id: `${look.id}~p${i}`,
      name: p.name,
      price: Number(p.price || 0),
      image: p.image || slot.variants[0].url,
      isPiece: true,
    }));
  }
  return [{ look, slot: index, id: look.id, name: look.name, price: look.price }];
}

export function buildLineup(looks) {
  const base = looks.flatMap(slotsOf).map((slot, i) => ({ ...slot, figure: slot.variants[0], number: i + 1 }));
  if (!base.length) return { slots: [], cards: [], starts: [] };

  const baseCards = base.reduce((n, s) => n + cardsFor(s, 0).length, 0);
  const repeats = Math.max(Math.ceil(MIN_SLOTS / base.length), Math.ceil(MIN_CARDS / baseCards));

  const slots = [];
  const cards = [];
  const starts = [];
  for (let r = 0; r < repeats; r += 1) {
    base.forEach((slot) => {
      starts.push(cards.length);
      cards.push(...cardsFor(slot, slots.length));
      slots.push(slot);
    });
  }
  return { slots, cards, starts };
}
