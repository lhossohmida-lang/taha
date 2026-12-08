/**
 * إزالة الخلفية الفاتحة وتقطيع «ورقة الوقفات» إلى قوامات منفصلة.
 *
 * مولّدات الصور تُخرج كثيراً خلفية «مربعات الشفافية» مرسومة داخل الصورة نفسها،
 * أو خلفية بيضاء. العرض يحتاج قواماً بلا خلفية.
 *
 * دوالّ صِرفة على {data, width, height} (شكل ImageData) حتى تُختبر خارج المتصفح.
 * البكسلات الباقية لا يُغيَّر لونها — فقط حافة رفيعة تُنعَّم.
 */

const LIGHT = 160; // أدنى سطوع لخلفية نقبل إزالتها
const NEUTRAL = 24; // أقصى تشبّع لخلفية رمادية/بيضاء

const lum = (d, i) => (d[i] * 3 + d[i + 1] * 6 + d[i + 2]) / 10;
const chroma = (d, i) =>
  Math.max(d[i], d[i + 1], d[i + 2]) - Math.min(d[i], d[i + 1], d[i + 2]);

/** هل الصورة شفافة أصلاً؟ */
export function hasTransparency({ data, width, height }) {
  let clear = 0;
  for (let i = 3; i < data.length; i += 4) if (data[i] < 16) clear += 1;
  return clear > width * height * 0.02;
}

/**
 * يقرأ حافة الصورة ويصف الخلفية، أو null إن لم تكن فاتحة ومحايدة
 * (خلفية داكنة أو ملوّنة لا نستطيع إزالتها دون إتلاف المنتج).
 */
export function detectBackground({ data, width, height }) {
  const samples = [];
  const take = (x, y) => {
    const i = (y * width + x) * 4;
    samples.push({ l: lum(data, i), c: chroma(data, i) });
  };
  for (let x = 0; x < width; x += 1) {
    take(x, 0);
    take(x, height - 1);
  }
  for (let y = 0; y < height; y += 1) {
    take(0, y);
    take(width - 1, y);
  }

  const light = samples.filter((s) => s.l >= LIGHT && s.c <= NEUTRAL);
  if (light.length < samples.length * 0.7) return null;

  const levels = light.map((s) => s.l).sort((a, b) => a - b);
  const at = (list, f) => list[Math.min(list.length - 1, Math.floor(list.length * f))];
  const min = at(levels, 0.02);
  const max = levels[levels.length - 1];
  // مستويان متباعدان = مربعات شفافية.
  const checker = max - min > 18;
  if (!checker) return { min, max, checker };

  // المربعات المرسومة رمادية تماماً؛ نقيس كم هي محايدة وكم مستوى الفاتح منها،
  // حتى نفرّق المربع الفاتح عن قطعة بيضاء من المنتج (حذاء أبيض مثلاً).
  const split = (min + max) / 2;
  const chromas = light.map((s) => s.c).sort((a, b) => a - b);
  const neutral = Math.min(NEUTRAL, Math.max(4, at(chromas, 0.98) + 2));
  const brights = levels.filter((l) => l >= split);
  const bright = at(brights, 0.1) - 4;
  return { min, max, checker, neutral, bright, cell: checkerCell(data, width, height, split) };
}

/** طول ضلع المربع: وسيط أطوال التتابعات على الحافة العليا والسفلى. */
function checkerCell(data, width, height, split) {
  const runs = [];
  for (const y of [0, 1, height - 2, height - 1]) {
    let prev = null;
    let n = 0;
    for (let x = 0; x < width; x += 1) {
      const on = lum(data, (y * width + x) * 4) >= split;
      if (on === prev) n += 1;
      else {
        if (prev !== null && n >= 3) runs.push(n);
        prev = on;
        n = 1;
      }
    }
  }
  if (!runs.length) return 16;
  runs.sort((a, b) => a - b);
  return Math.max(4, Math.min(64, runs[Math.floor(runs.length / 2)]));
}

/**
 * في خلفية المربعات: البكسل الفاتح خلفيةٌ فقط إن كان داخل مربع فاتح، أي في
 * تتابع فاتح (أفقي أو عمودي) لا يتجاوز مربعاً واحداً ويلاصق مربعاً أغمق. قطعة
 * بيضاء من المنتج (حذاء أبيض) أطول من مربع فتبقى.
 */
function keepWhiteParts(like, image, bg) {
  const { data, width, height } = image;
  const bright = (p) => like[p] && lum(data, p * 4) >= bg.bright;
  const darker = (p) => like[p] && lum(data, p * 4) < bg.bright;
  const reach = Math.round(bg.cell * 1.5) + 2;
  const inSquare = new Uint8Array(width * height);

  const scan = (count, length, at) => {
    for (let line = 0; line < count; line += 1) {
      let i = 0;
      while (i < length) {
        if (!bright(at(line, i))) {
          i += 1;
          continue;
        }
        let j = i;
        while (j < length && bright(at(line, j))) j += 1;
        // طرف واحد على الأقل مربع أغمق؛ الطرف الآخر قد يكون حافة المنتج الملوّنة.
        const before = i === 0 || darker(at(line, i - 1));
        const after = j === length || darker(at(line, j));
        if ((before || after) && j - i <= reach) for (let k = i; k < j; k += 1) inSquare[at(line, k)] = 1;
        i = j;
      }
    }
  };
  scan(height, width, (y, x) => y * width + x);
  scan(width, height, (x, y) => y * width + x);

  for (let p = 0; p < like.length; p += 1) if (bright(p) && !inSquare[p]) like[p] = 0;
}

/** نافذة مربّعة على قناع 0/1: all=true تآكل، all=false تمدّد. */
function boxFilter(mask, width, height, r, all) {
  const pass = (src, count, length, at) => {
    const out = new Uint8Array(src.length);
    for (let line = 0; line < count; line += 1) {
      let ones = 0;
      for (let k = 0; k < Math.min(r, length); k += 1) ones += src[at(line, k)];
      for (let i = 0; i < length; i += 1) {
        if (i + r < length) ones += src[at(line, i + r)];
        if (i - r - 1 >= 0) ones -= src[at(line, i - r - 1)];
        const size = Math.min(length - 1, i + r) - Math.max(0, i - r) + 1;
        out[at(line, i)] = all ? (ones === size ? 1 : 0) : ones > 0 ? 1 : 0;
      }
    }
    return out;
  };
  const rows = pass(mask, height, width, (y, x) => y * width + x);
  return pass(rows, width, height, (x, y) => y * width + x);
}

/**
 * بقايا مربعات فاتحة ملتصقة بقطعة بيضاء من المنتج: أشرطة رفيعة على الحافة.
 * نزيل الفاتح المحايد الذي لا يتّسع لنافذة صغيرة داخل القوام (فتح مورفولوجي).
 */
function trimSquareBits(data, width, height, bg) {
  const total = width * height;
  const r = Math.max(2, Math.round(bg.cell / 4));
  const solid = new Uint8Array(total);
  for (let p = 0; p < total; p += 1) solid[p] = data[p * 4 + 3] ? 1 : 0;
  const opened = boxFilter(boxFilter(solid, width, height, r, true), width, height, r, false);
  for (let p = 0; p < total; p += 1) {
    const i = p * 4;
    if (solid[p] && !opened[p] && chroma(data, i) <= bg.neutral && lum(data, i) >= bg.bright) {
      data[i + 3] = 0;
    }
  }
}

/** يُرجع قناع الخلفية (1 = خلفية). */
function backgroundMask(image, bg, tolerance) {
  const { data, width, height } = image;
  const total = width * height;
  const low = bg.min - tolerance;
  const neutral = bg.neutral ?? NEUTRAL;
  const like = new Uint8Array(total);
  for (let p = 0; p < total; p += 1) {
    const i = p * 4;
    if (chroma(data, i) <= neutral && lum(data, i) >= low) like[p] = 1;
  }
  if (bg.checker) keepWhiteParts(like, image, bg);

  const out = new Uint8Array(total);
  const queue = new Int32Array(total);
  const seen = new Uint8Array(total);

  /** مكوّن متّصل يبدأ من start؛ يُرجع عدد بكسلاته في queue. */
  const grow = (start) => {
    let head = 0;
    let tail = 0;
    queue[tail++] = start;
    seen[start] = 1;
    while (head < tail) {
      const p = queue[head++];
      const x = p % width;
      const visit = (q) => {
        if (like[q] && !seen[q]) {
          seen[q] = 1;
          queue[tail++] = q;
        }
      };
      if (x > 0) visit(p - 1);
      if (x < width - 1) visit(p + 1);
      if (p >= width) visit(p - width);
      if (p < total - width) visit(p + width);
    }
    return tail;
  };

  // 1) كل ما يتّصل بحافة الصورة.
  const border = [];
  for (let x = 0; x < width; x += 1) border.push(x, total - width + x);
  for (let y = 0; y < height; y += 1) border.push(y * width, y * width + width - 1);
  for (const p of border) {
    if (!like[p] || seen[p]) continue;
    const n = grow(p);
    for (let k = 0; k < n; k += 1) out[queue[k]] = 1;
  }

  // 2) فجوات محصورة (بين الذراع والجسم). نشترط توقيع الخلفية حتى لا نثقب
  //    قطعة بيضاء من المنتج: مربعات = المستويان معاً، سادة = لون مطابق تماماً.
  const minHole = Math.max(60, Math.round(total * 0.00008));
  const split = (bg.min + bg.max) / 2;
  for (let p = 0; p < total; p += 1) {
    if (!like[p] || seen[p]) continue;
    const n = grow(p);
    if (n < minHole) continue;
    let dark = 0;
    let sum = 0;
    for (let k = 0; k < n; k += 1) {
      const l = lum(data, queue[k] * 4);
      if (l < split) dark += 1;
      sum += l;
    }
    const isHole = bg.checker
      ? dark > n * 0.12 && dark < n * 0.88
      : Math.abs(sum / n - bg.max) < 4;
    if (isHole) for (let k = 0; k < n; k += 1) out[queue[k]] = 1;
  }

  return out;
}

/**
 * يجعل الخلفية شفافة. يُرجع صورة جديدة، أو null إن كانت الخلفية معقّدة.
 */
export function removeBackground(image, { tolerance = 16 } = {}) {
  const bg = detectBackground(image);
  if (!bg) return null;

  const { width, height } = image;
  const total = width * height;
  const data = new Uint8ClampedArray(image.data);
  const mask = backgroundMask(image, bg, tolerance);

  for (let p = 0; p < total; p += 1) if (mask[p]) data[p * 4 + 3] = 0;
  if (bg.checker) trimSquareBits(data, width, height, bg);

  const touchesClear = (p) => {
    const x = p % width;
    return (
      (x > 0 && data[(p - 1) * 4 + 3] === 0) ||
      (x < width - 1 && data[(p + 1) * 4 + 3] === 0) ||
      (p >= width && data[(p - width) * 4 + 3] === 0) ||
      (p < total - width && data[(p + width) * 4 + 3] === 0)
    );
  };

  // هالة فاتحة حول القوام: نقشر طبقة واحدة منها فقط.
  const halo = [];
  for (let p = 0; p < total; p += 1) {
    const i = p * 4;
    if (data[i + 3] === 0 || !touchesClear(p)) continue;
    if (chroma(data, i) <= NEUTRAL * 1.6 && lum(data, i) >= bg.min - tolerance * 4) halo.push(p);
  }
  for (const p of halo) data[p * 4 + 3] = 0;

  // تنعيم الحافة.
  const edge = [];
  for (let p = 0; p < total; p += 1) {
    if (data[p * 4 + 3] !== 0 && touchesClear(p)) edge.push(p);
  }
  for (const p of edge) data[p * 4 + 3] = 170;

  return { data, width, height };
}

/** المكوّنات المتّصلة غير الشفافة (جوار ثماني). */
function components({ data, width, height }) {
  const total = width * height;
  const label = new Int32Array(total);
  const queue = new Int32Array(total);
  const list = [];

  for (let start = 0; start < total; start += 1) {
    if (label[start] || data[start * 4 + 3] < 24) continue;
    const id = list.length + 1;
    let head = 0;
    let tail = 0;
    let x0 = width;
    let y0 = height;
    let x1 = 0;
    let y1 = 0;
    label[start] = id;
    queue[tail++] = start;
    while (head < tail) {
      const p = queue[head++];
      const x = p % width;
      const y = (p - x) / width;
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
      for (let dy = -1; dy <= 1; dy += 1) {
        const ny = y + dy;
        if (ny < 0 || ny >= height) continue;
        for (let dx = -1; dx <= 1; dx += 1) {
          const nx = x + dx;
          if (nx < 0 || nx >= width) continue;
          const q = ny * width + nx;
          if (!label[q] && data[q * 4 + 3] >= 24) {
            label[q] = id;
            queue[tail++] = q;
          }
        }
      }
    }
    list.push({ id, area: tail, x0, y0, x1, y1 });
  }
  return { label, list };
}

/** المسافة بين مستطيلين (0 إن تداخلا). */
const gap = (a, b) =>
  Math.max(0, a.x0 - b.x1, b.x0 - a.x1) + Math.max(0, a.y0 - b.y1, b.y0 - a.y1);

/**
 * يقطّع صورة شفافة إلى قوامات مقصوصة على حدودها، مرتّبة صفّاً صفّاً من اليسار.
 * صورة فيها قوام واحد تُرجع قواماً واحداً مقصوصاً.
 */
export function splitFigures(image) {
  const { data, width, height } = image;
  const { label, list } = components(image);
  if (!list.length) return [];

  const maxArea = Math.max(...list.map((c) => c.area));
  const maxHeight = Math.max(...list.map((c) => c.y1 - c.y0 + 1));
  const isFigure = (c) => c.area >= maxArea * 0.2 && c.y1 - c.y0 + 1 >= maxHeight * 0.45;

  const figures = list.filter(isFigure).map((c) => ({ ...c, ids: new Set([c.id]) }));
  const reach = Math.max(width, height) * 0.02;
  for (const c of list) {
    if (isFigure(c) || c.area < 12) continue;
    // قطعة منفصلة قريبة (قرط، طرف حذاء) تُلحق بأقرب قوام؛ البعيدة ضجيج.
    let best = null;
    for (const f of figures) {
      const d = gap(c, f);
      if (d <= reach && (!best || d < best.d)) best = { f, d };
    }
    if (!best) continue;
    const f = best.f;
    f.ids.add(c.id);
    f.x0 = Math.min(f.x0, c.x0);
    f.y0 = Math.min(f.y0, c.y0);
    f.x1 = Math.max(f.x1, c.x1);
    f.y1 = Math.max(f.y1, c.y1);
  }

  // ترتيب القراءة: صفوف ثم من اليسار.
  figures.sort((a, b) => a.y0 + a.y1 - (b.y0 + b.y1));
  const rows = [];
  for (const f of figures) {
    const row = rows[rows.length - 1];
    if (row && (f.y0 + f.y1) / 2 <= row.bottom) row.items.push(f);
    else rows.push({ bottom: f.y1, items: [f] });
  }

  return rows
    .flatMap((r) => r.items.sort((a, b) => a.x0 - b.x0))
    .map((f) => {
      const w = f.x1 - f.x0 + 1;
      const h = f.y1 - f.y0 + 1;
      const out = new Uint8ClampedArray(w * h * 4);
      for (let y = 0; y < h; y += 1) {
        for (let x = 0; x < w; x += 1) {
          const p = (y + f.y0) * width + x + f.x0;
          if (!f.ids.has(label[p])) continue;
          const to = (y * w + x) * 4;
          out[to] = data[p * 4];
          out[to + 1] = data[p * 4 + 1];
          out[to + 2] = data[p * 4 + 2];
          out[to + 3] = data[p * 4 + 3];
        }
      }
      return { data: out, width: w, height: h };
    });
}
