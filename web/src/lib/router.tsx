import { createContext, useContext, useEffect, useState, type ReactNode, type MouseEvent } from 'react';

// Tiny History-API router. GitHub Pages serves 404.html (a copy of index.html) for deep links.
const BASE = (import.meta.env.BASE_URL || '/').replace(/\/$/, '');
const strip = (p: string) => (BASE && p.startsWith(BASE) ? p.slice(BASE.length) || '/' : p);
const Ctx = createContext<{ path: string; search: string; go: (to: string, replace?: boolean) => void }>({ path: '/', search: '', go: () => {} });

export function Router({ children }: { children: ReactNode }) {
  const [loc, setLoc] = useState({ path: strip(location.pathname), search: location.search });
  useEffect(() => {
    const h = () => setLoc({ path: strip(location.pathname), search: location.search });
    addEventListener('popstate', h);
    return () => removeEventListener('popstate', h);
  }, []);
  const go = (to: string, replace = false) => {
    history[replace ? 'replaceState' : 'pushState'](null, '', BASE + to);
    setLoc({ path: strip(location.pathname), search: location.search });
    scrollTo(0, 0);
  };
  return <Ctx.Provider value={{ ...loc, go }}>{children}</Ctx.Provider>;
}
export const useRoute = () => useContext(Ctx);
export function Link({ to, children, className, onClick }: { to: string; children: ReactNode; className?: string; onClick?: () => void }) {
  const { go } = useRoute();
  const click = (e: MouseEvent) => {
    if (e.metaKey || e.ctrlKey || e.shiftKey || e.button !== 0) return;
    e.preventDefault(); onClick?.(); go(to);
  };
  return <a href={BASE + to} className={className} onClick={click}>{children}</a>;
}
/** Match "/a/:id" patterns. Returns params or null. */
export function match(pattern: string, path: string): Record<string, string> | null {
  const a = pattern.split('/').filter(Boolean), b = path.split('/').filter(Boolean);
  if (a.length !== b.length) return null;
  const out: Record<string, string> = {};
  for (let i = 0; i < a.length; i++) {
    if (a[i].startsWith(':')) out[a[i].slice(1)] = decodeURIComponent(b[i]);
    else if (a[i] !== b[i]) return null;
  }
  return out;
}
