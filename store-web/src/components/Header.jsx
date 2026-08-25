import { Link, NavLink } from 'react-router-dom';
import { Heart, Menu, ShoppingBag, X } from 'lucide-react';
import { useState } from 'react';
import { STORE_NAME } from '../firebase';
import { useCart } from '../lib/cart';

const links = [
  { to: '/', label: 'الرئيسية', end: true },
  { to: '/shop', label: 'المتجر' },
  { to: '/favorites', label: 'المفضّلة' },
];

export default function Header() {
  const { count } = useCart();
  const [open, setOpen] = useState(false);

  return (
    <header className="sticky top-0 z-40 border-b border-ink/10 bg-ivory/90 backdrop-blur">
      <div className="mx-auto flex h-16 max-w-6xl items-center gap-4 px-4">
        <button
          type="button"
          onClick={() => setOpen((o) => !o)}
          aria-label={open ? 'إغلاق القائمة' : 'فتح القائمة'}
          aria-expanded={open}
          className="grid h-11 w-11 place-items-center text-ink md:hidden"
        >
          {open ? <X size={20} /> : <Menu size={20} />}
        </button>

        <Link to="/" className="flex min-h-11 flex-col justify-center leading-none">
          <span className="font-display text-xl text-ink">محل طه</span>
          <span className="text-[10px] tracking-wider text-muted">ألبسة نسائية شرعية</span>
        </Link>

        <nav className="mr-auto hidden items-center gap-6 md:flex" aria-label="التنقّل الرئيسي">
          {links.map((l) => (
            <NavLink
              key={l.to}
              to={l.to}
              end={l.end}
              className={({ isActive }) =>
                `text-sm transition ${isActive ? 'text-gold' : 'text-ink hover:text-mauve'}`
              }
            >
              {l.label}
            </NavLink>
          ))}
        </nav>

        <div className="mr-auto flex items-center gap-1 md:mr-0">
          <Link
            to="/favorites"
            aria-label="المفضّلة"
            className="grid h-11 w-11 place-items-center text-ink transition hover:text-gold"
          >
            <Heart size={19} />
          </Link>
          <Link
            to="/cart"
            aria-label={`السلة، ${count} منتج`}
            className="relative grid h-11 w-11 place-items-center text-ink transition hover:text-gold"
          >
            <ShoppingBag size={19} />
            {count > 0 && (
              <span className="absolute end-1 top-1 grid h-4 min-w-4 place-items-center rounded-full bg-gold px-1 text-[10px] font-bold text-white">
                {count}
              </span>
            )}
          </Link>
        </div>
      </div>

      {open && (
        <nav className="border-t border-ink/10 md:hidden" aria-label="التنقّل الرئيسي">
          <ul className="mx-auto max-w-6xl px-4 py-2">
            {links.map((l) => (
              <li key={l.to}>
                <NavLink
                  to={l.to}
                  end={l.end}
                  onClick={() => setOpen(false)}
                  className={({ isActive }) =>
                    `flex min-h-11 items-center text-sm ${isActive ? 'text-gold' : 'text-ink'}`
                  }
                >
                  {l.label}
                </NavLink>
              </li>
            ))}
          </ul>
        </nav>
      )}

      <span className="sr-only">{STORE_NAME}</span>
    </header>
  );
}
