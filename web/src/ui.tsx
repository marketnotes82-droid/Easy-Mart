import type { ReactNode } from 'react';
import { Loader2 } from 'lucide-react';

export const Spinner = () => <div className="empty"><Loader2 className="spin" size={22} aria-label="Loading" /></div>;
export const Err = ({ msg }: { msg: string | null }) => (msg ? <div className="alert err" role="alert">{msg}</div> : null);
export const Ok = ({ msg }: { msg: string | null }) => (msg ? <div className="alert ok" role="status">{msg}</div> : null);
export const Empty = ({ children }: { children: ReactNode }) => <div className="empty">{children}</div>;
export function Field({ label, children }: { label: string; children: ReactNode }) {
  return <div className="field"><label>{label}{children}</label></div>;
}
export function Tabs<T extends string>({ tabs, value, onChange }: { tabs: [T, string][]; value: T; onChange: (t: T) => void }) {
  return <div className="tabs" role="tablist">{tabs.map(([k, l]) => <button key={k} role="tab" aria-selected={value === k} className={value === k ? 'on' : ''} onClick={() => onChange(k)}>{l}</button>)}</div>;
}
export const Badge = ({ children, tone }: { children: ReactNode; tone?: 'warn' | 'bad' }) => <span className={'badge ' + (tone || '')}>{children}</span>;
