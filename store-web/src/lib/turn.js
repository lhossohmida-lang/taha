/**
 * دوران العارضة حول نفسها عند تغيير اللون: تستدير حتى تصير جانبية، يتبدّل
 * اللون، ثم تكمل الدوران إلى الأمام. صورة مسطّحة لا تُرى وهي على حافتها،
 * فالتبديل هناك لا يُلحظ.
 */
const OUT = [
  { transform: 'perspective(1600px) rotateY(0deg) scale(1)' },
  { transform: 'perspective(1600px) rotateY(90deg) scale(0.96)' },
];
const IN = [
  { transform: 'perspective(1600px) rotateY(-90deg) scale(0.96)' },
  { transform: 'perspective(1600px) rotateY(0deg) scale(1)' },
];

const preload = (url) => {
  const img = new Image();
  img.src = url;
  return img.decode().catch(() => {});
};

/**
 * يدير الصورة img ويستدعي swap() (يبدّل مصدرها) وهي على حافتها.
 * nextUrl يُحمَّل مسبقاً حتى لا يظهر فراغ.
 */
export async function turnImage(img, nextUrl, swap) {
  const ready = preload(nextUrl);
  const calm = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (!img || calm || !img.animate) {
    await ready;
    swap();
    return;
  }
  const out = img.animate(OUT, { duration: 340, easing: 'cubic-bezier(.55,0,.85,.35)', fill: 'forwards' });
  await Promise.all([out.finished.catch(() => {}), ready]);
  swap();
  await img.decode?.().catch(() => {});
  const back = img.animate(IN, { duration: 460, easing: 'cubic-bezier(.15,.65,.3,1)' });
  out.cancel();
  await back.finished.catch(() => {});
}
