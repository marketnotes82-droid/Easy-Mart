import { useState } from 'react';
import { supabase } from '../lib/supabase';
import { useAuth } from '../lib/auth';
import { useData } from '../lib/useData';
import { RequireAuth } from '../lib/guard';
import { Err, Ok, Field, Spinner } from '../ui';
import { errMsg, fmtDate } from '../lib/format';

export function Apply() { return <RequireAuth><Inner /></RequireAuth>; }
function Inner() {
  const { profile } = useAuth();
  const apps = useData(async () => ((await supabase.from('partner_applications').select('*').order('created_at', { ascending: false })).data ?? []) as { id: string; kind: string; business_name: string; status: string; review_note: string | null; created_at: string }[], []);
  const areas = useData(async () => ((await supabase.from('service_areas').select('area_name,pin_code').eq('is_active', true)).data ?? []) as { area_name: string; pin_code: string }[], []);
  const [f, setF] = useState({ kind: 'shop', name: '', phone: '', address: '', area: 'Andhra', pin: '847401', details: '' });
  const [err, setErr] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null);
  const submit = async () => { setErr(null); setOk(null);
    const { error } = await supabase.rpc('apply_partner', { p_kind: f.kind, p_business_name: f.name, p_phone: f.phone, p_address: f.address, p_area: f.area, p_pin: f.pin, p_details: f.details || null });
    if (error) setErr(errMsg(error)); else { setOk('Application sent. An admin will review it. You will see the result here.'); apps.reload(); } };
  const pending = apps.data?.some((a) => a.status === 'pending');
  if (profile && profile.role !== 'customer') return <div className="alert info">Your account already has the role "{profile.role}".</div>;
  return (<div className="stack"><h1>Become a partner</h1>
    <p className="muted">Apply with your normal customer account. An admin approves applications; your role cannot be chosen by you.</p>
    <Err msg={err} /><Ok msg={ok} />
    {!pending && <div className="card stack">
      <Field label="I am a..."><select value={f.kind} onChange={(e) => setF({ ...f, kind: e.target.value })}><option value="shop">Grocery shop (seller)</option><option value="restaurant">Restaurant</option><option value="print_shop">Print &amp; photo shop</option><option value="rider">Delivery rider</option></select></Field>
      <Field label={f.kind === 'rider' ? 'Your name' : 'Business name'}><input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
      <div className="two"><Field label="Phone"><input inputMode="tel" value={f.phone} onChange={(e) => setF({ ...f, phone: e.target.value })} /></Field>
        <Field label="Area"><select value={f.area} onChange={(e) => setF({ ...f, area: e.target.value })}>{(areas.data ?? []).map((a) => <option key={a.area_name}>{a.area_name}</option>)}</select></Field></div>
      <Field label="Address"><input value={f.address} onChange={(e) => setF({ ...f, address: e.target.value })} /></Field>
      <Field label={f.kind === 'rider' ? 'Vehicle (e.g. bike, cycle)' : 'About your business (optional)'}><input value={f.details} onChange={(e) => setF({ ...f, details: e.target.value })} /></Field>
      <button onClick={submit}>Submit application</button></div>}
    <h2>My applications</h2>{apps.loading ? <Spinner /> : (apps.data ?? []).map((a) => <div key={a.id} className="card row between"><span>{a.business_name} ({a.kind}) <span className="muted small">{fmtDate(a.created_at)}</span></span><span>{a.status}{a.review_note ? ' - ' + a.review_note : ''}</span></div>)}</div>);
}
