/**
 * قراءة طلبيات المتجر وتحديثها من لوحة الإدارة.
 *
 * القواعد تسمح لصاحب المحل (uid == storeId) بقراءة publicOrders وتعديلها.
 * تغيير الحالة هنا يكتب الحالة وسجلّها فقط، كما يفعل التطبيق: الموديلات
 * مستقلّة عن مخزون التطبيق (معرّف منتج الطلبية هو معرّف الموديل)، فلا مخزون
 * يُحجز أو يُخصم من هنا.
 */
import {
  arrayUnion,
  collection,
  doc,
  limit,
  onSnapshot,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  updateDoc,
} from 'firebase/firestore';
import { useEffect, useState } from 'react';
import { db, STORE_ID } from '../firebase';
import { normalizeOrder } from './orderView';
import { stockRef } from './catalog';
import { stockCandidates, stockNeeds } from './variants';

const ordersRef = () => collection(db, 'publicOrders', STORE_ID, 'orders');
const orderRef = (id) => doc(ordersRef(), id);

/** أحدث الطلبيات أولاً، مباشرةً: الجديدة تظهر دون إعادة تحميل. */
export function useOrders() {
  const [state, setState] = useState({ orders: [], loading: true, error: null });

  useEffect(() => {
    if (!STORE_ID) {
      setState({ orders: [], loading: false, error: 'لم يُضبط VITE_STORE_ID' });
      return undefined;
    }
    return onSnapshot(
      query(ordersRef(), orderBy('createdAt', 'desc'), limit(300)),
      (snap) =>
        setState({
          orders: snap.docs.map((d) => normalizeOrder(d.id, d.data())),
          loading: false,
          error: null,
        }),
      (err) => {
        console.error('orders snapshot error', err);
        setState((s) => ({ ...s, loading: false, error: err.message }));
      },
    );
  }, []);

  return state;
}

export const setOrderStatus = (id, status) =>
  updateDoc(orderRef(id), {
    status,
    updatedAt: serverTimestamp(),
    statusHistory: arrayUnion({ status, at: new Date().toISOString(), by: 'لوحة الموقع' }),
  });

/**
 * يلغي الطلبية ويُرجع إلى المخزون ما أُنقص منها، مرة واحدة فقط
 * (stockRestored تمنع الإرجاع المزدوج). الطلبيات القديمة قبل نظام المخزون
 * (بلا stockDeducted) لا يُرجَع لها شيء.
 */
export function cancelOrder(order) {
  const restore = order.stockDeducted && !order.stockRestored;
  const ids = restore ? stockCandidates(order.items) : [];
  return runTransaction(db, async (tx) => {
    const snaps = await Promise.all(ids.map((id) => tx.get(doc(stockRef(), id))));
    const left = new Map();
    ids.forEach((id, i) => {
      if (snaps[i].exists()) left.set(id, Number(snaps[i].data().remaining || 0));
    });
    (restore ? stockNeeds(order.items, (id) => left.has(id)) : []).forEach((need) => {
      tx.update(doc(stockRef(), need.id), { remaining: left.get(need.id) + need.qty });
    });
    tx.update(orderRef(order.id), {
      status: 'cancelled',
      updatedAt: serverTimestamp(),
      statusHistory: arrayUnion({ status: 'cancelled', at: new Date().toISOString(), by: 'لوحة الموقع' }),
      ...(restore ? { stockRestored: true } : {}),
    });
  });
}

export const setDepositPaid = (id, { required, method }, paid) =>
  updateDoc(orderRef(id), {
    deposit: {
      required,
      status: paid ? 'paid' : 'unpaid',
      method: method || '',
      ...(paid ? { paidAt: serverTimestamp() } : {}),
    },
    updatedAt: serverTimestamp(),
  });
