import { useEffect, useState } from 'react';
import { supabase } from '../lib/supabase';
import { useAuth } from '../lib/auth';
import { useData } from '../lib/useData';
import { RequireAuth } from '../lib/guard';
import { Err, Spinner, Empty, Badge } from '../ui';
import { errMsg, rupees } from '../lib/format';
import type { Task } from '../lib/types';

export function RiderPortal() { return <RequireAuth roles={['rider']}><Inner /></RequireAuth>; }
function Inner() {
  const { session } = useAuth(); const [err, setErr] = useState<string | null>(null);
  const { data, loading, reload } = useData(async () => ((await supabase.from('delivery_tasks').select('*').order('assigned_at', { ascending: false }).limit(50)).data ?? []) as Task[], []);
  const me = useData(async () => (await supabase.from('rider_profiles').select('is_available').maybeSingle()).data as { is_available: boolean } | null, []);
  useEffect(() => { const ch = supabase.channel('tasks').on('postgres_changes', { event: '*', schema: 'public', table: 'delivery_tasks', filter: `rider_id=eq.${session!.user.id}` }, reload).subscribe(); return () => { void supabase.removeChannel(ch); }; }, [session, reload]);
  const act = async (id: string, to: string) => { setErr(null); const { error } = await supabase.rpc('rider_set_delivery_status', { p_task: id, p_to: to }); if (error) setErr(errMsg(error)); reload(); };
  const toggle = async () => { await supabase.from('rider_profiles').update({ is_available: !me.data?.is_available }).eq('user_id', session!.user.id); me.reload(); };
  const open = (data ?? []).filter((t) => ['assigned', 'picked_up'].includes(t.status)); const done = (data ?? []).filter((t) => !['assigned', 'picked_up'].includes(t.status));
  return (<div className="stack"><div className="row between"><h1>My deliveries</h1><button className="ghost" onClick={toggle}>{me.data?.is_available ? 'Available (tap to pause)' : 'Paused (tap to go available)'}</button></div><Err msg={err} />
    {loading ? <Spinner /> : !open.length ? <Empty>No active deliveries. New tasks appear here automatically.</Empty> : open.map((t) => (
      <div key={t.id} className="card stack"><div className="row between"><b>{t.order_code}</b><Badge>{t.status === 'assigned' ? 'Go to pickup' : 'Out for delivery'}</Badge></div>
        <div><b>Pickup:</b> {t.pickup_name}{t.pickup_address ? ', ' + t.pickup_address : ''}</div>
        <div><b>Drop:</b> {t.drop_name}, {t.drop_address}{t.drop_landmark ? ' (' + t.drop_landmark + ')' : ''} - <a href={'tel:' + t.drop_phone}>{t.drop_phone}</a></div>
        <div><b>Collect:</b> {rupees(t.collect_paise)} cash</div>
        <div className="row">{t.status === 'assigned' && <button onClick={() => act(t.id, 'picked_up')}>Picked up</button>}{t.status === 'picked_up' && <button onClick={() => act(t.id, 'delivered')}>Delivered</button>}<button className="danger" onClick={() => act(t.id, 'failed')}>Cannot deliver</button></div></div>))}
    {done.length > 0 && <div className="card"><h3>History</h3>{done.map((t) => <div key={t.id} className="row between small"><span>{t.order_code}</span><span>{t.status}</span></div>)}</div>}</div>);
}
