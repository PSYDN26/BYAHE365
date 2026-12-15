import { useState, useEffect } from "react";
import { useNavigate } from "../../lib/router";
import { createOrder } from "../../lib/foodApi";
import { getCart, setItemQuantity, clearCart, getSubtotal } from "../../lib/cart";
import AddressPicker, { PickedAddress } from "../../components/AddressPicker";
import { getUserAddresses } from "../../lib/addressApi";

const GREEN = "#0F5C4D";
const DELIVERY_FEE = 49;

export default function CartPage() {
  const navigate = useNavigate();
  const [cart, setCart] = useState(getCart());
  const [pickedAddress, setPickedAddress] = useState<PickedAddress | null>(null);
  const [showPicker, setShowPicker] = useState(false);
  const [notes, setNotes] = useState("");
  const [specialInstructions, setSpecialInstructions] = useState("");
  const [placing, setPlacing] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => {
    getUserAddresses().then((data) => {
      const def = data.saved.find((a) => a.is_default);
      if (def) {
        setPickedAddress({
          street: def.street,
          region_psgc: def.region_psgc,
          province_psgc: def.province_psgc,
          city_psgc: def.city_psgc,
          barangay_psgc: def.barangay_psgc,
          latitude: def.latitude ?? 0,
          longitude: def.longitude ?? 0,
          notes: def.notes ?? undefined,
        });
      }
    }).catch(() => {});
  }, []);

  function refresh() { setCart(getCart()); }
  function updateQty(id: string, qty: number) { setItemQuantity(id, qty); refresh(); }

  const subtotal = getSubtotal();
  const total = subtotal + DELIVERY_FEE;

  async function placeOrder() {
    if (!cart) return;
    if (!pickedAddress) { setError("Please select a delivery address"); return; }
    setPlacing(true);
    setError("");
    try {
      const res = await createOrder({
        restaurant_id: cart.restaurant_id,
        items: cart.items,
        delivery_address: {
          street: pickedAddress.street,
          barangay_psgc: pickedAddress.barangay_psgc,
          city_psgc: pickedAddress.city_psgc,
          province_psgc: pickedAddress.province_psgc,
          region_psgc: pickedAddress.region_psgc,
          latitude: pickedAddress.latitude,
          longitude: pickedAddress.longitude,
          notes: notes.trim() || pickedAddress.notes || undefined,
        },
        special_instructions: specialInstructions.trim() || undefined,
      });
      clearCart();
      navigate(`/food/order/${res.order.id}/confirm`);
    } catch (e: unknown) {
      setError(e instanceof Error ? e.message : "Failed to place order");
      setPlacing(false);
    }
  }

  if (!cart || cart.items.length === 0) {
    return (
      <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", padding: 32 }}>
        <i className="fa-solid fa-bag-shopping" style={{ fontSize: 48, color: "#cbd5e1", marginBottom: 16 }} />
        <div style={{ fontSize: 17, fontWeight: 800, color: "#0f172a", marginBottom: 8 }}>Your cart is empty</div>
        <div style={{ fontSize: 13, color: "#64748b", marginBottom: 24 }}>Add items from a restaurant to get started</div>
        <button onClick={() => navigate("/food")} style={{ background: GREEN, color: "#fff", border: "none", borderRadius: 12, padding: "12px 24px", fontWeight: 700, fontSize: 14, cursor: "pointer", fontFamily: "inherit" }}>Browse Restaurants</button>
      </div>
    );
  }

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 24 }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "16px 16px 14px", display: "flex", alignItems: "center", gap: 12, position: "sticky", top: 0, zIndex: 10 }}>
        <button onClick={() => navigate(`/food/restaurant/${cart.restaurant_slug}`)} style={{ width: 36, height: 36, borderRadius: 10, background: "#f1f5f9", border: "none", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <i className="fa-solid fa-arrow-left" style={{ color: "#0f172a", fontSize: 14 }} />
        </button>
        <div>
          <h1 style={{ fontSize: 17, fontWeight: 900, color: "#0f172a", margin: 0 }}>Your Order</h1>
          <div style={{ fontSize: 12, color: "#64748b" }}>{cart.restaurant_name}</div>
        </div>
      </div>

      <div style={{ padding: "16px 16px 0" }}>
        {/* Items */}
        <div style={{ background: "#fff", borderRadius: 16, overflow: "hidden", marginBottom: 12 }}>
          <div style={{ padding: "14px 16px 10px", borderBottom: "1px solid #f8fafc", fontSize: 13, fontWeight: 800, color: "#0f172a" }}>Items</div>
          {cart.items.map((item) => (
            <div key={item.menu_item_id} style={{ display: "flex", alignItems: "center", gap: 12, padding: "12px 16px", borderBottom: "1px solid #f8fafc" }}>
              <div style={{ flex: 1 }}>
                <div style={{ fontSize: 14, fontWeight: 700, color: "#0f172a" }}>{item.item_name}</div>
                <div style={{ fontSize: 13, color: "#64748b" }}>₱{Number(item.unit_price).toLocaleString()} each</div>
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                <button onClick={() => updateQty(item.menu_item_id, item.quantity - 1)} style={{ width: 28, height: 28, borderRadius: 8, border: `1.5px solid #e2e8f0`, background: "#fff", cursor: "pointer", fontWeight: 800, fontSize: 16, color: item.quantity === 1 ? "#dc2626" : "#0f172a", display: "flex", alignItems: "center", justifyContent: "center" }}>
                  {item.quantity === 1 ? <i className="fa-solid fa-trash" style={{ fontSize: 11 }} /> : "−"}
                </button>
                <span style={{ fontSize: 14, fontWeight: 800, minWidth: 20, textAlign: "center", color: "#0f172a" }}>{item.quantity}</span>
                <button onClick={() => updateQty(item.menu_item_id, item.quantity + 1)} style={{ width: 28, height: 28, borderRadius: 8, border: "none", background: GREEN, color: "#fff", cursor: "pointer", fontWeight: 800, fontSize: 16, display: "flex", alignItems: "center", justifyContent: "center" }}>+</button>
              </div>
              <div style={{ fontSize: 14, fontWeight: 800, color: GREEN, minWidth: 60, textAlign: "right" }}>
                ₱{(Number(item.unit_price) * item.quantity).toLocaleString()}
              </div>
            </div>
          ))}
        </div>

        {/* Delivery address */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 12 }}>
            <i className="fa-solid fa-location-dot" style={{ marginRight: 8, color: GREEN }} />
            Delivery Address
          </div>

          {pickedAddress ? (
            <div style={{ border: `1.5px solid ${GREEN}`, borderRadius: 12, padding: "12px 14px", marginBottom: 10, background: `${GREEN}06` }}>
              <div style={{ display: "flex", alignItems: "flex-start", gap: 10 }}>
                <i className="fa-solid fa-location-dot" style={{ fontSize: 14, color: GREEN, marginTop: 2, flexShrink: 0 }} />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>{pickedAddress.street}</div>
                  <div style={{ fontSize: 11, color: "#64748b", marginTop: 1 }}>{pickedAddress.barangay_psgc} · {pickedAddress.city_psgc}</div>
                  {pickedAddress.notes && <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 1 }}>{pickedAddress.notes}</div>}
                </div>
                <button
                  onClick={() => setShowPicker(true)}
                  style={{ fontSize: 12, fontWeight: 700, color: GREEN, background: "none", border: "none", cursor: "pointer", fontFamily: "inherit", flexShrink: 0 }}
                >
                  Change
                </button>
              </div>
            </div>
          ) : (
            <button
              onClick={() => setShowPicker(true)}
              style={{ width: "100%", padding: "14px", borderRadius: 12, border: `1.5px dashed ${GREEN}`, background: `${GREEN}08`, color: GREEN, fontSize: 13, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", justifyContent: "center", gap: 8, marginBottom: 10 }}
            >
              <i className="fa-solid fa-location-dot" style={{ fontSize: 13 }} />
              Select Delivery Address
            </button>
          )}

          <input
            value={notes}
            onChange={(e) => setNotes(e.target.value)}
            placeholder="Additional delivery notes (optional)"
            style={{ width: "100%", padding: "10px 12px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 13, fontFamily: "inherit", boxSizing: "border-box", outline: "none" }}
          />
        </div>

        {/* Special instructions */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 8 }}>Special Instructions</div>
          <textarea
            value={specialInstructions}
            onChange={(e) => setSpecialInstructions(e.target.value)}
            placeholder="Any special requests for your order..."
            rows={3}
            style={{ width: "100%", padding: "10px 12px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 13, fontFamily: "inherit", resize: "none", boxSizing: "border-box", outline: "none" }}
          />
        </div>

        {/* Summary */}
        <div style={{ background: "#fff", borderRadius: 16, padding: "16px", marginBottom: 12 }}>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 12 }}>Order Summary</div>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 8, fontSize: 13, color: "#64748b" }}>
            <span>Subtotal</span><span>₱{subtotal.toLocaleString()}</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 12, fontSize: 13, color: "#64748b" }}>
            <span>Delivery fee</span><span>₱{DELIVERY_FEE}</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", fontSize: 16, fontWeight: 900, color: "#0f172a", borderTop: "1px solid #f1f5f9", paddingTop: 12 }}>
            <span>Total</span><span style={{ color: GREEN }}>₱{total.toLocaleString()}</span>
          </div>
        </div>

        {error && (
          <div style={{ background: "#fef2f2", border: "1px solid #fecaca", borderRadius: 10, padding: "10px 14px", marginBottom: 12, color: "#dc2626", fontSize: 13 }}>
            {error}
          </div>
        )}

        <button
          onClick={placeOrder}
          disabled={placing}
          style={{ width: "100%", background: placing ? "#94a3b8" : GREEN, color: "#fff", border: "none", borderRadius: 14, padding: "16px", fontWeight: 800, fontSize: 16, cursor: placing ? "not-allowed" : "pointer", fontFamily: "inherit" }}
        >
          {placing ? "Placing Order..." : `Place Order · ₱${total.toLocaleString()}`}
        </button>
      </div>

      {showPicker && (
        <AddressPicker
          onSelect={(addr) => { setPickedAddress(addr); setShowPicker(false); }}
          onClose={() => setShowPicker(false)}
        />
      )}
    </div>
  );
}
