import { Route, Routes, useLocation } from 'react-router-dom';
import { lazy, Suspense, useEffect } from 'react';
import { QuickOrderProvider } from './components/QuickOrder';
import SiteHeader from './components/SiteHeader';
import Runway from './pages/Runway';
import Shop from './pages/Shop';
import ProductDetail from './pages/ProductDetail';
import Cart from './pages/Cart';
import Checkout from './pages/Checkout';
import Favorites from './pages/Favorites';
import Ornament from './components/Ornament';
import { STORE_NAME, WHATSAPP, WHATSAPP_DISPLAY, INSTAGRAM } from './firebase';

// لوحة صاحب الموقع (ومعها مكتبة الدخول) لا تُحمَّل على الزبونات.
const Admin = lazy(() => import('./pages/admin/Admin'));

function ScrollToTop() {
  const { pathname } = useLocation();
  useEffect(() => {
    window.scrollTo(0, 0);
  }, [pathname]);
  return null;
}

function Footer() {
  return (
    <footer className="mt-16 border-t border-ink/10 bg-white/60">
      <div className="mx-auto max-w-6xl px-4 py-10 text-center">
        <p className="font-display text-2xl text-ink">{STORE_NAME}</p>
        <Ornament className="my-4" />
        <p className="text-xs leading-relaxed text-muted">
          ألبسة نسائية شرعية بخامات مريحة — التوصيل لكل ولايات الجزائر
        </p>
        <div className="mt-4 flex justify-center gap-4 text-sm">
          {WHATSAPP && (
            <a
              href={`https://wa.me/${WHATSAPP}`}
              target="_blank"
              rel="noreferrer noopener"
              className="min-h-11 leading-[44px] text-mauve transition hover:text-gold"
            >
              واتساب {WHATSAPP_DISPLAY}
            </a>
          )}
          {INSTAGRAM && (
            <a
              href={`https://instagram.com/${INSTAGRAM}`}
              target="_blank"
              rel="noreferrer noopener"
              className="min-h-11 leading-[44px] text-mauve transition hover:text-gold"
            >
              إنستغرام
            </a>
          )}
        </div>
        <p className="mt-6 text-[11px] text-muted/70">
          © {new Date().getFullYear()} {STORE_NAME}
        </p>
      </div>
    </footer>
  );
}

/** منصة العرض ملء الشاشة برأسها؛ بقية الصفحات بتخطيط عادي. */
function Shell({ children }) {
  return (
    <div className="flex min-h-[100dvh] flex-col">
      <SiteHeader />
      <div className="flex-1">{children}</div>
      <Footer />
    </div>
  );
}

export default function App() {
  return (
    <QuickOrderProvider>
      <ScrollToTop />
      <Routes>
        <Route path="/" element={<Runway />} />
        <Route
          path="/admin"
          element={
            <Suspense fallback={<p className="p-8 text-center text-sm text-muted">…</p>}>
              <Admin />
            </Suspense>
          }
        />
        <Route
          path="/shop"
          element={
            <Shell>
              <Shop />
            </Shell>
          }
        />
        <Route
          path="/product/:id"
          element={
            <Shell>
              <ProductDetail />
            </Shell>
          }
        />
        <Route
          path="/cart"
          element={
            <Shell>
              <Cart />
            </Shell>
          }
        />
        <Route
          path="/checkout"
          element={
            <Shell>
              <Checkout />
            </Shell>
          }
        />
        <Route
          path="/favorites"
          element={
            <Shell>
              <Favorites />
            </Shell>
          }
        />
        <Route
          path="*"
          element={
            <Shell>
              <main className="mx-auto max-w-3xl px-4 py-24 text-center">
                <h1 className="font-display text-4xl text-ink">الصفحة غير موجودة</h1>
              </main>
            </Shell>
          }
        />
      </Routes>
    </QuickOrderProvider>
  );
}
