import { useState } from 'react';
import { Heart, Minus, Plus } from 'lucide-react';
import { supabase } from '../lib/supabase';
import { useData } from '../lib/useData';
import { useAuth } from '../lib/auth';
import { useCart } from '../lib/cart';
import { Link } from '../lib/router';
import { rupees } from '../lib/format';
import type { Product } from '../lib/types';
import { Spinner, Err, Empty, Badge } from '../ui';

type P = Product & { partners: { name: string; is_open: boolean; kind: string } };

export function Catalog({ kind }: { kind: 'shop' | 'restaurant' }) {
  const [q, setQ] = useState('');
  const [msg, setMsg] = useState<string | null>(null);
  const { session } = useAuth();
  const cart = useCart();
  const { data, error, loading } = useData(async () => {
    const { data, error } = await supabase.from('products').select('*, partners!inner(name, is_open, kind)')
      .eq('partners.kind', kind).eq('is_active', true).order('name').limit(300);
    if (error) throw error;
    return data as unknown as P[];
  }, [kind]);
  const shown = (data ?? []).filter((p) => p.name.toLowerCase().includes(q.toLowerCase()));
  const inCart = (id: string) => cart.rows.find((r) => r.product_id === id)?.qty ?? 0;
  const set = async (p: P, qty: number) => setMsg(await cart.setQty(p.id, qty));

  return (
    <div className="stack">
      <h1>{kind === 'shop' ? 'Grocery' : 'Food'}</h1>
      <input placeholder="Search items" value={q} onChange={(e) => setQ(e.target.value)} aria-label="Search items" />
      <Err msg={error || msg} />
      {loading ? <Spinner /> : shown.length === 0 ? (
        <Empty>{(data ?? []).length === 0 ? 'No items yet. Shops and restaurants appear here once they are approved and add items.' : 'No items match your search.'}</Empty>
      ) : (
        <div className="grid">{shown.map((p) => {
          const n = inCart(p.id); const out = p.stock !== null && p.stock <= 0; const closed = !p.partners.is_open;
          return (
            <div className="card stack" key={p.id}>
              <div className="row between"><h3>{p.name}</h3>
                {session && <button className="ghost sm" aria-label="Wishlist" aria-pressed={cart.wishlist.has(p.id)} onClick={() => cart.toggleWish(p.id)}><Heart size={16} fill={cart.wishlist.has(p.id) ? 'currentColor' : 'none'} /></button>}</div>
              <div className="small muted">{p.partners.name}{p.unit ? ' - ' + p.unit : ''}</div>
              {p.description && <div className="small">{p.description}</div>}
              <div className="row between"><span className="price">{rupees(p.price_paise)}{p.mrp_paise && p.mrp_paise > p.price_paise && <span className="strike">{rupees(p.mrp_paise)}</span>}</span>
                {p.is_veg !== null && <Badge>{p.is_veg ? 'Veg' : 'Non-veg'}</Badge>}</div>
              {out ? <Badge tone="bad">Out of stock</Badge> : closed ? <Badge tone="warn">Shop closed</Badge> : !session ? <Link to="/account/login" className="btn ghost">Login to order</Link> :
                n === 0 ? <button onClick={() => set(p, 1)}><Plus size={16} aria-hidden /> Add</button> :
                <div className="row"><button className="ghost sm" aria-label="Decrease" onClick={() => set(p, n - 1)}><Minus size={14} /></button><b>{n}</b>
                  <button className="ghost sm" aria-label="Increase" disabled={p.stock !== null && n >= p.stock} onClick={() => set(p, n + 1)}><Plus size={14} /></button></div>}
            </div>);
        })}</div>
      )}
    </div>
  );
}
