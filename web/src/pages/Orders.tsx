import { useEffect } from 'react';
import { supabase } from '../lib/supabase';
import { useData } from '../lib/useData';
import { useAuth } from '../lib/auth';
import { Link } from '../lib/router';
import { RequireAuth } from '../lib/guard';
import { rupees, fmtDate, STATUS_LABEL, errMsg } from '../lib/format';
import type { Order, OrderItem } from '../lib/types';
import { Spinner, Err, Empty, Badge } from '../ui';
import { useState } from 'react';

export const OrderBadge = ({ s }: { s: string }) => <Badge tone={s === 'cancelled' || s === 'rejected' ? 'bad' : s === 'placed' ? 'warn' : undefined}>{STATUS_LABEL[s] ?? s}</Badge>;

export function Orders() { return <RequireAuth roles={['customer']}><List /></RequireAuth>; }
function List() {
  const { session } = useAuth();
  const { data, error, loading, reload } = useData(async () => {
    const { data, error } = await supabase.from('orders').select('*').order('placed_at', { ascending: false }).limit(100);
    if (error) throw error; return data as Order[];
  }, []);
  useEffect(() => {
    const ch = supabase.channel('my-orders').on('postgres_changes', { event: '*', schema: 'public', table: 'orders', filter: `customer_id=eq.${session!.user.id}` }, reload).subscribe();
    return () => { void supabase.removeChannel(ch); };
  }, [session, reload]);
  return (<div className="stack"><h1>My orders</h1><Err msg={error} />
    {loading ? <Spinner /> : !data?.length ? <Empty>No orders yet.</Empty> : data.map((o) => (
      <Link key={o.id} to={'/orders/' + o.id} className="card row between"><span><b>{o.code}</b> <span className="muted small">{fmtDate(o.placed_at)} - {o.kind}</span></span><span className="row"><OrderBadge s={o.status} /><b>{rupees(o.total_paise)}</b></span></Link>))}</div>);
}

export function OrderDetail({ id }: { id: string }) { return <RequireAuth roles={['customer']}><Detail id={id} /></RequireAuth>; }
function Detail({ id }: { id: string }) {
  const [err, setErr] = useState<string | null>(null);
  const { data, error, loading, reload } = useData(async () => {
    const [o, i, e] = await Promise.all([
      supabase.from('orders').select('*, partners(name)').eq('id', id).maybeSingle(),
      supabase.from('order_items').select('*').eq('order_id', id),
      supabase.from('order_events').select('*').eq('order_id', id).order('created_at'),
    ]);
    if (o.error) throw o.error;
    return { o: o.data as (Order & { partners: { name: string } }) | null, items: (i.data ?? []) as OrderItem[], events: (e.data ?? []) as { id: number; status: string; created_at: string }[] };
  }, [id]);
  useEffect(() => {
    const ch = supabase.channel('order-' + id).on('postgres_changes', { event: '*', schema: 'public', table: 'orders', filter: `id=eq.${id}` }, reload)
      .on('postgres_changes', { event: 'INSERT', schema: 'public', table: 'order_events', filter: `order_id=eq.${id}` }, reload).subscribe();
    return () => { void supabase.removeChannel(ch); };
  }, [id, reload]);
  const cancel = async () => { const { error } = await supabase.rpc('set_order_status', { p_order: id, p_to: 'cancelled', p_note: 'Cancelled by customer' }); if (error) setErr(errMsg(error)); reload(); };
  if (loading) return <Spinner />;
  if (!data?.o) return <Empty>Order not found. <Link to="/orders">Back</Link></Empty>;
  const { o, items, events } = data;
  return (<div className="stack"><Link to="/orders">&larr; All orders</Link><h1>{o.code} <OrderBadge s={o.status} /></h1><Err msg={error || err} />
    <div className="card"><p className="muted">From {o.partners?.name} - {fmtDate(o.placed_at)} - Payment: cash on delivery ({o.payment_status})</p>
      {items.length > 0 && <table><tbody>{items.map((it) => <tr key={it.id}><td>{it.name}{it.unit ? ' (' + it.unit + ')' : ''}</td><td>x{it.qty}</td><td className="right">{rupees(it.qty * it.price_paise)}</td></tr>)}</tbody></table>}
      <p className="right">Items {rupees(o.subtotal_paise)} + delivery {rupees(o.delivery_fee_paise)} = <b>{rupees(o.total_paise)}</b></p>
      {o.status === 'placed' && <button className="danger" onClick={cancel}>Cancel order</button>}</div>
    <div className="card"><h3>Timeline</h3><ul>{events.map((e) => <li key={e.id}>{STATUS_LABEL[e.status] ?? e.status} <span className="muted small">{fmtDate(e.created_at)}</span></li>)}</ul></div></div>);
}
