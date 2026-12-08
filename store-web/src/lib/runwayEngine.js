/**
 * محرك «منصة العرض». رقم واحد p يقود كل شيء: القوامات، العمود الجانبي، ورقم
 * الإطلالة. القيم والتوقيتات منقولة حرفياً من مواصفة التصميم.
 */

// محطات العمق من d = -1 (يخرج خلف العمود) إلى d = 5 (يصل من الضباب).
const KX = [1.2, 0.744, 0.496, 0.346, 0.235, 0.15, 0.085];
const KF = [1.14, 0.89, 0.777, 0.704, 0.651, 0.616, 0.59];
const KH = [1.18, 0.832, 0.574, 0.436, 0.334, 0.258, 0.19];
const KB = [0, 0, 1.5, 4, 8, 12, 17];
const KO = [1, 1, 1, 1, 0.86, 0.5, 0];

export const wrap = (x, n) => ((x % n) + n) % n;
const clamp = (x, a, b) => Math.min(b, Math.max(a, x));

/** عمق المكان i حين يكون الموضع p، في المجال (-1, n-1]. */
export function depthOf(i, p, n) {
  let d = wrap(i - p, n);
  if (d > n - 1) d -= n;
  return d;
}

/** كم بطاقة انزلق العمود عند الموضع p. */
export function cardOffset(p, starts, total) {
  const n = starts.length;
  const index = (a) => Math.floor(a / n) * total + starts[wrap(a, n)];
  const a = Math.floor(p);
  return index(a) + (index(a + 1) - index(a)) * (p - a);
}

// بعد أن تلمس الزبونة العرض ينتظر الانتقال التلقائي هذه المدة.
const IDLE_AFTER_TOUCH = 6000;
// ضغطة ثانية قبل هذه المدة = ضغطتان (طلب سريع)؛ وإلا فضغطة تفتح المنتج.
const DOUBLE_TAP = 300;

export function startRunway({
  stage,
  rail,
  ring,
  roll,
  starts,
  position,
  onFront,
  onOpen,
  onTap,
  controls,
  autoplay = 0,
}) {
  const models = [...stage.querySelectorAll('.m')];
  const cards = [...rail.querySelectorAll('.card')];
  const N = models.length;
  const total = cards.length;
  const calm = window.matchMedia('(prefers-reduced-motion:reduce)').matches;
  const people = models.map((e) => ({ e, img: e.querySelector('img'), f: '', o: '' }));

  let W = 0;
  let H = 0;
  let base = 0;
  let cardS = 0;
  let side = false;
  let dirty = true;
  let p = position.current;
  let target = Math.round(p);
  let last = 0;
  let raf = 0;
  let front = -1;
  let mx = 0;
  let my = 0;
  let cx = 0;
  let cy = 0;
  let down = false;
  let sx = 0;
  let st = 0;
  let moved = 0;
  let wheelT = 0;
  let tap = null; // آخر ضغطة على عارضة: {i, t}
  let tapT = 0; // مؤقّت فتح المنتج بعد ضغطة واحدة
  let quietUntil = 0; // لا انتقال تلقائي قبل هذه اللحظة
  const touched = () => {
    quietUntil = performance.now() + IDLE_AFTER_TOUCH;
  };

  function size() {
    W = stage.clientWidth;
    H = stage.clientHeight;
    base = H * 1.2;
    side = window.innerWidth <= 820;
    people.forEach((m) => {
      m.e.style.width = `${base * (Number(m.e.dataset.ratio) || 0.4)}px`;
      m.e.style.height = `${base}px`;
    });
    cardS = side ? 160 : rail.clientHeight / 3;
    cards.forEach((c) => {
      c.style.height = side ? '100%' : `${cardS}px`;
    });
    dirty = true;
  }

  function paint() {
    people.forEach((m, i) => {
      const d = depthOf(i, p, N);
      const k = clamp(d + 1, 0, 6);
      const a = Math.floor(k);
      const b = Math.min(6, a + 1);
      const t = k - a;
      const mix = (A) => A[a] + (A[b] - A[a]) * t;
      // الصورة تُحمَّل حين يقترب مكانها من الظهور فقط.
      if (d < 5.5 && m.img.dataset.src) {
        m.img.src = m.img.dataset.src;
        delete m.img.dataset.src;
      }
      const h = mix(KH) * H;
      const s = h / base;
      const w = h * (Number(m.e.dataset.ratio) || 0.4);
      const x = mix(KX) * W - w / 2;
      const y = mix(KF) * H - h;
      m.e.style.transform = `translate3d(${x.toFixed(1)}px,${y.toFixed(1)}px,0) scale(${s.toFixed(4)})`;
      // التمويه مقسوم على المقياس ليبدو ثابتاً على الشاشة.
      const f = mix(KB) / s;
      const fs = f < 0.2 ? 'none' : `blur(${f.toFixed(1)}px)`;
      const o = mix(KO).toFixed(3);
      if (fs !== m.f) {
        m.f = fs;
        m.e.style.filter = fs;
      }
      if (o !== m.o) {
        m.o = o;
        m.e.style.opacity = o;
        m.e.style.visibility = o === '0.000' ? 'hidden' : '';
      }
      m.e.style.zIndex = 100 - Math.round(d * 10);
    });

    const all = cardS * total;
    const offset = cardOffset(p, starts, total) * cardS;
    cards.forEach((c, i) => {
      let y = wrap(i * cardS - offset, all);
      if (y > all - cardS) y -= all;
      c.style.transform = side
        ? `translate3d(${y.toFixed(1)}px,0,0)`
        : `translate3d(0,${y.toFixed(1)}px,0)`;
    });

    roll.style.transform = `translate3d(0,${(-wrap(p, N) * roll.firstChild.offsetHeight).toFixed(1)}px,0)`;

    const now = wrap(Math.round(p), N);
    if (now !== front) {
      front = now;
      onFront(now);
    }
  }

  function frame(now) {
    const dt = Math.min(50, now - last) || 16;
    last = now;
    const was = p;
    if (calm) p = target;
    else p += (target - p) * (1 - Math.exp(-dt * 0.0072));
    if (Math.abs(target - p) < 0.0004) p = target;
    position.current = p;
    if (p !== was || dirty) {
      dirty = false;
      paint();
    }
    cx += (mx - cx) * 0.32;
    cy += (my - cy) * 0.32;
    ring.style.transform = `translate3d(${cx.toFixed(1)}px,${cy.toFixed(1)}px,0)`;
    raf = requestAnimationFrame(frame);
  }

  const pull = () => Math.max(150, W * 0.2);

  const onEnter = (e) => {
    if (e.pointerType === 'mouse') ring.classList.add('show');
  };
  const onLeave = () => ring.classList.remove('show');
  const onMove = (e) => {
    const r = stage.getBoundingClientRect();
    mx = e.clientX - r.left;
    my = e.clientY - r.top;
    if (!down) return;
    const dx = e.clientX - sx;
    moved = Math.max(moved, Math.abs(dx));
    target = st + dx / pull();
  };
  const onDown = (e) => {
    touched();
    if (e.target.closest('a, button')) return;
    down = true;
    sx = e.clientX;
    st = target;
    moved = 0;
    stage.setPointerCapture(e.pointerId);
    ring.classList.add('drag');
  };
  const onRelease = (e) => {
    if (!down) return;
    down = false;
    ring.classList.remove('drag');
    if (moved < 6) {
      const hit = document
        .elementsFromPoint(e.clientX, e.clientY)
        .find((x) => x.classList && x.classList.contains('m'));
      // ضغطتان متتاليتان: طلب سريع للعارضة التي ضُغطت أولاً (وقد تقدّمت للأمام).
      const now = performance.now();
      clearTimeout(tapT);
      if (tap && now - tap.t < DOUBLE_TAP) {
        const i = tap.i;
        tap = null;
        onOpen?.(i);
        return;
      }
      tap = hit ? { i: Number(hit.dataset.i), t: now } : null;
      if (hit) {
        // ضغطة واحدة: صفحة المنتج، إن لم تتبعها ضغطة ثانية.
        const i = tap.i;
        tapT = setTimeout(() => {
          tap = null;
          onTap?.(i);
        }, DOUBLE_TAP);
        const d = Math.round(wrap(Number(hit.dataset.i) - target, N));
        if (d > 0 && d < N) target = Math.round(target) + d;
      }
    } else target = Math.round(target);
  };
  const onWheel = (e) => {
    e.preventDefault();
    touched();
    target += clamp(e.deltaY + e.deltaX, -120, 120) / 420;
    clearTimeout(wheelT);
    wheelT = setTimeout(() => {
      target = Math.round(target);
    }, 150);
  };
  const onKey = (e) => {
    // الكتابة في حقل أو لوحة مفتوحة لا تحرّك المنصة.
    if (e.target.closest?.('input, textarea, select') || document.querySelector('[aria-modal="true"]')) return;
    if (e.key === 'Enter' && e.target === stage) {
      e.preventDefault();
      onOpen?.(wrap(Math.round(target), N));
      return;
    }
    if (e.key === 'ArrowRight' || e.key === 'ArrowDown') {
      e.preventDefault();
      touched();
      target = Math.round(target) + 1;
    }
    if (e.key === 'ArrowLeft' || e.key === 'ArrowUp') {
      e.preventDefault();
      touched();
      target = Math.round(target) - 1;
    }
  };
  /** قوام بلا أبعاد محفوظة: نقرأ نسبته حين يصل. */
  const onImage = (e) => {
    const m = e.target.closest('.m');
    if (!m || m.dataset.ratio || !e.target.naturalHeight) return;
    m.dataset.ratio = e.target.naturalWidth / e.target.naturalHeight;
    size();
  };

  /**
   * الانتقال التلقائي: كل [autoplay] ثانية تتقدّم العارضات خطوة. يتوقّف حين
   * تسحب الزبونة أو تمرّر أو تضغط، وحين تكون لوحة مفتوحة أو المنصة مركّزة
   * بلوحة المفاتيح، ولمن طلب تقليل الحركة من نظامه.
   */
  const advance = () => {
    if (down || document.hidden || performance.now() < quietUntil) return;
    const focused = document.activeElement;
    // تركيز بلوحة المفاتيح فقط (الضغط بالفأرة يركّز المنصة أيضاً).
    if (stage.contains(focused) && focused.matches?.(':focus-visible')) return;
    if (document.querySelector('[aria-modal="true"]')) return;
    target = Math.round(target) + 1;
  };
  const auto = autoplay > 0 && !calm ? setInterval(advance, autoplay * 1000) : 0;

  stage.addEventListener('pointerenter', onEnter);
  rail.addEventListener('pointerdown', touched);
  stage.addEventListener('pointerleave', onLeave);
  stage.addEventListener('pointermove', onMove);
  stage.addEventListener('pointerdown', onDown);
  stage.addEventListener('pointerup', onRelease);
  stage.addEventListener('pointercancel', onRelease);
  stage.addEventListener('wheel', onWheel, { passive: false });
  stage.addEventListener('load', onImage, true);
  window.addEventListener('keydown', onKey);
  const observer = new ResizeObserver(size);
  observer.observe(stage);
  observer.observe(rail);

  size();
  paint();
  raf = requestAnimationFrame(frame);
  // تغيّرت نسبة قوام (لون آخر): نعيد حساب الأحجام.
  if (controls) controls.current = { refresh: size };

  return () => {
    cancelAnimationFrame(raf);
    clearTimeout(wheelT);
    clearTimeout(tapT);
    clearInterval(auto);
    rail.removeEventListener('pointerdown', touched);
    observer.disconnect();
    stage.removeEventListener('pointerenter', onEnter);
    stage.removeEventListener('pointerleave', onLeave);
    stage.removeEventListener('pointermove', onMove);
    stage.removeEventListener('pointerdown', onDown);
    stage.removeEventListener('pointerup', onRelease);
    stage.removeEventListener('pointercancel', onRelease);
    stage.removeEventListener('wheel', onWheel);
    stage.removeEventListener('load', onImage, true);
    window.removeEventListener('keydown', onKey);
  };
}
