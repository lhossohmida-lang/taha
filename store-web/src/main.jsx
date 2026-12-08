import React from 'react';
import ReactDOM from 'react-dom/client';
import { BrowserRouter } from 'react-router-dom';
import App from './App';
import { CartProvider } from './lib/cart';
import { addAdminManifest } from './lib/install';
import './index.css';

// فتح مباشر للوحة (ومنها التطبيق المثبّت): البيان قبل أول رسم.
if (window.location.pathname.startsWith('/admin')) addAdminManifest();

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <BrowserRouter>
      <CartProvider>
        <App />
      </CartProvider>
    </BrowserRouter>
  </React.StrictMode>,
);
