import { useState } from 'react';
import { Trash2 } from 'lucide-react';
import { supabase } from '../lib/supabase';
import { useAuth } from '../lib/auth';
import { useCart } from '../lib/cart';
import { useData } from '../lib/useData';
import { Link } from '../lib/router';
import { RequireAuth } from '../lib/guard';
import { Err, Ok, Field, Spinner, Empty } from '../ui';
import { errMsg, rupees, mb } from '../lib/format';
import type { Address, Product } from '../lib/types';

export function Account() { return <RequireAuth><Inner /></RequireAuth>; }
function Inner() {
  const { profile, session, refresh, signOut } = useAuth();
  const [name, setName] = useState(profile?.full_name ?? ''); const [phone, setPhone] = useState(profile?.phone ?? '');
  const [msg, setMsg] = useState<string | null>(null); const [err, setErr] = useState<string | null>(null);
  const addrs = useData(async () => ((await supabase.from('addresses').select('*').order('created_at')).data ?? []) as Address[], []);
  const usage = useData(async () => (await supabase.rpc('my_print_usage')).data as { files: number; bytes: number } | null, []);
  const [a, setA] = useState({ label: 'Home', recipient: '', phone: '', line1: '', landmark: '', pin: '847401' });
  const save = async () => { setErr(null); setMsg(null);
    const { error } = await supabase.from('profiles').update({ full_name: name.trim() || null, phone: phone.trim() || null }).eq('id', session!.user.id);
    if (error) setErr(errMsg(error)); else { setMsg('Profile saved'); await refresh(); } };
  const addAddr = async () => { setErr(null);
    const { error } = await supabase.from('addresses').insert({ user_id: session!.user.id, label: a.label, recipient: a.recipient, phone: a.phone, line1: a.line1, landmark: a.landmark || null, pin_code: a.pin, is_default: !addrs.data?.length });
    if (error) setErr(errMsg(error)); else { setA({ ...a, line1: '', landmark: '' }); addrs.reload(); } };
  const delAddr = async (id: string) => { await supabase.from('addresses').delete().eq('id', id); addrs.reload(); };
  return (<div className="stack"><h1>My account</h1><Err msg={err} /><Ok msg={msg} />
    <div className="card stack"><p className="muted">{profile?.email} - {profile?.role}</p>
      <div className="two"><Field label="Full name"><input value={name} maxLength={80} onChange={(e) => setName(e.target.value)} /></Field><Field label="Phone"><input inputMode="tel" value={phone} onChange={(e) => setPhone(e.target.value)} /></Field></div>
      <div className="row"><button onClick={save}>Save</button><Link to="/account/forgot" className="btn ghost">Change password</Link><button className="ghost" onClick={signOut}>Logout</button></div></div>
    <div className="row"><Link to="/orders" className="btn ghost">My orders</Link><Link to="/wishlist" className="btn ghost">Wishlist</Link>{profile?.role === 'customer' && <Link to="/apply" className="btn ghost">Become a partner</Link>}</div>
    <div className="card stack"><h2>Saved addresses</h2>{addrs.loading ? <Spinner /> : (addrs.data ?? []).map((x) => <div key={x.id} className="row between"><span>{x.label}: {x.recipient}, {x.line1}, {x.pin_code}</span><button className="ghost sm" aria-label="Delete address" onClick={() => delAddr(x.id)}><Trash2 size={14} /></button></div>)}
      <div className="two"><Field label="Label"><input value={a.label} onChange={(e) => setA({ ...a, label: e.target.value })} /></Field><Field label="Recipient"><input value={a.recipient} onChange={(e) => setA({ ...a, recipient: e.target.value })} /></Field></div>
      <div className="two"><Field label="Phone"><input value={a.phone} onChange={(e) => setA({ ...a, phone: e.target.value })} /></Field><Field label="PIN"><input value={a.pin} onChange={(e) => setA({ ...a, pin: e.target.value })} /></Field></div>
      <Field label="Address"><input value={a.line1} onChange={(e) => setA({ ...a, line1: e.target.value })} /></Field>
      <Field label="Landmark"><input value={a.landmark} onChange={(e) => setA({ ...a, landmark: e.target.value })} /></Field>
      <button className="sm" onClick={addAddr}>Add address</button></div>
    {usage.data && <p className="small muted">Your stored print files: {usage.data.files} ({mb(usage.data.bytes)})</p>}</div>);
}

export function Wishlist() { return <RequireAuth><WL /></RequireAuth>; }
function WL() {
  const cart = useCart();
  const { data, loading } = useData(async () => {
    const ids = [...cart.wishlist]; if (!ids.length) return [] as Product[];
    return ((await supabase.from('products').select('*').in('id', ids)).data ?? []) as Product[];
  }, [cart.wishlist.size]);
  return (<div className="stack"><h1>Wishlist</h1>{loading ? <Spinner /> : !data?.length ? <Empty>Nothing saved yet.</Empty> :
    data.map((p) => <div key={p.id} className="card row between"><span>{p.name} - {rupees(p.price_paise)}</span><span className="row"><button className="sm" onClick={() => cart.setQty(p.id, 1)}>Add to cart</button><button className="ghost sm" onClick={() => cart.toggleWish(p.id)}>Remove</button></span></div>)}</div>);
}
