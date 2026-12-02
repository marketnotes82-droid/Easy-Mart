import { useEffect, useRef, useState } from 'react';
import { supabase } from '../lib/supabase';
import { useCart } from '../lib/cart';
import { useAuth } from '../lib/auth';
import { useData } from '../lib/useData';
import { useRoute, Link } from '../lib/router';
import { RequireAuth } from '../lib/guard';
import { rupees, uuid, errMsg } from '../lib/format';
import type { Address } from '../lib/types';
import { Err, Empty, Field } from '../ui';

export function CartPage() { return <RequireAuth roles={['customer']}><Inner /></RequireAuth>; }

function Inner() {
  const { rows, subtotal, setQty, reload } = useCart();
  const { profile } = useAuth();
  const { go } = useRoute();
  const addrs = useData(async () => ((await supabase.from('addresses').select('*').order('is_default', { ascending: false })).data ?? []) as Address[], []);
  const settings = useData(async () => ((await supabase.from('settings').select('key,value')).data ?? []) as { key: string; value: unknown }[], []);
  const [sel, setSel] = useState<string>('');
  const [f, setF] = useState({ recipient: profile?.full_name ?? '', phone: profile?.phone ?? '', line1: '', landmark: '', pin: '847401', save: true, note: '' });
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const idem = useRef(uuid()); // one key per checkout attempt: a double click cannot create two orders

  useEffect(() => { if (addrs.data?.length && !sel) setSel(addrs.data[0].id); }, [addrs.data, sel]);
  const s = (k: string, d: number) => Number((settings.data ?? []).find((x) => x.key === k)?.value ?? d);
  const feeBase = s('delivery_fee_paise', 2000), freeAbove = s('free_delivery_above_paise', 49900);
  const shops = new Map<string, number>();
  rows.forEach((r) => shops.set(r.products.partner_id, (shops.get(r.products.partner_id) ?? 0) + r.qty * r.products.price_paise));
  const fee = [...shops.values()].reduce((n, sub) => n + (sub >= freeAbove ? 0 : feeBase), 0);

  const place = async () => {
    setErr(null); setBusy(true);
    try {
      const a = addrs.data?.find((x) => x.id === sel);
      const c = a ? { name: a.recipient, phone: a.phone, line: a.line1, lm: a.landmark ?? '', pin: a.pin_code } : { name: f.recipient, phone: f.phone, line: f.line1, lm: f.landmark, pin: f.pin };
      if (!a && f.save && f.line1) {
        const { error } = await supabase.from('addresses').insert({ user_id: profile!.id, recipient: c.name, phone: c.phone, line1: c.line, landmark: c.lm || null, pin_code: c.pin, is_default: !addrs.data?.length });
        if (error) throw error;
      }
      const { data, error } = await supabase.rpc('place_order', { p_idem_key: idem.current, p_name: c.name, p_phone: c.phone, p_address: c.line, p_landmark: c.lm, p_pin: c.pin, p_note: f.note || null });
      if (error) throw error;
      await reload(); idem.current = uuid();
      go((data as string[]).length === 1 ? '/orders/' + (data as string[])[0] : '/orders');
    } catch (e) { setErr(errMsg(e)); } finally { setBusy(false); }
  };

  if (rows.length === 0) return <Empty>Your cart is empty. <Link to="/grocery">Browse grocery</Link> or <Link to="/food">food</Link>.</Empty>;
  return (
    <div className="stack">
      <h1>Cart</h1>
      <div className="card"><table><tbody>{rows.map((r) => (
        <tr key={r.product_id}><td>{r.products.name}<div className="small muted">{r.products.partners.name}</div></td>
          <td><button className="ghost sm" onClick={() => setQty(r.product_id, r.qty - 1)}>-</button> {r.qty} <button className="ghost sm" disabled={r.products.stock !== null && r.qty >= r.products.stock} onClick={() => setQty(r.product_id, r.qty + 1)}>+</button></td>
          <td className="right">{rupees(r.qty * r.products.price_paise)}</td></tr>))}</tbody></table>
        <p className="right">Items {rupees(subtotal)} + delivery {rupees(fee)} = <b>{rupees(subtotal + fee)}</b><br /><span className="small muted">Orders are split per shop. Final price is calculated by the server. Cash on delivery.</span></p></div>
      <div className="card stack"><h2>Delivery address</h2>
        {(addrs.data ?? []).map((a) => <label key={a.id}><input type="radio" name="a" checked={sel === a.id} onChange={() => setSel(a.id)} /> {a.label}: {a.recipient}, {a.line1}, {a.pin_code}</label>)}
        <label><input type="radio" name="a" checked={sel === ''} onChange={() => setSel('')} /> New address</label>
        {sel === '' && <div className="stack">
          <div className="two"><Field label="Name"><input value={f.recipient} onChange={(e) => setF({ ...f, recipient: e.target.value })} /></Field><Field label="Phone"><input inputMode="tel" value={f.phone} onChange={(e) => setF({ ...f, phone: e.target.value })} /></Field></div>
          <Field label="House / street / area"><input value={f.line1} onChange={(e) => setF({ ...f, line1: e.target.value })} /></Field>
          <div className="two"><Field label="Landmark (optional)"><input value={f.landmark} onChange={(e) => setF({ ...f, landmark: e.target.value })} /></Field><Field label="PIN code"><input inputMode="numeric" value={f.pin} onChange={(e) => setF({ ...f, pin: e.target.value })} /></Field></div>
          <label><input type="checkbox" checked={f.save} onChange={(e) => setF({ ...f, save: e.target.checked })} /> Save this address to my account</label></div>}
        <Field label="Note for the shop (optional)"><input maxLength={300} value={f.note} onChange={(e) => setF({ ...f, note: e.target.value })} /></Field>
        <Err msg={err} />
        <button disabled={busy} onClick={place}>{busy ? 'Placing order...' : 'Place order (cash on delivery)'}</button></div>
    </div>
  );
}
