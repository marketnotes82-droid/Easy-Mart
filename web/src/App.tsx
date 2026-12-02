import { useEffect, type ReactNode } from 'react';
import { ShoppingCart, User, Store, Utensils, Printer } from 'lucide-react';
import { Router, Link, useRoute, match } from './lib/router';
import { AuthProvider, useAuth } from './lib/auth';
import { CartProvider, useCart } from './lib/cart';
import { isConfigured } from './lib/supabase';
import { Spinner } from './ui';
import { Home, NotFound, SetupNeeded } from './pages/Home';
import { Catalog } from './pages/Catalog';
import { CartPage } from './pages/Cart';
import { Orders, OrderDetail } from './pages/Orders';
import { Login, Signup, Forgot, UpdatePassword } from './pages/AuthPages';
import { Account, Wishlist } from './pages/Account';
import { PrintPage } from './pages/Print';
import { Apply } from './pages/Apply';
import { PartnerPortal } from './pages/Partner';
import { RiderPortal } from './pages/Rider';
import { AdminPortal } from './pages/Admin';

function setMeta(title: string, desc: string) {
  document.title = title;
  document.querySelector('meta[name="description"]')?.setAttribute('content', desc);
}

function Shell({ children }: { children: ReactNode }) {
  const { profile, session } = useAuth();
  const { count } = useCart();
  const { path } = useRoute();
  const portal = profile && ['seller', 'restaurant', 'print_shop'].includes(profile.role) ? '/partner'
    : profile?.role === 'rider' ? '/rider' : profile && ['admin', 'support'].includes(profile.role) ? '/admin' : null;
  const on = (p: string) => (path === p || path.startsWith(p + '/') ? 'on' : '');
  return (
    <>
      <header className="top"><div className="wrap">
        <Link to="/" className="brand"><Store size={20} aria-hidden /> Easy Mart</Link>
        <nav className="main" aria-label="Main">
          <Link to="/grocery" className={on('/grocery')}><Store size={15} aria-hidden /> Grocery</Link>
          <Link to="/food" className={on('/food')}><Utensils size={15} aria-hidden /> Food</Link>
          <Link to="/print" className={on('/print')}><Printer size={15} aria-hidden /> Print &amp; Photo</Link>
          {portal && <Link to={portal} className={on(portal)}>My portal</Link>}
        </nav>
        <span className="pin" title="Service area">PIN 847401</span>
        <Link to="/cart" className={on('/cart')}><ShoppingCart size={18} aria-label="Cart" /> {count > 0 && <b>{count}</b>}</Link>
        <Link to={session ? '/account' : '/account/login'}><User size={18} aria-label="Account" /> {session ? '' : 'Login'}</Link>
      </div></header>
      <main><div className="wrap">{children}</div></main>
      <footer><div className="wrap">
        <p><b>Easy Mart</b> serves Andhra, Dakhjari, Palar and Thadhi (PIN 847401). This is a learning and demonstration platform; it is not a registered business and no real payments are taken (cash on delivery only).</p>
        <p><Link to="/apply">Become a seller, restaurant, print shop or rider</Link></p>
      </div></footer>
    </>
  );
}

function Routes() {
  const { path } = useRoute();
  const { loading } = useAuth();
  useEffect(() => { setMeta('Easy Mart - Grocery, Food and Print delivery in 847401', 'Hyperlocal grocery, food and print and photo ordering for Andhra, Dakhjari, Palar and Thadhi.'); }, [path]);
  if (!isConfigured) return <SetupNeeded />;
  if (loading) return <Spinner />;
  let m: Record<string, string> | null;
  if (path === '/') return <Home />;
  if (path === '/grocery') return <Catalog kind="shop" />;
  if (path === '/food') return <Catalog kind="restaurant" />;
  if (path === '/cart') return <CartPage />;
  if (path === '/orders') return <Orders />;
  if ((m = match('/orders/:id', path))) return <OrderDetail id={m.id} />;
  if (path === '/account') return <Account />;
  if (path === '/account/login') return <Login />;
  if (path === '/account/signup') return <Signup />;
  if (path === '/account/forgot') return <Forgot />;
  if (path === '/account/update-password') return <UpdatePassword />;
  if (path === '/wishlist') return <Wishlist />;
  if (path === '/print') return <PrintPage />;
  if (path === '/apply') return <Apply />;
  if (path === '/partner') return <PartnerPortal />;
  if (path === '/rider') return <RiderPortal />;
  if (path === '/admin') return <AdminPortal />;
  return <NotFound />;
}

export function App() {
  return (
    <Router><AuthProvider><CartProvider><Shell><Routes /></Shell></CartProvider></AuthProvider></Router>
  );
}
