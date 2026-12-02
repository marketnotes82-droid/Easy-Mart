import { createContext, useContext, useEffect, useState, useCallback, type ReactNode } from 'react';
import { supabase } from './supabase';
import { useAuth } from './auth';
import type { CartRow } from './types';

interface CartState {
  rows: CartRow[]; wishlist: Set<string>; count: number; subtotal: number;
  setQty: (productId: string, qty: number) => Promise<string | null>;
  toggleWish: (productId: string) => Promise<void>;
  reload: () => Promise<void>;
}
const Ctx = createContext<CartState | null>(null);
export const useCart = () => useContext(Ctx)!;

// Cart + wishlist live in Supabase (tables cart_items / wishlist_items), so every device sees the same data.
export function CartProvider({ children }: { children: ReactNode }) {
  const { session } = useAuth();
  const uid = session?.user.id;
  const [rows, setRows] = useState<CartRow[]>([]);
  const [wishlist, setWish] = useState<Set<string>>(new Set());

  const reload = useCallback(async () => {
    if (!uid) { setRows([]); setWish(new Set()); return; }
    const [c, w] = await Promise.all([
      supabase.from('cart_items').select('product_id, qty, products(*, partners(name, kind, is_open))').eq('user_id', uid),
      supabase.from('wishlist_items').select('product_id').eq('user_id', uid),
    ]);
    setRows(((c.data as unknown) as CartRow[]) ?? []);
    setWish(new Set(((w.data as { product_id: string }[]) ?? []).map((x) => x.product_id)));
  }, [uid]);

  useEffect(() => {
    void reload();
    if (!uid) return;
    // realtime: another device changed the cart/wishlist -> refetch
    const ch = supabase.channel('cart-' + uid)
      .on('postgres_changes', { event: '*', schema: 'public', table: 'cart_items', filter: `user_id=eq.${uid}` }, () => void reload())
      .on('postgres_changes', { event: '*', schema: 'public', table: 'wishlist_items', filter: `user_id=eq.${uid}` }, () => void reload())
      .subscribe();
    const onFocus = () => void reload();
    addEventListener('focus', onFocus);
    return () => { removeEventListener('focus', onFocus); void supabase.removeChannel(ch); };
  }, [uid, reload]);

  const setQty = async (productId: string, qty: number) => {
    if (!uid) return 'Please login first';
    const q = Math.min(qty, 50);
    const res = q <= 0
      ? await supabase.from('cart_items').delete().eq('user_id', uid).eq('product_id', productId)
      : await supabase.from('cart_items').upsert({ user_id: uid, product_id: productId, qty: q }, { onConflict: 'user_id,product_id' });
    await reload();
    return res.error ? res.error.message : null;
  };
  const toggleWish = async (productId: string) => {
    if (!uid) return;
    if (wishlist.has(productId)) await supabase.from('wishlist_items').delete().eq('user_id', uid).eq('product_id', productId);
    else await supabase.from('wishlist_items').insert({ user_id: uid, product_id: productId });
    await reload();
  };
  const count = rows.reduce((n, r) => n + r.qty, 0);
  const subtotal = rows.reduce((n, r) => n + r.qty * r.products.price_paise, 0);
  return <Ctx.Provider value={{ rows, wishlist, count, subtotal, setQty, toggleWish, reload }}>{children}</Ctx.Provider>;
}
