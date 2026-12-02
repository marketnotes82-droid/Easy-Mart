import { Store, Utensils, Printer, MapPin } from 'lucide-react';
import { Link } from '../lib/router';
import { supabase } from '../lib/supabase';
import { useData } from '../lib/useData';

export function Home() {
  const areas = useData(async () => (await supabase.from('service_areas').select('area_name').eq('is_active', true).order('area_name')).data ?? [], []);
  return (
    <div className="stack">
      <section className="hero">
        <h1>Local grocery, food and printing in one place</h1>
        <p>Order from shops, restaurants and print points in Andhra, Dakhjari, Palar and Thadhi. Cash on delivery. This is a learning platform built to practise a real local-commerce workflow.</p>
        <p className="row"><Link to="/grocery" className="btn">Shop grocery</Link><Link to="/food" className="btn">Order food</Link><Link to="/print" className="btn">Print &amp; photo</Link></p>
      </section>
      <div className="grid">
        <Link to="/grocery" className="card"><Store aria-hidden /><h3>Grocery</h3><p className="muted">Daily needs from local shops.</p></Link>
        <Link to="/food" className="card"><Utensils aria-hidden /><h3>Food</h3><p className="muted">Menus from local restaurants.</p></Link>
        <Link to="/print" className="card"><Printer aria-hidden /><h3>Print &amp; Photo</h3><p className="muted">Upload files privately; your chosen print shop sees only your files.</p></Link>
      </div>
      <div className="card"><h3><MapPin size={16} aria-hidden /> Service area: PIN 847401</h3>
        <p className="muted">{(areas.data ?? []).map((a: { area_name: string }) => a.area_name).join(', ') || 'Andhra, Dakhjari, Palar, Thadhi'}</p></div>
    </div>
  );
}
export const NotFound = () => <div className="card stack"><h1>Page not found</h1><Link to="/" className="btn">Go home</Link></div>;
export const SetupNeeded = () => (
  <div className="card stack"><h1>Backend not configured</h1>
    <p>Set <code>VITE_SUPABASE_URL</code> and <code>VITE_SUPABASE_ANON_KEY</code> (see <code>.env.example</code> and <code>docs/SETUP.md</code>), then rebuild.</p></div>
);
