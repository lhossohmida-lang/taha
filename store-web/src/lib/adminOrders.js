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
  serverTimestamp,
  updateDoc,
} from 'firebase/firestore';
import { useEffect, useState } from 'react';
import { db, STORE_ID } from '../firebase';
import { normalizeOrder } from './orderView';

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
