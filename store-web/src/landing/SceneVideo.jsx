import { useEffect, useRef, useState } from 'react';
import { prefersReducedMotion } from '../lib/motion';

/**
 * طبقة فيديو مشهد واحد.
 *
 * - لا تُحمَّل إلا إذا كان المشهد نشطاً أو مجاوراً (تحميل كسول).
 * - تُشغَّل من البداية عند التنشيط، وتتوقّف فعلياً عند الخروج (لا تستهلك موارد).
 * - إن غاب الفيديو أو فشل التحميل → poster، وإن غاب → تدرّج لوني.
 * - تحترم prefers-reduced-motion: poster ثابت بلا تشغيل تلقائي.
 */
export default function SceneVideo({ scene, isActive, isNear, isPlaying }) {
  const videoRef = useRef(null);
  const [failed, setFailed] = useState(false);
  const reduced = prefersReducedMotion();

  const shouldLoad = Boolean(scene.video) && (isActive || isNear) && !failed && !reduced;

  useEffect(() => {
    const el = videoRef.current;
    if (!el) return;

    if (isActive && isPlaying && !reduced) {
      // نبدأ من الصفر حتى يبدأ المشهد من أوله في كل مرة.
      try {
        el.currentTime = 0;
      } catch {
        /* بعض المتصفّحات ترفض قبل تحميل البيانات */
      }
      const promise = el.play();
      if (promise?.catch) promise.catch(() => {});
    } else {
      el.pause();
    }
  }, [isActive, isPlaying, reduced, shouldLoad]);

  return (
    <div
      className="absolute inset-0 overflow-hidden"
      style={{ background: scene.gradient }}
      aria-hidden="true"
    >
      {scene.poster && (
        <img
          src={scene.poster}
          alt=""
          loading={isActive || isNear ? 'eager' : 'lazy'}
          decoding="async"
          className="absolute inset-0 h-full w-full object-cover"
          onError={(e) => {
            e.currentTarget.style.display = 'none';
          }}
        />
      )}

      {shouldLoad && (
        <video
          ref={videoRef}
          src={scene.video}
          poster={scene.poster || undefined}
          muted
          loop
          playsInline
          preload={isActive ? 'auto' : 'metadata'}
          className="absolute inset-0 h-full w-full object-cover"
          onError={() => setFailed(true)}
        />
      )}

      {/* تعتيم متدرّج لإبراز النص فوق أي خلفية */}
      <div className="absolute inset-0 bg-gradient-to-t from-black/75 via-black/35 to-black/45" />
    </div>
  );
}
