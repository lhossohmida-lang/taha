/**
 * تثبيت لوحة الإدارة كتطبيق على الهاتف أو الحاسوب.
 *
 * البيان (manifest) يُربط في صفحة /admin فقط، فلا يُعرض على الزبونات تثبيت
 * تطبيق يفتح على صفحة دخول صاحب المحل.
 */
import { useSyncExternalStore } from 'react';

let prompt = null;
const listeners = new Set();
const notify = () => listeners.forEach((listener) => listener());

// يُسجَّل عند تحميل الملف: الحدث قد يسبق ظهور اللوحة.
window.addEventListener('beforeinstallprompt', (e) => {
  e.preventDefault();
  prompt = e;
  notify();
});
window.addEventListener('appinstalled', () => {
  prompt = null;
  notify();
});

const TAGS = [
  ['link', { rel: 'manifest', href: '/admin.webmanifest' }],
  ['link', { rel: 'apple-touch-icon', href: '/icons/admin-apple-180.png' }],
  ['meta', { name: 'mobile-web-app-capable', content: 'yes' }],
  ['meta', { name: 'apple-mobile-web-app-title', content: 'إدارة طه' }],
];

/** يربط بيان التطبيق ويرجع دالة تزيله. */
export function addAdminManifest() {
  if (!document.querySelector('[data-admin-app]')) {
    for (const [tag, attributes] of TAGS) {
      const element = document.createElement(tag);
      Object.entries({ ...attributes, 'data-admin-app': '' }).forEach(([k, v]) =>
        element.setAttribute(k, v),
      );
      document.head.appendChild(element);
    }
  }
  return () => document.querySelectorAll('[data-admin-app]').forEach((e) => e.remove());
}

async function install() {
  if (!prompt) return;
  const event = prompt;
  prompt = null;
  await event.prompt();
  notify();
}

export function useInstall() {
  const canInstall = useSyncExternalStore(
    (listener) => {
      listeners.add(listener);
      return () => listeners.delete(listener);
    },
    () => prompt !== null,
  );
  return {
    canInstall,
    install,
    installed: window.matchMedia('(display-mode: standalone)').matches || navigator.standalone === true,
    ios: /iphone|ipad|ipod/i.test(navigator.userAgent),
  };
}
