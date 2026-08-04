import { useCallback, useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'framer-motion';
import { ChevronDown, Pause, Play } from 'lucide-react';
import SceneVideo from './SceneVideo';
import { SCENES } from './scenes.config';
import { EASE, prefersReducedMotion } from '../lib/motion';

/** قفل يمنع القفز أكثر من مشهد واحد لكل إيماءة. */
const SCROLL_LOCK_MS = 850;
const CROSSFADE_MS = 700;

export default function VideoScenes({ renderScene }) {
  const [index, setIndex] = useState(0);
  const [isPlaying, setIsPlaying] = useState(!prefersReducedMotion());
  const [direction, setDirection] = useState(1);

  const lockedUntil = useRef(0);
  const touchStartY = useRef(null);
  const containerRef = useRef(null);

  const go = useCallback((next, dir) => {
    const clamped = Math.max(0, Math.min(SCENES.length - 1, next));
    setDirection(dir ?? (clamped > index ? 1 : -1));
    setIndex(clamped);
  }, [index]);

  const step = useCallback(
    (delta) => {
      const now = Date.now();
      if (now < lockedUntil.current) return; // ثلاث تمريرات سريعة = خطوة واحدة
      lockedUntil.current = now + SCROLL_LOCK_MS;
      go(index + delta, delta);
    },
    [go, index],
  );

  // عجلة الفأرة
  useEffect(() => {
    const node = containerRef.current;
    if (!node) return undefined;

    const onWheel = (e) => {
      if (Math.abs(e.deltaY) < 8) return;
      e.preventDefault();
      step(e.deltaY > 0 ? 1 : -1);
    };

    node.addEventListener('wheel', onWheel, { passive: false });
    return () => node.removeEventListener('wheel', onWheel);
  }, [step]);

  // لوحة المفاتيح — مع وعي بالاتجاه RTL
  useEffect(() => {
    const onKey = (e) => {
      switch (e.key) {
        case 'ArrowDown':
        case 'PageDown':
        case ' ':
          e.preventDefault();
          step(1);
          break;
        case 'ArrowUp':
        case 'PageUp':
          e.preventDefault();
          step(-1);
          break;
        // في RTL: السهم الأيسر يتقدّم، والأيمن يرجع
        case 'ArrowLeft':
          e.preventDefault();
          step(1);
          break;
        case 'ArrowRight':
          e.preventDefault();
          step(-1);
          break;
        case 'Home':
          e.preventDefault();
          go(0, -1);
          break;
        case 'End':
          e.preventDefault();
          go(SCENES.length - 1, 1);
          break;
        default:
          break;
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [step, go]);

  // سحب باللمس
  const onTouchStart = (e) => {
    touchStartY.current = e.touches[0].clientY;
  };
  const onTouchEnd = (e) => {
    if (touchStartY.current == null) return;
    const delta = touchStartY.current - e.changedTouches[0].clientY;
    if (Math.abs(delta) > 45) step(delta > 0 ? 1 : -1);
    touchStartY.current = null;
  };

  const scene = SCENES[index];
  const progress = ((index + 1) / SCENES.length) * 100;

  return (
    <section
      ref={containerRef}
      dir="rtl"
      onTouchStart={onTouchStart}
      onTouchEnd={onTouchEnd}
      className="relative h-[100dvh] w-full overflow-hidden bg-black"
      aria-roledescription="عرض مشاهد"
      aria-label="عرض تقديمي للمتجر"
    >
      {/* الطبقات مكدّسة: النشط opacity 1 والباقي 0 → cross-fade بلا وميض أسود */}
      {SCENES.map((s, i) => (
        <div
          key={s.id}
          className="absolute inset-0 transition-opacity ease-out"
          style={{
            opacity: i === index ? 1 : 0,
            transitionDuration: `${CROSSFADE_MS}ms`,
            pointerEvents: i === index ? 'auto' : 'none',
          }}
        >
          <SceneVideo
            scene={s}
            isActive={i === index}
            isNear={Math.abs(i - index) === 1}
            isPlaying={isPlaying}
          />
        </div>
      ))}

      {/* محتوى المشهد */}
      <div className="relative z-10 flex h-full items-center justify-center px-6 pb-24 pt-20">
        <AnimatePresence mode="wait" custom={direction}>
          <motion.div
            key={scene.id}
            custom={direction}
            initial={{ opacity: 0, y: direction > 0 ? 26 : -26 }}
            animate={{ opacity: 1, y: 0 }}
            exit={{ opacity: 0, y: direction > 0 ? -18 : 18 }}
            transition={{ duration: 0.45, ease: EASE }}
            className="w-full max-w-5xl"
          >
            {renderScene(scene, index)}
          </motion.div>
        </AnimatePresence>
      </div>

      {/* نقاط جانبية للقفز المباشر */}
      <nav
        className="absolute start-4 top-1/2 z-20 -translate-y-1/2 md:start-8"
        aria-label="التنقّل بين المشاهد"
      >
        <ul className="flex flex-col gap-3">
          {SCENES.map((s, i) => (
            <li key={s.id}>
              <button
                type="button"
                onClick={() => go(i)}
                aria-label={`المشهد ${i + 1}: ${s.title}`}
                aria-current={i === index ? 'true' : undefined}
                className="group grid h-11 w-11 place-items-center"
              >
                <span
                  className={`block rounded-full transition-all duration-300 ${
                    i === index
                      ? 'h-3 w-3 bg-gold shadow-[0_0_0_4px_rgba(198,164,73,0.25)]'
                      : 'h-2 w-2 bg-white/45 group-hover:bg-white/80'
                  }`}
                />
              </button>
            </li>
          ))}
        </ul>
      </nav>

      {/* شريط تقدّم + عدّاد + تشغيل/إيقاف */}
      <div className="absolute inset-x-0 bottom-0 z-20 px-6 pb-6">
        <div className="mx-auto flex max-w-5xl items-center gap-4">
          <span className="font-display text-sm tabular-nums text-white/80">
            {String(index + 1).padStart(2, '0')} / {String(SCENES.length).padStart(2, '0')}
          </span>
          <div className="h-px flex-1 bg-white/25">
            <div
              className="h-px bg-gold transition-all duration-600 ease-out"
              style={{ width: `${progress}%` }}
            />
          </div>
          <button
            type="button"
            onClick={() => setIsPlaying((p) => !p)}
            aria-label={isPlaying ? 'إيقاف الفيديو' : 'تشغيل الفيديو'}
            className="grid h-11 w-11 place-items-center rounded-full border border-white/25 text-white/80 transition hover:border-gold hover:text-gold"
          >
            {isPlaying ? <Pause size={16} /> : <Play size={16} />}
          </button>
        </div>
      </div>

      {/* تلميح التمرير — يختفي بعد أول مشهد */}
      {index === 0 && (
        <div className="pointer-events-none absolute inset-x-0 bottom-20 z-20 flex justify-center">
          <span className="flex animate-bounce items-center gap-2 text-xs text-white/70">
            مرّري للأسفل
            <ChevronDown size={14} />
          </span>
        </div>
      )}
    </section>
  );
}
