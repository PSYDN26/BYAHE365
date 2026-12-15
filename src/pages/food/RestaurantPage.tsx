import { useState, useEffect } from "react";
import { useNavigate, useLocation } from "../../lib/router";
import { getRestaurant, Restaurant, MenuCategory, MenuItem } from "../../lib/foodApi";
import { getCart, addItem, forceAddItem, getItemCount, getSubtotal, setItemQuantity } from "../../lib/cart";
import { resolveCityName } from "../../lib/addressApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const DELIVERY_FEE = 49;

export default function RestaurantPage() {
  const navigate = useNavigate();
  const location = useLocation();
  const slug = location.pathname.replace("/food/restaurant/", "");

  const [restaurant, setRestaurant] = useState<Restaurant | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [activeCategory, setActiveCategory] = useState("");
  const [cartCount, setCartCount] = useState(getItemCount());
  const [cartSubtotal, setCartSubtotal] = useState(getSubtotal());
  const [conflictItem, setConflictItem] = useState<{ item: MenuItem; qty: number } | null>(null);
  const [cityName, setCityName] = useState("");

  useEffect(() => {
    load();
  }, [slug]);

  async function load() {
    setLoading(true);
    setError("");
    try {
      const res = await getRestaurant(slug);
      setRestaurant(res.restaurant);
      if (res.restaurant.menu?.[0]) setActiveCategory(res.restaurant.menu[0].id);
      if (res.restaurant.city_psgc) {
        resolveCityName(res.restaurant.city_psgc).then(setCityName);
      }
    } catch (e: any) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  }

  function refreshCart() {
    setCartCount(getItemCount());
    setCartSubtotal(getSubtotal());
  }

  function handleAdd(item: MenuItem, delta: number) {
    if (!restaurant) return;
    const result = addItem({ id: restaurant.id, slug: restaurant.slug, name: restaurant.name }, item, delta);
    if (result === "conflict") {
      setConflictItem({ item, qty: delta });
    } else {
      refreshCart();
    }
  }

  function resolveConflict() {
    if (!conflictItem || !restaurant) return;
    forceAddItem({ id: restaurant.id, slug: restaurant.slug, name: restaurant.name }, conflictItem.item, conflictItem.qty);
    setConflictItem(null);
    refreshCart();
  }

  function getQtyInCart(itemId: string): number {
    const cart = getCart();
    return cart?.items.find((i) => i.menu_item_id === itemId)?.quantity ?? 0;
  }

  if (loading) return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif" }}>
      <div style={{ height: 200, background: `${GREEN}30`, animation: "pulse 1.5s infinite" }} />
      <div style={{ padding: 16 }}>
        <div style={{ height: 24, background: "#f1f5f9", borderRadius: 8, marginBottom: 8 }} />
        <div style={{ height: 16, background: "#f1f5f9", borderRadius: 8, width: "60%" }} />
      </div>
      <style>{`@keyframes pulse{0%,100%{opacity:1}50%{opacity:0.5}}`}</style>
    </div>
  );

  if (error || !restaurant) return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", alignItems: "center", justifyContent: "center", flexDirection: "column", gap: 12 }}>
      <i className="fa-solid fa-triangle-exclamation" style={{ fontSize: 36, color: "#dc2626" }} />
      <div style={{ fontSize: 15, color: "#64748b" }}>{error || "Restaurant not found"}</div>
      <button onClick={() => navigate("/food")} style={{ background: GREEN, color: "#fff", border: "none", borderRadius: 10, padding: "10px 20px", fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>Back to Food</button>
    </div>
  );

  const cartFromStorage = getCart();
  const cartBelongsHere = cartFromStorage?.restaurant_id === restaurant.id;
  const menu = restaurant.menu ?? [];

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: cartBelongsHere && cartCount > 0 ? 90 : 24 }}>
      {/* Hero */}
      <div style={{ position: "relative" }}>
        <div style={{ height: 200, background: `${GREEN}30`, overflow: "hidden" }}>
          {restaurant.cover_url ? (
            <img src={restaurant.cover_url} alt={restaurant.name} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
          ) : (
            <div style={{ width: "100%", height: "100%", display: "flex", alignItems: "center", justifyContent: "center" }}>
              <i className="fa-solid fa-utensils" style={{ fontSize: 48, color: `${GREEN}60` }} />
            </div>
          )}
        </div>
        <button
          onClick={() => navigate("/food")}
          style={{ position: "absolute", top: 16, left: 16, width: 36, height: 36, borderRadius: 10, background: "rgba(0,0,0,0.5)", border: "none", color: "#fff", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}
        >
          <i className="fa-solid fa-arrow-left" style={{ fontSize: 14 }} />
        </button>
        {cartBelongsHere && cartCount > 0 && (
          <button
            onClick={() => navigate("/food/cart")}
            style={{ position: "absolute", top: 16, right: 16, background: ORANGE, border: "none", borderRadius: 12, padding: "8px 14px", color: "#fff", fontWeight: 800, fontSize: 13, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", gap: 6 }}
          >
            <i className="fa-solid fa-bag-shopping" />
            {cartCount}
          </button>
        )}
      </div>

      {/* Info */}
      <div style={{ background: "#fff", padding: "16px", borderBottom: "1px solid #f1f5f9" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
          {restaurant.logo_url && (
            <img src={restaurant.logo_url} alt="" style={{ width: 52, height: 52, borderRadius: 14, objectFit: "cover", border: "2px solid #f1f5f9" }} />
          )}
          <div style={{ flex: 1 }}>
            <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: "0 0 2px" }}>{restaurant.name}</h1>
            <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
              <span style={{ fontSize: 12, color: "#64748b", textTransform: "capitalize" }}>{restaurant.category}</span>
              <span style={{ width: 3, height: 3, borderRadius: "50%", background: "#cbd5e1", display: "inline-block" }} />
              <span style={{ fontSize: 12, color: "#64748b" }}>{cityName}</span>
              <span style={{ fontSize: 11, fontWeight: 800, padding: "2px 8px", borderRadius: 8, background: restaurant.is_open ? "#dcfce7" : "#f1f5f9", color: restaurant.is_open ? "#166534" : "#64748b" }}>
                {restaurant.is_open ? "OPEN" : "CLOSED"}
              </span>
            </div>
          </div>
        </div>
        {restaurant.description && (
          <p style={{ fontSize: 13, color: "#64748b", margin: "10px 0 0", lineHeight: 1.5 }}>{restaurant.description}</p>
        )}
        <div style={{ marginTop: 10, fontSize: 12, color: "#64748b", display: "flex", gap: 16 }}>
          <span><i className="fa-solid fa-motorcycle" style={{ marginRight: 5, color: GREEN }} />₱{DELIVERY_FEE} delivery</span>
        </div>
      </div>

      {/* Category tabs */}
      {menu.length > 0 && (
        <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", position: "sticky", top: 0, zIndex: 5 }}>
          <div style={{ display: "flex", overflowX: "auto", scrollbarWidth: "none", padding: "0 16px" }}>
            {menu.map((cat) => (
              <button
                key={cat.id}
                onClick={() => setActiveCategory(cat.id)}
                style={{ flexShrink: 0, padding: "12px 16px", border: "none", background: "none", color: activeCategory === cat.id ? GREEN : "#64748b", fontWeight: activeCategory === cat.id ? 800 : 600, fontSize: 13, cursor: "pointer", fontFamily: "inherit", borderBottom: activeCategory === cat.id ? `2px solid ${GREEN}` : "2px solid transparent" }}
              >
                {cat.name}
              </button>
            ))}
          </div>
        </div>
      )}

      {/* Menu items */}
      <div style={{ padding: "8px 0" }}>
        {menu.length === 0 ? (
          <div style={{ textAlign: "center", padding: "48px 32px", color: "#94a3b8", fontSize: 14 }}>Menu not available yet</div>
        ) : (
          menu
            .filter((cat) => !activeCategory || cat.id === activeCategory)
            .map((cat) => (
              <div key={cat.id}>
                <div style={{ padding: "12px 16px 4px", fontSize: 11, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: "0.05em" }}>{cat.name}</div>
                {(cat.items ?? []).map((item) => (
                  <MenuItemRow
                    key={item.id}
                    item={item}
                    qty={getQtyInCart(item.id)}
                    onAdd={() => handleAdd(item, 1)}
                    onRemove={() => { setItemQuantity(item.id, getQtyInCart(item.id) - 1); refreshCart(); }}
                  />
                ))}
              </div>
            ))
        )}
      </div>

      {/* Sticky cart bar */}
      {cartBelongsHere && cartCount > 0 && (
        <div style={{ position: "fixed", bottom: 0, left: 0, right: 0, padding: "12px 16px", paddingBottom: "max(12px, calc(env(safe-area-inset-bottom, 0px) + 12px))", zIndex: 20, background: "linear-gradient(to top, rgba(248,250,252,0.98) 80%, transparent)" }}>
          <button
            onClick={() => navigate("/food/cart")}
            style={{ width: "100%", background: GREEN, color: "#fff", border: "none", borderRadius: 14, padding: "14px 20px", fontWeight: 800, fontSize: 15, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "space-between" }}
          >
            <span style={{ background: "rgba(255,255,255,0.2)", borderRadius: 8, padding: "2px 10px", fontSize: 13 }}>{cartCount}</span>
            <span>View Cart</span>
            <span>₱{cartSubtotal.toLocaleString()}</span>
          </button>
        </div>
      )}

      {/* Conflict modal */}
      {conflictItem && (
        <div style={{ position: "fixed", inset: 0, background: "rgba(0,0,0,0.5)", display: "flex", alignItems: "flex-end", zIndex: 100 }}>
          <div style={{ background: "#fff", borderRadius: "20px 20px 0 0", padding: 24, width: "100%", boxSizing: "border-box" }}>
            <h3 style={{ margin: "0 0 8px", fontSize: 17, fontWeight: 900, color: "#0f172a" }}>Start a new cart?</h3>
            <p style={{ margin: "0 0 20px", fontSize: 13, color: "#64748b", lineHeight: 1.5 }}>
              Your cart has items from <strong>{getCart()?.restaurant_name}</strong>. Adding from this restaurant will clear your current cart.
            </p>
            <div style={{ display: "flex", gap: 10 }}>
              <button onClick={() => setConflictItem(null)} style={{ flex: 1, padding: 14, border: "1.5px solid #e2e8f0", borderRadius: 12, background: "#fff", fontSize: 14, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", color: "#64748b" }}>Cancel</button>
              <button onClick={resolveConflict} style={{ flex: 1, padding: 14, border: "none", borderRadius: 12, background: GREEN, color: "#fff", fontSize: 14, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}>Clear & Add</button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}

function MenuItemRow({ item, qty, onAdd, onRemove }: { item: MenuItem; qty: number; onAdd: () => void; onRemove: () => void }) {
  return (
    <div style={{ display: "flex", alignItems: "center", gap: 12, padding: "12px 16px", background: "#fff", marginBottom: 1, opacity: item.is_available ? 1 : 0.5 }}>
      {item.image_url && (
        <img src={item.image_url} alt={item.name} style={{ width: 72, height: 72, borderRadius: 12, objectFit: "cover", flexShrink: 0 }} />
      )}
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: 14, fontWeight: 700, color: "#0f172a", marginBottom: 2 }}>{item.name}</div>
        {item.description && <div style={{ fontSize: 12, color: "#64748b", marginBottom: 6, lineHeight: 1.4, overflow: "hidden", display: "-webkit-box", WebkitLineClamp: 2, WebkitBoxOrient: "vertical" }}>{item.description}</div>}
        <div style={{ fontSize: 14, fontWeight: 800, color: GREEN }}>₱{Number(item.price).toLocaleString()}</div>
      </div>
      {item.is_available && (
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexShrink: 0 }}>
          {qty > 0 ? (
            <>
              <button onClick={onRemove} style={{ width: 28, height: 28, borderRadius: 8, border: `1.5px solid ${GREEN}`, background: "#fff", color: GREEN, fontSize: 16, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center", fontWeight: 800 }}>−</button>
              <span style={{ fontSize: 14, fontWeight: 800, color: "#0f172a", minWidth: 16, textAlign: "center" }}>{qty}</span>
            </>
          ) : null}
          <button onClick={onAdd} style={{ width: 28, height: 28, borderRadius: 8, border: "none", background: GREEN, color: "#fff", fontSize: 16, cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center", fontWeight: 800 }}>+</button>
        </div>
      )}
    </div>
  );
}
