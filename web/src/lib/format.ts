export const rupees = (paise: number) => '₹' + (paise / 100).toLocaleString('en-IN', { minimumFractionDigits: paise % 100 ? 2 : 0, maximumFractionDigits: 2 });
export const toPaise = (rs: string | number) => Math.round(Number(rs) * 100);
export const fmtDate = (s: string) => new Date(s).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' });
export const mb = (b: number) => (b / 1048576).toFixed(1) + ' MB';
export const uuid = () => (crypto.randomUUID ? crypto.randomUUID() : String(Date.now()) + Math.random().toString(16).slice(2));
export const errMsg = (e: unknown) => (e instanceof Error ? e.message : (e as { message?: string })?.message || 'Something went wrong');
export const STATUS_LABEL: Record<string, string> = {
  placed: 'Placed', accepted: 'Accepted', preparing: 'Preparing', ready: 'Ready', out_for_delivery: 'Out for delivery',
  delivered: 'Delivered', cancelled: 'Cancelled', rejected: 'Rejected',
};
