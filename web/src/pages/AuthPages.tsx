import { useEffect, useState, type FormEvent } from 'react';
import { supabase } from '../lib/supabase';
import { useRoute, Link } from '../lib/router';
import { Err, Ok, Field } from '../ui';
import { errMsg } from '../lib/format';

const BASE = (import.meta.env.BASE_URL || '/').replace(/\/$/, '');
const origin = () => location.origin + BASE;

export function Login() {
  const { go, search } = useRoute();
  const [email, setE] = useState(''); const [pw, setP] = useState(''); const [err, setErr] = useState<string | null>(null); const [busy, setBusy] = useState(false);
  const submit = async (ev: FormEvent) => { ev.preventDefault(); setBusy(true); setErr(null);
    const { error } = await supabase.auth.signInWithPassword({ email: email.trim(), password: pw });
    setBusy(false); if (error) setErr(error.message); else go(new URLSearchParams(search).get('next') || '/account'); };
  return (<form className="card stack" onSubmit={submit} style={{ maxWidth: 420, margin: '0 auto' }}><h1>Login</h1><Err msg={err} />
    <Field label="Email"><input type="email" required autoComplete="email" value={email} onChange={(e) => setE(e.target.value)} /></Field>
    <Field label="Password"><input type="password" required autoComplete="current-password" value={pw} onChange={(e) => setP(e.target.value)} /></Field>
    <button disabled={busy}>{busy ? 'Logging in...' : 'Login'}</button>
    <p className="small"><Link to="/account/forgot">Forgot password?</Link> - <Link to="/account/signup">Create account</Link></p></form>);
}

export function Signup() {
  const [f, setF] = useState({ name: '', email: '', pw: '' }); const [err, setErr] = useState<string | null>(null); const [ok, setOk] = useState<string | null>(null); const [busy, setBusy] = useState(false);
  const submit = async (ev: FormEvent) => { ev.preventDefault(); setErr(null); setOk(null);
    if (f.pw.length < 8) return setErr('Password must be at least 8 characters');
    setBusy(true);
    // Only full_name is sent. Role is assigned by the database trigger (always "customer").
    const { data, error } = await supabase.auth.signUp({ email: f.email.trim(), password: f.pw, options: { data: { full_name: f.name.trim() }, emailRedirectTo: origin() + '/account/login' } });
    setBusy(false);
    if (error) return setErr(error.message);
    setOk(data.session ? 'Account created. You are logged in.' : 'Account created. Check your email to confirm, then login.'); };
  return (<form className="card stack" onSubmit={submit} style={{ maxWidth: 420, margin: '0 auto' }}><h1>Create account</h1><Err msg={err} /><Ok msg={ok} />
    <Field label="Full name"><input required maxLength={80} autoComplete="name" value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} /></Field>
    <Field label="Email"><input type="email" required autoComplete="email" value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} /></Field>
    <Field label="Password (min 8 characters)"><input type="password" required minLength={8} autoComplete="new-password" value={f.pw} onChange={(e) => setF({ ...f, pw: e.target.value })} /></Field>
    <button disabled={busy}>{busy ? 'Creating...' : 'Sign up'}</button>
    <p className="small">Already registered? <Link to="/account/login">Login</Link></p></form>);
}

export function Forgot() {
  const [email, setE] = useState(''); const [msg, setMsg] = useState<string | null>(null); const [err, setErr] = useState<string | null>(null);
  const submit = async (ev: FormEvent) => { ev.preventDefault(); setErr(null);
    const { error } = await supabase.auth.resetPasswordForEmail(email.trim(), { redirectTo: origin() + '/account/update-password' });
    if (error) setErr(error.message); else setMsg('If this email has an account, a reset link has been sent.'); };
  return (<form className="card stack" onSubmit={submit} style={{ maxWidth: 420, margin: '0 auto' }}><h1>Reset password</h1><Err msg={err} /><Ok msg={msg} />
    <Field label="Email"><input type="email" required value={email} onChange={(e) => setE(e.target.value)} /></Field><button>Send reset link</button></form>);
}

export function UpdatePassword() {
  const { go } = useRoute(); const [pw, setPw] = useState(''); const [err, setErr] = useState<string | null>(null); const [ready, setReady] = useState(false);
  useEffect(() => { supabase.auth.getSession().then(({ data }) => setReady(!!data.session)); const h = () => setReady(true); addEventListener('em:recovery', h); return () => removeEventListener('em:recovery', h); }, []);
  const submit = async (ev: FormEvent) => { ev.preventDefault(); setErr(null);
    if (pw.length < 8) return setErr('Password must be at least 8 characters');
    try { const { error } = await supabase.auth.updateUser({ password: pw }); if (error) throw error; go('/account'); } catch (e) { setErr(errMsg(e)); } };
  if (!ready) return <div className="card"><p>Open this page from the link in your reset email.</p></div>;
  return (<form className="card stack" onSubmit={submit} style={{ maxWidth: 420, margin: '0 auto' }}><h1>Choose a new password</h1><Err msg={err} />
    <Field label="New password"><input type="password" required minLength={8} autoComplete="new-password" value={pw} onChange={(e) => setPw(e.target.value)} /></Field><button>Save password</button></form>);
}
