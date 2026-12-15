import { CartItem, MenuItem, Restaurant } from "./foodApi";

const CART_KEY = "byahe_cart";

export interface CartState {
  restaurant_id: string;
  restaurant_slug: string;
  restaurant_name: string;
  items: CartItem[];
}

export function getCart(): CartState | null {
  try {
    const raw = localStorage.getItem(CART_KEY);
    return raw ? JSON.parse(raw) : null;
  } catch {
    return null;
  }
}

function saveCart(c: CartState): void {
  localStorage.setItem(CART_KEY, JSON.stringify(c));
}

export function clearCart(): void {
  localStorage.removeItem(CART_KEY);
}

export function getItemCount(): number {
  const cart = getCart();
  if (!cart) return 0;
  return cart.items.reduce((sum, i) => sum + i.quantity, 0);
}

export function getSubtotal(): number {
  const cart = getCart();
  if (!cart) return 0;
  return cart.items.reduce((sum, i) => sum + i.unit_price * i.quantity, 0);
}

export type AddItemResult = "added" | "conflict";

export function addItem(
  restaurant: Pick<Restaurant, "id" | "slug" | "name">,
  item: MenuItem,
  qty: number
): AddItemResult {
  const cart = getCart();

  if (cart && cart.restaurant_id !== restaurant.id) {
    return "conflict";
  }

  const existing = cart ?? {
    restaurant_id: restaurant.id,
    restaurant_slug: restaurant.slug,
    restaurant_name: restaurant.name,
    items: [],
  };

  const idx = existing.items.findIndex((i) => i.menu_item_id === item.id);
  if (idx >= 0) {
    existing.items[idx].quantity += qty;
    if (existing.items[idx].quantity <= 0) {
      existing.items.splice(idx, 1);
    }
  } else if (qty > 0) {
    existing.items.push({
      menu_item_id: item.id,
      item_name: item.name,
      unit_price: item.price,
      quantity: qty,
    });
  }

  if (existing.items.length === 0) {
    clearCart();
  } else {
    saveCart(existing);
  }
  return "added";
}

export function setItemQuantity(menu_item_id: string, qty: number): void {
  const cart = getCart();
  if (!cart) return;
  if (qty <= 0) {
    cart.items = cart.items.filter((i) => i.menu_item_id !== menu_item_id);
  } else {
    const idx = cart.items.findIndex((i) => i.menu_item_id === menu_item_id);
    if (idx >= 0) cart.items[idx].quantity = qty;
  }
  if (cart.items.length === 0) {
    clearCart();
  } else {
    saveCart(cart);
  }
}

export function forceAddItem(
  restaurant: Pick<Restaurant, "id" | "slug" | "name">,
  item: MenuItem,
  qty: number
): void {
  clearCart();
  addItem(restaurant, item, qty);
}
