import { Link } from 'react-router-dom';
import { ArrowLeft, MessageCircle } from 'lucide-react';
import VideoScenes from '../landing/VideoScenes';
import { TESTIMONIALS } from '../landing/scenes.config';
import Ornament from '../components/Ornament';
import { useCatalog, useCategories, formatPrice, optimizedImage } from '../lib/catalog';
import { WHATSAPP, WHATSAPP_DISPLAY, INSTAGRAM } from '../firebase';

function SceneShell({ scene, children }) {
  return (
    <div className="text-center text-white">
      {scene.eyebrow && (
        <p className="mb-3 text-xs tracking-[0.3em] text-gold">{scene.eyebrow}</p>
      )}
      <h2 className="font-display text-4xl leading-tight md:text-6xl">{scene.title}</h2>
      {scene.subtitle && (
        <p className="mx-auto mt-4 max-w-xl text-sm leading-relaxed text-white/80 md:text-base">
          {scene.subtitle}
        </p>
      )}
      <Ornament className="my-6" />
      {children}
    </div>
  );
}

function GoldButton({ to, children }) {
  return (
    <Link
      to={to}
      className="inline-flex min-h-11 items-center gap-2 rounded-sm border border-gold bg-gold/95 px-8 py-3 text-sm font-semibold text-ink transition hover:bg-transparent hover:text-gold"
    >
      {children}
      <ArrowLeft size={16} />
    </Link>
  );
}

export default function Landing() {
  const { products } = useCatalog();
  const categories = useCategories(products);
  const latest = products.slice(0, 4);

  const renderScene = (scene) => {
    switch (scene.layout) {
      case 'categories':
        return (
          <SceneShell scene={scene}>
            <div className="flex flex-wrap justify-center gap-3">
              {(categories.length ? categories : [{ name: 'كل المنتجات', count: 0 }]).map((c) => (
                <Link
                  key={c.name}
                  to={`/shop?category=${encodeURIComponent(c.name === 'كل المنتجات' ? '' : c.name)}`}
                  className="inline-flex min-h-11 items-center rounded-sm border border-white/30 px-5 py-2 text-sm text-white/90 transition hover:border-gold hover:text-gold"
                >
                  {c.name}
                  {c.count > 0 && <span className="ms-2 text-xs text-white/50">{c.count}</span>}
                </Link>
              ))}
            </div>
          </SceneShell>
        );

      case 'products':
        return (
          <SceneShell scene={scene}>
            {latest.length === 0 ? (
              <p className="text-sm text-white/60">لا توجد منتجات بعد</p>
            ) : (
              <div className="grid grid-cols-2 gap-4 md:grid-cols-4">
                {latest.map((p) => (
                  <Link key={p.id} to={`/product/${p.id}`} className="group text-start">
                    <div className="aspect-[3/4] overflow-hidden rounded bg-white/10">
                      {p.images[0] ? (
                        <img
                          src={optimizedImage(p.images[0], 400)}
                          alt={p.name}
                          loading="lazy"
                          decoding="async"
                          className="h-full w-full object-cover transition-transform duration-600 group-hover:scale-105"
                        />
                      ) : (
                        <div className="h-full w-full bg-white/5" />
                      )}
                    </div>
                    <p className="mt-2 line-clamp-1 text-xs text-white/85">{p.name}</p>
                    <p className="text-xs text-gold">{formatPrice(p.price)}</p>
                  </Link>
                ))}
              </div>
            )}
            <div className="mt-7">
              <GoldButton to="/shop">تصفّحي كل المنتجات</GoldButton>
            </div>
          </SceneShell>
        );

      case 'testimonials':
        return (
          <SceneShell scene={scene}>
            <div className="grid gap-4 md:grid-cols-3">
              {TESTIMONIALS.map((t) => (
                <figure
                  key={t.name}
                  className="rounded border border-white/15 bg-white/5 p-5 text-start backdrop-blur-sm"
                >
                  <blockquote className="text-sm leading-relaxed text-white/85">
                    {t.text}
                  </blockquote>
                  <figcaption className="mt-3 text-xs text-gold">{t.name}</figcaption>
                </figure>
              ))}
            </div>
          </SceneShell>
        );

      case 'cta':
        return (
          <SceneShell scene={scene}>
            <div className="flex flex-wrap items-center justify-center gap-3">
              <GoldButton to="/shop">{scene.cta.label}</GoldButton>
              {WHATSAPP && (
                <a
                  href={`https://wa.me/${WHATSAPP}`}
                  target="_blank"
                  rel="noreferrer noopener"
                  className="inline-flex min-h-11 items-center gap-2 rounded-sm border border-white/35 px-6 py-3 text-sm text-white/90 transition hover:border-gold hover:text-gold"
                >
                  <MessageCircle size={16} />
                  واتساب {WHATSAPP_DISPLAY}
                </a>
              )}
              {INSTAGRAM && (
                <a
                  href={`https://instagram.com/${INSTAGRAM}`}
                  target="_blank"
                  rel="noreferrer noopener"
                  className="inline-flex min-h-11 items-center rounded-sm border border-white/35 px-6 py-3 text-sm text-white/90 transition hover:border-gold hover:text-gold"
                >
                  إنستغرام
                </a>
              )}
            </div>
          </SceneShell>
        );

      case 'hero':
      default:
        return (
          <SceneShell scene={scene}>
            {scene.cta && <GoldButton to={scene.cta.href}>{scene.cta.label}</GoldButton>}
          </SceneShell>
        );
    }
  };

  return <VideoScenes renderScene={renderScene} />;
}
