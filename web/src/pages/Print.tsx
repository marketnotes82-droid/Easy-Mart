import { useRef, useState } from 'react';
import { Upload, Download, Trash2 } from 'lucide-react';
import { supabase } from '../lib/supabase';
import { useAuth } from '../lib/auth';
import { useData } from '../lib/useData';
import { RequireAuth } from '../lib/guard';
import { Err, Ok, Field, Spinner, Empty } from '../ui';
import { OrderBadge } from './Orders';
import { errMsg, mb, uuid, rupees, fmtDate } from '../lib/format';
import type { Partner } from '../lib/types';

const ALLOWED = ['application/pdf', 'image/jpeg', 'image/png', 'image/webp'];
interface PF { id: string; original_name: string; storage_path: string; size_bytes: number; deleted_at: string | null; delete_after: string | null }
interface PO { id: string; service: string; paper_size: string; copies: number; price_paise: number; created_at: string; orders: { code: string; status: string } | null; print_files: PF[]; partners: { name: string } | null }

export function PrintPage() { return <RequireAuth roles={['customer']}><Inner /></RequireAuth>; }
function Inner() {
  const { profile, session } = useAuth();
  const shops = useData(async () => ((await supabase.from('partners').select('*').eq('kind', 'print_shop').eq('is_open', true)).data ?? []) as Partner[], []);
  const cfg = useData(async () => { const r = (await supabase.from('settings').select('key,value')).data ?? []; const g = (k: string, d: number) => Number((r as { key: string; value: unknown }[]).find((x) => x.key === k)?.value ?? d);
    return { mb: g('print_max_file_mb', 20), files: g('print_max_files_per_order', 5), days: g('print_retention_days', 7) }; }, []);
  const mine = useData(async () => ((await supabase.from('print_orders').select('id, service, paper_size, copies, price_paise, created_at, orders(code,status), print_files(id, original_name, storage_path, size_bytes, deleted_at, delete_after), partners(name)').order('created_at', { ascending: false }).limit(30)).data ?? []) as unknown as PO[], []);
  const [f, setF] = useState({ partner: '', service: 'document', paper: 'A4', color: false, sides: 'single', copies: 1, notes: '', name: profile?.full_name ?? '', phone: profile?.phone ?? '', pin: '847401' });
  const [files, setFiles] = useState<File[]>([]);
  const [err, setErr] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null); const [busy, setBusy] = useState(false);
  const idem = useRef(uuid()); const input = useRef<HTMLInputElement>(null);
  const maxMb = cfg.data?.mb ?? 20, maxFiles = cfg.data?.files ?? 5;

  const pick = (list: FileList | null) => {
    if (!list) return; setErr(null);
    const next = [...files]; const seen = new Set(next.map((x) => x.name + x.size));
    for (const x of Array.from(list)) {
      if (!ALLOWED.includes(x.type)) { setErr(`${x.name}: only PDF, JPG, PNG or WebP files`); continue; }
      if (x.size > maxMb * 1048576) { setErr(`${x.name}: larger than ${maxMb} MB`); continue; }
      if (seen.has(x.name + x.size)) continue; // avoid duplicate uploads
      if (next.length >= maxFiles) { setErr(`Maximum ${maxFiles} files per order`); break; }
      next.push(x);
    }
    setFiles(next);
  };

  const submit = async () => {
    setErr(null); setOk(null);
    if (!f.partner) return setErr('Choose a print shop');
    if (!files.length) return setErr('Add at least one file');
    setBusy(true);
    try {
      const { data: poid, error } = await supabase.rpc('create_print_order', { p_partner: f.partner, p_service: f.service, p_paper: f.paper, p_color: f.color, p_sides: f.sides, p_copies: f.copies, p_instructions: f.notes, p_name: f.name, p_phone: f.phone, p_pin: f.pin, p_idem_key: idem.current });
      if (error) throw error;
      for (const file of files) {
        const ext = (file.name.split('.').pop() || 'bin').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5);
        const path = `${session!.user.id}/${poid}/${uuid()}.${ext}`;
        const up = await supabase.storage.from('print-files').upload(path, file, { contentType: file.type, upsert: false });
        if (up.error) throw up.error;
        const reg = await supabase.rpc('register_print_file', { p_print_order: poid, p_path: path, p_original_name: file.name });
        if (reg.error) throw reg.error;
      }
      setOk('Print order sent. Only you and the selected shop can open your files.'); setFiles([]); idem.current = uuid(); mine.reload();
    } catch (e) { setErr(errMsg(e)); } finally { setBusy(false); }
  };
  const open = async (p: string) => { const { data, error } = await supabase.storage.from('print-files').createSignedUrl(p, 60); if (error) setErr(errMsg(error)); else window.open(data.signedUrl, '_blank', 'noopener'); };
  const del = async (x: PF) => {
    if (!confirm('Delete this file permanently?')) return;
    const r = await supabase.storage.from('print-files').remove([x.storage_path]); if (r.error) return setErr(errMsg(r.error));
    await supabase.rpc('mark_my_print_file_deleted', { p_file: x.id }); mine.reload();
  };

  return (<div className="stack"><h1>Print &amp; Photo</h1>
    <p className="muted">Files are stored privately. Kept for {cfg.data?.days ?? 7} days after your order is closed, then removed. Up to {maxFiles} files, {maxMb} MB each (PDF, JPG, PNG, WebP).</p>
    <Err msg={err} /><Ok msg={ok} />
    <div className="card stack"><h2>New print order</h2>
      {shops.loading ? <Spinner /> : !shops.data?.length ? <Empty>No print shop is available yet.</Empty> :
        <Field label="Print shop"><select value={f.partner} onChange={(e) => setF({ ...f, partner: e.target.value })}><option value="">Select...</option>{shops.data.map((s) => <option key={s.id} value={s.id}>{s.name}{s.area_name ? ' - ' + s.area_name : ''}</option>)}</select></Field>}
      <div className="two"><Field label="Service"><select value={f.service} onChange={(e) => setF({ ...f, service: e.target.value })}><option value="document">Document</option><option value="photo">Photo</option><option value="poster">Poster</option><option value="other">Other</option></select></Field>
        <Field label="Paper size"><select value={f.paper} onChange={(e) => setF({ ...f, paper: e.target.value })}>{['A4', 'A3', '4x6', '5x7', '8x10', 'other'].map((x) => <option key={x}>{x}</option>)}</select></Field></div>
      <div className="two"><Field label="Sides"><select value={f.sides} onChange={(e) => setF({ ...f, sides: e.target.value })}><option value="single">Single</option><option value="double">Double</option></select></Field>
        <Field label="Copies"><input type="number" min={1} max={500} value={f.copies} onChange={(e) => setF({ ...f, copies: Math.max(1, Number(e.target.value) || 1) })} /></Field></div>
      <label><input type="checkbox" checked={f.color} onChange={(e) => setF({ ...f, color: e.target.checked })} /> Colour print</label>
      <Field label="Instructions (optional)"><textarea maxLength={500} rows={2} value={f.notes} onChange={(e) => setF({ ...f, notes: e.target.value })} /></Field>
      <div className="two"><Field label="Your name"><input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field><Field label="Phone"><input value={f.phone} onChange={(e) => setF({ ...f, phone: e.target.value })} /></Field></div>
      <input ref={input} type="file" multiple accept={ALLOWED.join(',')} hidden onChange={(e) => { pick(e.target.files); e.target.value = ''; }} />
      <div><button className="ghost" onClick={() => input.current?.click()}><Upload size={16} aria-hidden /> Choose files</button></div>
      {files.map((x, i) => <div key={i} className="row between small"><span>{x.name} ({mb(x.size)})</span><button className="ghost sm" onClick={() => setFiles(files.filter((_, j) => j !== i))}>Remove</button></div>)}
      <button disabled={busy} onClick={submit}>{busy ? 'Uploading...' : 'Send print order'}</button>
      <p className="small muted">The shop quotes the final price after reviewing your files. Pay at the shop (cash).</p></div>
    <div className="card stack"><h2>My print orders</h2>{mine.loading ? <Spinner /> : !mine.data?.length ? <Empty>No print orders yet.</Empty> : mine.data.map((o) => (
      <div key={o.id} className="stack" style={{ borderTop: '1px solid var(--line)', paddingTop: 10 }}>
        <div className="row between"><span><b>{o.orders?.code}</b> {o.partners?.name} - {o.service} {o.paper_size} x{o.copies} <span className="muted small">{fmtDate(o.created_at)}</span></span><span className="row">{o.orders && <OrderBadge s={o.orders.status} />}<b>{o.price_paise ? rupees(o.price_paise) : 'Awaiting quote'}</b></span></div>
        {o.print_files.map((x) => <div key={x.id} className="row between small"><span>{x.original_name} ({mb(x.size_bytes)}) {x.deleted_at && <em>- removed</em>}{x.delete_after && !x.deleted_at && <em className="muted"> - auto-delete {fmtDate(x.delete_after)}</em>}</span>
          {!x.deleted_at && <span className="row"><button className="ghost sm" aria-label="Open file" onClick={() => open(x.storage_path)}><Download size={14} /></button><button className="ghost sm" aria-label="Delete file" onClick={() => del(x)}><Trash2 size={14} /></button></span>}</div>)}
      </div>))}</div></div>);
}
