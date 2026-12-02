export type Role = 'customer' | 'seller' | 'restaurant' | 'print_shop' | 'rider' | 'support' | 'admin';
export interface Profile { id: string; email: string | null; full_name: string | null; phone: string | null; role: Role; status: 'active' | 'blocked' }
export interface Partner { id: string; owner_id: string; kind: 'shop' | 'restaurant' | 'print_shop'; name: string; description: string | null; area_name: string | null; pin_code: string; is_open: boolean; status: string }
export interface Product { id: string; partner_id: string; category_id: number | null; name: string; description: string | null; unit: string | null; price_paise: number; mrp_paise: number | null; stock: number | null; is_veg: boolean | null; is_active: boolean; image_path: string | null }
export interface CartRow { product_id: string; qty: number; products: Product & { partners: Pick<Partner, 'name' | 'kind' | 'is_open'> } }
export interface Order { id: string; code: string; customer_id: string; partner_id: string; kind: 'grocery' | 'food' | 'print'; status: string; subtotal_paise: number; delivery_fee_paise: number; total_paise: number; payment_status: string; note: string | null; placed_at: string }
export interface OrderItem { id: string; order_id: string; name: string; unit: string | null; price_paise: number; qty: number }
export interface Address { id: string; label: string; recipient: string; phone: string; line1: string; landmark: string | null; area_name: string | null; pin_code: string; is_default: boolean }
export interface Task { id: string; order_id: string; status: string; order_code: string; pickup_name: string; pickup_address: string | null; drop_name: string; drop_phone: string; drop_address: string; drop_landmark: string | null; collect_paise: number }
