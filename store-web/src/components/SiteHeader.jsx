import { Link, useLocation } from 'react-router-dom';
import { useCart } from '../lib/cart';
import { WHATSAPP } from '../firebase';
import './header.css';

const HEART =
  'M12 20S3.5 15 3.5 9A4.6 4.6 0 0 1 12 6.6 4.6 4.6 0 0 1 20.5 9C20.5 15 12 20 12 20Z';

const TABS = [
  { to: '/', label: 'العرض' },
  { to: '/shop', label: 'المتجر' },
  { to: '/favorites', label: 'المفضّلة' },
];

/**
 * رأس الموقع. صفّ الأقسام يصفّي منصة العرض إن مُرّر onCategory، وإلا ينقل إلى
 * صفحة المتجر.
 */
export default function SiteHeader({ categories = [], category = '', onCategory }) {
  const { count } = useCart();
  const { pathname } = useLocation();
  const departments = categories.slice(0, 6);

  return (
    <header className="mv-header">
      <div className="r1">
        <Link className="brand" to="/" aria-label="محل طه">
          Taha Boutique
        </Link>
        <nav className="tabs" dir="rtl" aria-label="أقسام الموقع">
          {TABS.map((t) => (
            <Link key={t.to} to={t.to} className={pathname === t.to ? 'on' : undefined}>
              {t.label}
            </Link>
          ))}
          {WHATSAPP && (
            <a href={`https://wa.me/${WHATSAPP}`} target="_blank" rel="noreferrer noopener">
              تواصلي معنا
            </a>
          )}
        </nav>
        <div className="acct">
          <Link to="/admin">دخول</Link>
          <Link to="/shop" aria-label="بحث">
            <svg viewBox="0 0 24 24">
              <circle cx="10.5" cy="10.5" r="6.5" />
              <path d="m15.5 15.5 5 5" />
            </svg>
          </Link>
          <Link to="/favorites" aria-label="المفضّلة">
            <svg viewBox="0 0 24 24">
              <path d={HEART} />
            </svg>
          </Link>
          <Link to="/cart" aria-label="الحقيبة">
            <svg viewBox="0 0 24 24">
              <path d="M5 8h14l1 13H4Z" />
              <path d="M9 10V6a3 3 0 0 1 6 0v4" />
            </svg>
          </Link>
          <Link to="/cart" dir="rtl">
            السلة ({count})
          </Link>
        </div>
      </div>
      {departments.length > 0 && (
        <nav className="r2" dir="rtl" aria-label="الفئات">
          {[{ name: '' }, ...departments].map((c) => {
            const label = c.name || 'كل الموديلات';
            const on = onCategory ? category === c.name : false;
            return onCategory ? (
              <button
                key={label}
                type="button"
                className={on ? 'on' : undefined}
                aria-pressed={on}
                onClick={() => onCategory(c.name)}
              >
                {label}
              </button>
            ) : (
              <Link
                key={label}
                to={c.name ? `/shop?category=${encodeURIComponent(c.name)}` : '/shop'}
              >
                {label}
              </Link>
            );
          })}
        </nav>
      )}
    </header>
  );
}
