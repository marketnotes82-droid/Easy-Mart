import type { ReactNode } from 'react';
import { useAuth } from './auth';
import { Link } from './router';
import type { Role } from './types';

/** UI convenience only. Real protection is RLS + RPC checks in the database. */
export function RequireAuth({ roles, children }: { roles?: Role[]; children: ReactNode }) {
  const { session, profile } = useAuth();
  if (!session) return <div className="card stack"><h2>Please login</h2><p>You need an account to use this page.</p><Link to="/account/login" className="btn">Login</Link> <Link to="/account/signup" className="btn ghost">Create account</Link></div>;
  if (profile?.status === 'blocked') return <div className="alert err">This account is blocked. Contact support.</div>;
  if (roles && (!profile || !roles.includes(profile.role))) return <div className="alert info">This page is not available for your account type.</div>;
  return <>{children}</>;
}
