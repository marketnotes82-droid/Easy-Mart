import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';
import { useAuth } from '../lib/auth';
import { useData } from '../lib/useData';
import { RequireAuth } from '../lib/guard';
import { Err, Ok, Field, Spinner, Empty, Tabs, Badge } from '../ui';
import { OrderBadge } from './Orders';
import { errMsg, rupees, toPaise, fmtDate, mb } from '../lib/format';
import type { Partner, Product, Order, OrderItem } from '../lib/types';

export function PartnerPortal() { return <RequireAuth roles={['seller', 'restaurant', 'print_shop']}><Inner /></RequireAuth>; }

const NEXT: Record<string, [string, string][]> = {
  placed: [['accepted', 'Accept'], ['rejected', 'Reject']], accepted: [['preparing', 'Start preparing'], ['ready', 'Mark ready']],
  preparing: [['ready', 'Mark ready']], ready: [['delivered', 'Handed over (pickup)']],
};

function Inner() {
  const { profile } = useAuth();
  const shop = useData(async () => (await supabase.from('partners').select('*').eq('owner_id', profile!.id).maybeSingle()).data as Partner | null, []);
  const isPrint = profile?.role === 'print_shop';
  const [tab, setTab] = useState<'orders' | 'items' | 'shop'>('orders');
  if (shop.loading) return <Spinner />;
  const p = shop.data; if (!p) return <Empty>Your partner profile is not set up.</Empty>;
  return (<div className="stack"><div className="row between"><h1>{p.name}</h1><span className="row">{p.status !== 'approved' && <Badge tone="bad">Suspended</Badge>}<Badge tone={p.is_open ? undefined : 'warn'}>{p.is_open ? 'Open' : 'Closed'}</Badge></span></div>
    <Tabs tabs={isPrint ? [['orders', 'Print orders'], ['shop', 'Shop']] : [['orders', 'Orders'], ['items', p.kind === 'restaurant' ? 'Menu' : 'Products'], ['shop', 'Shop']]} value={tab} onChange={setTab} />
    {tab === 'orders' && (isPrint ? <PrintOrders p={p} /> : <ShopOrders p={p} />)}{tab === 'items' && <Items p={p} />}{tab === 'shop' && <ShopInfo p={p} onSaved={shop.reload} />}</div>);
}

function ShopOrders({ p }: { p: Partner }) {
  const [err, setErr] = useState<string | null>(null);
  const { data, loading, reload } = useData(async () => {
    const o = (await supabase.from('orders').select('*').eq('partner_id', p.id).order('placed_at', { ascending: false }).limit(50)).data as Order[] ?? [];
    const it = o.length ? ((await supabase.from('order_items').select('*').in('order_id', o.map((x) => x.id))).data ?? []) as OrderItem[] : [];
    return { o, it };
  }, [p.id]);
  useEffect(() => { const ch = supabase.channel('p-orders').on('postgres_changes', { event: '*', schema: 'public', table: 'orders', filter: `partner_id=eq.${p.id}` }, reload).subscribe(); return () => { void supabase.removeChannel(ch); }; }, [p.id, reload]);
  const go = async (id: string, to: string) => { setErr(null); const { error } = await supabase.rpc('set_order_status', { p_order: id, p_to: to }); if (error) setErr(errMsg(error)); reload(); };
  if (loading) return <Spinner />;
  return (<div className="stack"><Err msg={err} />{!data?.o.length ? <Empty>No orders yet.</Empty> : data.o.map((o) => (
    <div key={o.id} className="card stack"><div className="row between"><b>{o.code} <span className="muted small">{fmtDate(o.placed_at)}</span></b><span className="row"><OrderBadge s={o.status} /><b>{rupees(o.subtotal_paise)}</b></span></div>
      <ul>{data.it.filter((i) => i.order_id === o.id).map((i) => <li key={i.id}>{i.name} x{i.qty}</li>)}</ul>{o.note && <p className="small">Note: {o.note}</p>}
      <p className="small muted">Delivery is arranged by Easy Mart. Customer contact details are not shared with shops.</p>
      <div className="row">{(NEXT[o.status] ?? []).map(([to, l]) => <button key={to} className={to === 'rejected' ? 'danger sm' : 'sm'} onClick={() => go(o.id, to)}>{l}</button>)}</div></div>))}</div>);
}

function Items({ p }: { p: Partner }) {
  const blank = { name: '', unit: '', price: '', mrp: '', stock: '', veg: true, desc: '' };
  const [f, setF] = useState(blank); const [err, setErr] = useState<string | null>(null);
  const { data, loading, reload } = useData(async () => ((await supabase.from('products').select('*').eq('partner_id', p.id).order('name')).data ?? []) as Product[], [p.id]);
  const add = async () => { setErr(null);
    const { error } = await supabase.from('products').insert({ partner_id: p.id, name: f.name.trim(), unit: f.unit || null, description: f.desc || null, price_paise: toPaise(f.price), mrp_paise: f.mrp ? toPaise(f.mrp) : null,
      stock: p.kind === 'shop' ? (f.stock === '' ? 0 : Number(f.stock)) : null, is_veg: p.kind === 'restaurant' ? f.veg : null });
    if (error) setErr(errMsg(error)); else { setF(blank); reload(); } };
  const upd = async (id: string, patch: Partial<Product>) => { const { error } = await supabase.from('products').update(patch).eq('id', id); if (error) setErr(errMsg(error)); reload(); };
  const del = async (id: string) => { if (!confirm('Delete this item?')) return; const { error } = await supabase.from('products').delete().eq('id', id); if (error) setErr('Cannot delete (it may be in past orders). Mark it inactive instead.'); reload(); };
  return (<div className="stack"><Err msg={err} />
    <div className="card stack"><h3>Add item</h3><div className="two"><Field label="Name"><input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field><Field label="Unit (e.g. 1 kg, plate)"><input value={f.unit} onChange={(e) => setF({ ...f, unit: e.target.value })} /></Field></div>
      <div className="two"><Field label="Price (Rs)"><input inputMode="decimal" value={f.price} onChange={(e) => setF({ ...f, price: e.target.value })} /></Field><Field label="MRP (Rs, optional)"><input inputMode="decimal" value={f.mrp} onChange={(e) => setF({ ...f, mrp: e.target.value })} /></Field></div>
      {p.kind === 'shop' && <Field label="Stock quantity"><input inputMode="numeric" value={f.stock} onChange={(e) => setF({ ...f, stock: e.target.value })} /></Field>}
      {p.kind === 'restaurant' && <label><input type="checkbox" checked={f.veg} onChange={(e) => setF({ ...f, veg: e.target.checked })} /> Vegetarian</label>}
      <Field label="Description (optional)"><input value={f.desc} onChange={(e) => setF({ ...f, desc: e.target.value })} /></Field><button onClick={add}>Add item</button></div>
    {loading ? <Spinner /> : <div className="card"><table><thead><tr><th>Item</th><th>Price</th>{p.kind === 'shop' && <th>Stock</th>}<th>Active</th><th /></tr></thead><tbody>{(data ?? []).map((x) => (
      <tr key={x.id}><td>{x.name}<div className="small muted">{x.unit}</div></td>
        <td><input style={{ width: 90 }} inputMode="decimal" defaultValue={x.price_paise / 100} onBlur={(e) => { const v = toPaise(e.target.value); if (v !== x.price_paise) void upd(x.id, { price_paise: v, mrp_paise: x.mrp_paise && x.mrp_paise < v ? v : x.mrp_paise }); }} /></td>
        {p.kind === 'shop' && <td><input style={{ width: 70 }} inputMode="numeric" defaultValue={x.stock ?? 0} onBlur={(e) => { const v = Number(e.target.value); if (v !== x.stock) void upd(x.id, { stock: v }); }} /></td>}
        <td><input type="checkbox" checked={x.is_active} onChange={(e) => upd(x.id, { is_active: e.target.checked })} aria-label="Active" /></td>
        <td><button className="ghost sm" onClick={() => del(x.id)}>Delete</button></td></tr>))}</tbody></table>{!data?.length && <Empty>No items yet.</Empty>}</div>}</div>);
}

function ShopInfo({ p, onSaved }: { p: Partner; onSaved: () => void }) {
  const priv = useData(async () => (await supabase.from('partner_private').select('*').eq('partner_id', p.id).maybeSingle()).data as { phone: string; address: string } | null, [p.id]);
  const [f, setF] = useState({ name: p.name, desc: p.description ?? '', phone: '', address: '' }); const [ok, setOk] = useState<string | null>(null); const [err, setErr] = useState<string | null>(null);
  useEffect(() => { if (priv.data) setF((x) => ({ ...x, phone: priv.data!.phone, address: priv.data!.address })); }, [priv.data]);
  const save = async () => { setErr(null); setOk(null);
    const a = await supabase.from('partners').update({ name: f.name, description: f.desc || null }).eq('id', p.id);
    const b = await supabase.from('partner_private').update({ phone: f.phone, address: f.address }).eq('partner_id', p.id);
    if (a.error || b.error) setErr(errMsg(a.error || b.error)); else { setOk('Saved'); onSaved(); } };
  const toggle = async () => { await supabase.from('partners').update({ is_open: !p.is_open }).eq('id', p.id); onSaved(); };
  return (<div className="card stack"><Err msg={err} /><Ok msg={ok} /><Field label="Name"><input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
    <Field label="Description"><input value={f.desc} onChange={(e) => setF({ ...f, desc: e.target.value })} /></Field>
    <div className="two"><Field label="Phone (private)"><input value={f.phone} onChange={(e) => setF({ ...f, phone: e.target.value })} /></Field><Field label="Address (private)"><input value={f.address} onChange={(e) => setF({ ...f, address: e.target.value })} /></Field></div>
    <div className="row"><button onClick={save}>Save</button><button className="ghost" onClick={toggle}>{p.is_open ? 'Close shop (stop orders)' : 'Open shop'}</button></div></div>);
}

interface PO { id: string; service: string; paper_size: string; color: boolean; sides: string; copies: number; instructions: string | null; price_paise: number; orders: { id: string; code: string; status: string } | null; print_files: { id: string; original_name: string; storage_path: string; size_bytes: number; deleted_at: string | null }[] }
function PrintOrders({ p }: { p: Partner }) {
  const [err, setErr] = useState<string | null>(null); const [price, setPrice] = useState<Record<string, string>>({});
  const { data, loading, reload } = useData(async () => ((await supabase.from('print_orders').select('*, orders(id,code,status), print_files(id, original_name, storage_path, size_bytes, deleted_at)').eq('partner_id', p.id).order('created_at', { ascending: false }).limit(50)).data ?? []) as unknown as PO[], [p.id]);
  useEffect(() => { const ch = supabase.channel('p-print').on('postgres_changes', { event: '*', schema: 'public', table: 'print_orders', filter: `partner_id=eq.${p.id}` }, reload).subscribe(); return () => { void supabase.removeChannel(ch); }; }, [p.id, reload]);
  const open = async (path: string) => { const { data, error } = await supabase.storage.from('print-files').createSignedUrl(path, 60); if (error) setErr(errMsg(error)); else window.open(data.signedUrl, '_blank', 'noopener'); };
  const quote = async (id: string) => { setErr(null); const { error } = await supabase.rpc('set_print_price', { p_print_order: id, p_price_paise: toPaise(price[id] || '0') }); if (error) setErr(errMsg(error)); reload(); };
  const go = async (id: string, to: string) => { setErr(null); const { error } = await supabase.rpc('set_order_status', { p_order: id, p_to: to }); if (error) setErr(errMsg(error)); reload(); };
  if (loading) return <Spinner />;
  return (<div className="stack"><Err msg={err} />{!data?.length ? <Empty>No print orders assigned to you yet.</Empty> : data.map((o) => (
    <div key={o.id} className="card stack"><div className="row between"><b>{o.orders?.code}</b>{o.orders && <OrderBadge s={o.orders.status} />}</div>
      <div className="small">{o.service}, {o.paper_size}, {o.color ? 'colour' : 'B/W'}, {o.sides} side, x{o.copies}{o.instructions ? ' - ' + o.instructions : ''}</div>
      {o.print_files.filter((f) => !f.deleted_at).map((f) => <div key={f.id} className="row between small"><span>{f.original_name} ({mb(f.size_bytes)})</span><button className="ghost sm" onClick={() => open(f.storage_path)}>Open</button></div>)}
      {o.orders && ['placed', 'accepted', 'preparing'].includes(o.orders.status) && <div className="row"><input style={{ width: 120 }} inputMode="decimal" placeholder="Price Rs" value={price[o.id] ?? (o.price_paise ? String(o.price_paise / 100) : '')} onChange={(e) => setPrice({ ...price, [o.id]: e.target.value })} /><button className="sm" onClick={() => quote(o.id)}>Set price</button></div>}
      <div className="row">{o.orders && (NEXT[o.orders.status] ?? []).map(([to, l]) => <button key={to} className={to === 'rejected' ? 'danger sm' : 'sm'} onClick={() => go(o.orders!.id, to)}>{l}</button>)}</div></div>))}</div>);
}
