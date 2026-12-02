import { useState } from 'react';
import { supabase } from '../lib/supabase';
import { useAuth } from '../lib/auth';
import { useData } from '../lib/useData';
import { RequireAuth } from '../lib/guard';
import { Err, Ok, Spinner, Empty, Tabs, Badge } from '../ui';
import { OrderBadge } from './Orders';
import { errMsg, rupees, fmtDate, mb } from '../lib/format';

type Tab = 'apps' | 'orders' | 'partners' | 'users' | 'areas' | 'settings' | 'storage' | 'audit';
export function AdminPortal() { return <RequireAuth roles={['admin', 'support']}><Inner /></RequireAuth>; }

function useAct() {
  const [err, setErr] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null);
  const run = async (p: PromiseLike<{ error: { message: string } | null }>, done?: () => void, msg?: string) => { setErr(null); setOk(null); const { error } = await p; if (error) setErr(errMsg(error)); else { if (msg) setOk(msg); done?.(); } };
  return { err, ok, run, setErr };
}

function Inner() {
  const { profile } = useAuth(); const isAdmin = profile?.role === 'admin';
  const [tab, setTab] = useState<Tab>('orders');
  const tabs: [Tab, string][] = isAdmin ? [['orders', 'Orders'], ['apps', 'Applications'], ['partners', 'Partners & riders'], ['users', 'Customers'], ['areas', 'Service areas'], ['settings', 'Settings'], ['storage', 'Storage'], ['audit', 'Audit log']] : [['orders', 'Orders'], ['users', 'Customers'], ['storage', 'Usage']];
  return (<div className="stack"><h1>{isAdmin ? 'Admin' : 'Support'}</h1><Tabs tabs={tabs} value={tab} onChange={setTab} />
    {tab === 'orders' && <OrdersTab isAdmin={isAdmin} />}{tab === 'apps' && <Apps />}{tab === 'partners' && <Partners />}{tab === 'users' && <Users isAdmin={isAdmin} />}
    {tab === 'areas' && <Areas />}{tab === 'settings' && <Settings />}{tab === 'storage' && <Storage isAdmin={isAdmin} />}{tab === 'audit' && <Audit />}</div>);
}

interface O { id: string; code: string; kind: string; status: string; total_paise: number; placed_at: string; partners: { name: string } | null; delivery_tasks: { status: string; rider_id: string }[] }
function OrdersTab({ isAdmin }: { isAdmin: boolean }) {
  const [filter, setFilter] = useState('open'); const a = useAct(); const [rider, setRider] = useState<Record<string, string>>({});
  const { data, loading, reload } = useData(async () => { let q = supabase.from('orders').select('id, code, kind, status, total_paise, placed_at, partners(name), delivery_tasks(status, rider_id)').order('placed_at', { ascending: false }).limit(100);
    if (filter === 'open') q = q.not('status', 'in', '(delivered,cancelled,rejected)'); return (await q).data as unknown as O[] ?? []; }, [filter]);
  const riders = useData(async () => ((await supabase.from('rider_profiles').select('user_id, phone, status, profiles(full_name, email)').eq('status', 'approved')).data ?? []) as unknown as { user_id: string; phone: string; profiles: { full_name: string | null; email: string | null } }[], []);
  return (<div className="stack"><div className="row"><select style={{ width: 180 }} value={filter} onChange={(e) => setFilter(e.target.value)}><option value="open">Open orders</option><option value="all">All orders</option></select></div><Err msg={a.err} />
    {loading ? <Spinner /> : !data?.length ? <Empty>No orders.</Empty> : data.map((o) => (
      <div key={o.id} className="card stack"><div className="row between"><span><b>{o.code}</b> {o.kind} - {o.partners?.name} <span className="muted small">{fmtDate(o.placed_at)}</span></span><span className="row"><OrderBadge s={o.status} /><b>{rupees(o.total_paise)}</b></span></div>
        <div className="row">{['placed', 'accepted', 'preparing', 'ready', 'out_for_delivery'].includes(o.status) && <button className="danger sm" onClick={() => a.run(supabase.rpc('set_order_status', { p_order: o.id, p_to: 'cancelled', p_note: 'Cancelled by staff' }), reload)}>Cancel</button>}
          {isAdmin && o.kind !== 'print' && ['accepted', 'preparing', 'ready'].includes(o.status) && <>
            <select style={{ width: 220 }} value={rider[o.id] ?? ''} onChange={(e) => setRider({ ...rider, [o.id]: e.target.value })}><option value="">Select rider...</option>{(riders.data ?? []).map((r) => <option key={r.user_id} value={r.user_id}>{r.profiles?.full_name || r.profiles?.email}</option>)}</select>
            <button className="sm" disabled={!rider[o.id]} onClick={() => a.run(supabase.rpc('assign_rider', { p_order: o.id, p_rider: rider[o.id] }), reload, 'Rider assigned')}>{o.delivery_tasks?.length ? 'Reassign' : 'Assign rider'}</button></>}
          {o.delivery_tasks?.length > 0 && <Badge>Rider task: {o.delivery_tasks[0].status}</Badge>}</div></div>))}</div>);
}

interface App { id: string; kind: string; business_name: string; phone: string; address: string; area_name: string | null; details: string | null; status: string; created_at: string }
function Apps() {
  const a = useAct(); const [note, setNote] = useState<Record<string, string>>({});
  const { data, loading, reload } = useData(async () => ((await supabase.from('partner_applications').select('*').order('created_at', { ascending: false }).limit(100)).data ?? []) as App[], []);
  const review = (id: string, yes: boolean) => a.run(supabase.rpc('review_application', { p_app: id, p_approve: yes, p_note: note[id] || null }), reload, yes ? 'Approved' : 'Rejected');
  return (<div className="stack"><Err msg={a.err} /><Ok msg={a.ok} />{loading ? <Spinner /> : !data?.length ? <Empty>No applications.</Empty> : data.map((x) => (
    <div key={x.id} className="card stack"><div className="row between"><b>{x.business_name} ({x.kind})</b><Badge tone={x.status === 'pending' ? 'warn' : x.status === 'rejected' ? 'bad' : undefined}>{x.status}</Badge></div>
      <div className="small">{x.phone} - {x.address}{x.area_name ? ', ' + x.area_name : ''} {x.details ? ' - ' + x.details : ''}</div>
      {x.status === 'pending' && <div className="row"><input placeholder="Note (optional)" value={note[x.id] ?? ''} onChange={(e) => setNote({ ...note, [x.id]: e.target.value })} /><button className="sm" onClick={() => review(x.id, true)}>Approve</button><button className="danger sm" onClick={() => review(x.id, false)}>Reject</button></div>}</div>))}</div>);
}

function Partners() {
  const a = useAct();
  const p = useData(async () => ((await supabase.from('partners').select('id, name, kind, status, area_name').order('created_at', { ascending: false })).data ?? []) as { id: string; name: string; kind: string; status: string; area_name: string | null }[], []);
  const r = useData(async () => ((await supabase.from('rider_profiles').select('user_id, vehicle, phone, status, profiles(full_name, email)')).data ?? []) as unknown as { user_id: string; vehicle: string | null; phone: string; status: string; profiles: { full_name: string | null; email: string | null } }[], []);
  return (<div className="stack"><Err msg={a.err} /><h2>Shops, restaurants, print shops</h2>{p.loading ? <Spinner /> : !p.data?.length ? <Empty>None yet.</Empty> : p.data.map((x) => (
    <div key={x.id} className="card row between"><span>{x.name} ({x.kind}) {x.area_name}</span><span className="row"><Badge tone={x.status === 'approved' ? undefined : 'bad'}>{x.status}</Badge><button className="ghost sm" onClick={() => a.run(supabase.rpc('admin_set_partner_status', { p_partner: x.id, p_status: x.status === 'approved' ? 'suspended' : 'approved' }), p.reload)}>{x.status === 'approved' ? 'Suspend' : 'Restore'}</button></span></div>))}
    <h2>Riders</h2>{r.loading ? <Spinner /> : !r.data?.length ? <Empty>None yet.</Empty> : r.data.map((x) => (
      <div key={x.user_id} className="card row between"><span>{x.profiles?.full_name || x.profiles?.email} - {x.phone} {x.vehicle}</span><span className="row"><Badge tone={x.status === 'approved' ? undefined : 'bad'}>{x.status}</Badge><button className="ghost sm" onClick={() => a.run(supabase.rpc('admin_set_rider_status', { p_rider: x.user_id, p_status: x.status === 'approved' ? 'suspended' : 'approved' }), r.reload)}>{x.status === 'approved' ? 'Suspend' : 'Restore'}</button></span></div>))}</div>);
}

function Users({ isAdmin }: { isAdmin: boolean }) {
  const a = useAct(); const [q, setQ] = useState(''); const [sup, setSup] = useState('');
  const { data, loading, reload } = useData(async () => ((await supabase.from('profiles').select('id, email, full_name, phone, role, status, created_at').order('created_at', { ascending: false }).limit(200)).data ?? []) as { id: string; email: string | null; full_name: string | null; phone: string | null; role: string; status: string; created_at: string }[], []);
  const shown = (data ?? []).filter((u) => (u.email + ' ' + u.full_name).toLowerCase().includes(q.toLowerCase()));
  return (<div className="stack"><Err msg={a.err} /><Ok msg={a.ok} /><input placeholder="Search by name or email" value={q} onChange={(e) => setQ(e.target.value)} />
    {isAdmin && <div className="card row"><input placeholder="Email of existing user to make support staff" value={sup} onChange={(e) => setSup(e.target.value)} /><button className="sm" onClick={() => a.run(supabase.rpc('admin_set_support', { p_email: sup, p_on: true }), reload, 'Support access granted')}>Make support</button></div>}
    {loading ? <Spinner /> : <div className="card"><table><thead><tr><th>User</th><th>Role</th><th>Status</th>{isAdmin && <th />}</tr></thead><tbody>{shown.map((u) => (
      <tr key={u.id}><td>{u.full_name || '-'}<div className="small muted">{u.email} {u.phone}</div></td><td>{u.role}</td><td>{u.status}</td>
        {isAdmin && <td>{u.role !== 'admin' && <button className="ghost sm" onClick={() => a.run(supabase.rpc('admin_set_user_status', { p_user: u.id, p_status: u.status === 'active' ? 'blocked' : 'active' }), reload)}>{u.status === 'active' ? 'Block' : 'Unblock'}</button>}</td>}</tr>))}</tbody></table></div>}</div>);
}

function Areas() {
  const a = useAct(); const [f, setF] = useState({ pin: '847401', name: '' });
  const { data, loading, reload } = useData(async () => ((await supabase.from('service_areas').select('*').order('pin_code')).data ?? []) as { id: number; pin_code: string; area_name: string; is_active: boolean }[], []);
  return (<div className="stack"><Err msg={a.err} /><div className="card row"><input style={{ width: 120 }} value={f.pin} onChange={(e) => setF({ ...f, pin: e.target.value })} aria-label="PIN" /><input placeholder="Area name" value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} />
    <button className="sm" onClick={() => a.run(supabase.from('service_areas').insert({ pin_code: f.pin, area_name: f.name }), () => { setF({ ...f, name: '' }); reload(); })}>Add area</button></div>
    {loading ? <Spinner /> : (data ?? []).map((x) => <div key={x.id} className="card row between"><span>{x.pin_code} - {x.area_name}</span><button className="ghost sm" onClick={() => a.run(supabase.from('service_areas').update({ is_active: !x.is_active }).eq('id', x.id), reload)}>{x.is_active ? 'Disable' : 'Enable'}</button></div>)}</div>);
}

function Settings() {
  const a = useAct(); const [edit, setEdit] = useState<Record<string, string>>({});
  const { data, loading, reload } = useData(async () => ((await supabase.from('settings').select('*').order('key')).data ?? []) as { key: string; value: unknown; description: string | null }[], []);
  const save = (k: string) => { let v: unknown; try { v = JSON.parse(edit[k]); } catch { return a.setErr('Value must be valid JSON (numbers like 2000, strings like "text")'); } return a.run(supabase.from('settings').update({ value: v, updated_at: new Date().toISOString() }).eq('key', k), reload, 'Saved'); };
  return (<div className="stack"><Err msg={a.err} /><Ok msg={a.ok} />{loading ? <Spinner /> : (data ?? []).map((s) => (
    <div key={s.key} className="card stack"><div><b>{s.key}</b><div className="small muted">{s.description}</div></div><div className="row"><input value={edit[s.key] ?? JSON.stringify(s.value)} onChange={(e) => setEdit({ ...edit, [s.key]: e.target.value })} /><button className="sm" onClick={() => save(s.key)}>Save</button></div></div>))}</div>);
}

function Storage({ isAdmin }: { isAdmin: boolean }) {
  const a = useAct(); const [busy, setBusy] = useState(false);
  const u = useData(async () => { const r = await supabase.rpc('admin_usage'); if (r.error) throw r.error; return r.data as { db_bytes: number; db_limit_bytes: number; storage_bytes: number; storage_limit_bytes: number; storage_files: number; note: string }; }, []);
  const clean = async () => { setBusy(true); a.setErr(null);
    try { const { data, error } = await supabase.rpc('list_expired_print_files', { p_limit: 200 }); if (error) throw error;
      const rows = (data ?? []) as { id: string; storage_path: string }[]; if (!rows.length) { a.setErr('Nothing to clean up.'); return; }
      const rm = await supabase.storage.from('print-files').remove(rows.map((r) => r.storage_path)); if (rm.error) throw rm.error; // Storage API, never SQL
      const mk = await supabase.rpc('mark_print_files_deleted', { p_ids: rows.map((r) => r.id) }); if (mk.error) throw mk.error;
      a.setErr(null); alert(`Removed ${rows.length} expired print file(s).`); u.reload();
    } catch (e) { a.setErr(errMsg(e)); } finally { setBusy(false); } };
  const bar = (used: number, lim: number) => { const pc = Math.min(100, (used / lim) * 100); return <><div className="bar" aria-hidden><i style={{ width: pc + '%', background: pc > 80 ? 'var(--bad)' : undefined }} /></div><div className="small">{mb(used)} of {mb(lim)} ({pc.toFixed(1)}%)</div></>; };
  return (<div className="stack"><Err msg={a.err || u.error} />{u.loading ? <Spinner /> : u.data && <>
    <div className="card stack"><h3>Database</h3>{bar(u.data.db_bytes, u.data.db_limit_bytes)}<h3>File storage ({u.data.storage_files} files)</h3>{bar(u.data.storage_bytes, u.data.storage_limit_bytes)}<p className="small muted">{u.data.note}</p></div>
    {isAdmin && <div className="card stack"><h3>Print file retention</h3><p className="small muted">Deletes files whose retention period has passed, using the Storage API.</p><div><button disabled={busy} onClick={clean}>{busy ? 'Cleaning...' : 'Delete expired print files now'}</button></div></div>}</>}</div>);
}

function Audit() {
  const { data, loading } = useData(async () => ((await supabase.from('audit_log').select('id, action, table_name, row_key, created_at').order('created_at', { ascending: false }).limit(100)).data ?? []) as { id: number; action: string; table_name: string; row_key: string; created_at: string }[], []);
  return loading ? <Spinner /> : <div className="card"><table><tbody>{(data ?? []).map((l) => <tr key={l.id}><td>{fmtDate(l.created_at)}</td><td>{l.action}</td><td>{l.table_name}</td><td className="small muted">{l.row_key}</td></tr>)}</tbody></table></div>;
}
