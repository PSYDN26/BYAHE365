import { useState, useEffect } from "react";
import { useNavigate } from "../lib/router";
import { getMerchantRestaurant, saveMenuCategory, saveMenuItem, toggleMenuItem, MenuCategory, MenuItem } from "../lib/foodApi";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";

interface ItemForm {
  id?: string;
  name: string;
  description: string;
  price: string;
  image_url: string;
  is_available: boolean;
  category_id: string;
}

const EMPTY_FORM: ItemForm = { name: "", description: "", price: "", image_url: "", is_available: true, category_id: "" };

export default function MerchantMenuPage() {
  const navigate = useNavigate();
  const [restaurantId, setRestaurantId] = useState("");
  const [categories, setCategories] = useState<MenuCategory[]>([]);
  const [activeTab, setActiveTab] = useState("");
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState("");
  const [showItemModal, setShowItemModal] = useState(false);
  const [showCatModal, setShowCatModal] = useState(false);
  const [catName, setCatName] = useState("");
  const [itemForm, setItemForm] = useState<ItemForm>(EMPTY_FORM);

  useEffect(() => {
    load();
  }, []);

  async function load() {
    setLoading(true);
    try {
      const res = await getMerchantRestaurant();
      if (!res.restaurant) { navigate("/merchant/restaurant"); return; }
      setRestaurantId(res.restaurant.id);
      const menu = res.restaurant.menu ?? [];
      setCategories(menu);
      if (menu.length > 0 && !activeTab) setActiveTab(menu[0].id);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  }

  async function handleSaveCategory() {
    if (!catName.trim()) return;
    setSaving(true);
    try {
      await saveMenuCategory({ restaurant_id: restaurantId, name: catName.trim(), sort_order: categories.length });
      setCatName("");
      setShowCatModal(false);
      await load();
    } catch (e: any) {
      setError(e.message);
    } finally {
      setSaving(false);
    }
  }

  async function handleSaveItem() {
    if (!itemForm.name.trim() || !itemForm.price || !itemForm.category_id) {
      setError("Name, price, and category are required");
      return;
    }
    setSaving(true);
    setError("");
    try {
      await saveMenuItem({
        ...(itemForm.id ? { id: itemForm.id } : {}),
        restaurant_id: restaurantId,
        category_id: itemForm.category_id,
        name: itemForm.name.trim(),
        description: itemForm.description.trim(),
        price: parseFloat(itemForm.price),
        image_url: itemForm.image_url.trim() || undefined,
        is_available: itemForm.is_available,
      } as any);
      setShowItemModal(false);
      setItemForm(EMPTY_FORM);
      await load();
    } catch (e: any) {
      setError(e.message);
    } finally {
      setSaving(false);
    }
  }

  async function handleToggle(item: MenuItem) {
    try {
      await toggleMenuItem(item.id, !item.is_available);
      await load();
    } catch (e: any) {
      setError(e.message);
    }
  }

  function openEditItem(item: MenuItem) {
    setItemForm({ id: item.id, name: item.name, description: item.description || "", price: String(item.price), image_url: item.image_url || "", is_available: item.is_available, category_id: item.category_id });
    setShowItemModal(true);
  }

  const activeCategory = categories.find((c) => c.id === activeTab);
  const items = activeCategory?.items ?? [];

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 80 }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "16px 16px 0" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 14 }}>
          <h1 style={{ fontSize: 18, fontWeight: 900, color: "#0f172a", margin: 0 }}>Menu</h1>
          <button onClick={() => setShowCatModal(true)} style={{ background: "#f1f5f9", border: "none", borderRadius: 10, padding: "8px 14px", fontSize: 12, fontWeight: 700, color: "#0f172a", cursor: "pointer", fontFamily: "inherit" }}>
            + Category
          </button>
        </div>
        {categories.length > 0 && (
          <div style={{ display: "flex", overflowX: "auto", scrollbarWidth: "none" }}>
            {categories.map((cat) => (
              <button
                key={cat.id}
                onClick={() => setActiveTab(cat.id)}
                style={{ flexShrink: 0, padding: "10px 16px", border: "none", background: "none", color: activeTab === cat.id ? GREEN : "#64748b", fontWeight: activeTab === cat.id ? 800 : 600, fontSize: 13, cursor: "pointer", fontFamily: "inherit", borderBottom: activeTab === cat.id ? `2px solid ${GREEN}` : "2px solid transparent" }}
              >
                {cat.name}
              </button>
            ))}
          </div>
        )}
      </div>

      <div style={{ padding: "16px" }}>
        {loading && <div style={{ textAlign: "center", padding: "48px 0" }}><i className="fa-solid fa-spinner fa-spin" style={{ fontSize: 24, color: GREEN }} /></div>}
        {error && <div style={{ background: "#fef2f2", border: "1px solid #fecaca", borderRadius: 10, padding: "10px 14px", marginBottom: 12, color: "#dc2626", fontSize: 13 }}>{error}</div>}

        {!loading && categories.length === 0 && (
          <div style={{ textAlign: "center", padding: "60px 32px" }}>
            <div style={{ fontSize: 15, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No categories yet</div>
            <div style={{ fontSize: 13, color: "#64748b", marginBottom: 20 }}>Add a category to start building your menu</div>
            <button onClick={() => setShowCatModal(true)} style={{ background: GREEN, color: "#fff", border: "none", borderRadius: 12, padding: "12px 24px", fontWeight: 700, fontSize: 14, cursor: "pointer", fontFamily: "inherit" }}>Add Category</button>
          </div>
        )}

        {activeCategory && (
          <>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", marginBottom: 12 }}>
              <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a" }}>{activeCategory.name} ({items.length})</div>
              <button
                onClick={() => { setItemForm({ ...EMPTY_FORM, category_id: activeTab }); setShowItemModal(true); }}
                style={{ background: GREEN, color: "#fff", border: "none", borderRadius: 10, padding: "8px 14px", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit" }}
              >
                + Add Item
              </button>
            </div>

            {items.length === 0 && (
              <div style={{ textAlign: "center", padding: "32px", color: "#94a3b8", fontSize: 14 }}>No items in this category yet</div>
            )}

            {items.map((item) => (
              <div key={item.id} style={{ background: "#fff", borderRadius: 14, padding: "14px 16px", marginBottom: 10, display: "flex", alignItems: "center", gap: 12 }}>
                {item.image_url && (
                  <img src={item.image_url} alt={item.name} style={{ width: 56, height: 56, borderRadius: 10, objectFit: "cover", flexShrink: 0 }} />
                )}
                <div style={{ flex: 1 }}>
                  <div style={{ fontSize: 14, fontWeight: 700, color: "#0f172a", marginBottom: 2 }}>{item.name}</div>
                  <div style={{ fontSize: 13, fontWeight: 800, color: GREEN }}>₱{Number(item.price).toLocaleString()}</div>
                </div>
                <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                  <button
                    onClick={() => handleToggle(item)}
                    style={{ width: 44, height: 26, borderRadius: 13, border: "none", background: item.is_available ? GREEN : "#e2e8f0", cursor: "pointer", position: "relative", transition: "background 0.2s" }}
                  >
                    <div style={{ width: 20, height: 20, borderRadius: "50%", background: "#fff", position: "absolute", top: 3, left: item.is_available ? 21 : 3, transition: "left 0.2s" }} />
                  </button>
                  <button onClick={() => openEditItem(item)} style={{ width: 32, height: 32, borderRadius: 8, border: "1.5px solid #e2e8f0", background: "#fff", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center" }}>
                    <i className="fa-solid fa-pen" style={{ fontSize: 12, color: "#64748b" }} />
                  </button>
                </div>
              </div>
            ))}
          </>
        )}
      </div>

      {/* Category modal */}
      {showCatModal && (
        <div style={{ position: "fixed", inset: 0, background: "rgba(0,0,0,0.5)", display: "flex", alignItems: "flex-end", zIndex: 100 }}>
          <div style={{ background: "#fff", borderRadius: "20px 20px 0 0", padding: 24, width: "100%", boxSizing: "border-box" }}>
            <h3 style={{ margin: "0 0 16px", fontSize: 17, fontWeight: 900, color: "#0f172a" }}>New Category</h3>
            <input
              value={catName}
              onChange={(e) => setCatName(e.target.value)}
              placeholder="e.g. Appetizers, Mains, Drinks"
              style={{ width: "100%", padding: "12px 14px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 14, fontFamily: "inherit", marginBottom: 16, boxSizing: "border-box", outline: "none" }}
            />
            <div style={{ display: "flex", gap: 10 }}>
              <button onClick={() => setShowCatModal(false)} style={{ flex: 1, padding: 14, border: "1.5px solid #e2e8f0", borderRadius: 12, background: "#fff", fontSize: 14, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", color: "#64748b" }}>Cancel</button>
              <button onClick={handleSaveCategory} disabled={saving} style={{ flex: 2, padding: 14, border: "none", borderRadius: 12, background: GREEN, color: "#fff", fontSize: 14, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>Save Category</button>
            </div>
          </div>
        </div>
      )}

      {/* Item modal */}
      {showItemModal && (
        <div style={{ position: "fixed", inset: 0, background: "rgba(0,0,0,0.5)", display: "flex", alignItems: "flex-end", zIndex: 100, overflowY: "auto" }}>
          <div style={{ background: "#fff", borderRadius: "20px 20px 0 0", padding: 24, width: "100%", boxSizing: "border-box", maxHeight: "90vh", overflowY: "auto" }}>
            <h3 style={{ margin: "0 0 16px", fontSize: 17, fontWeight: 900, color: "#0f172a" }}>
              {itemForm.id ? "Edit Item" : "New Item"}
            </h3>
            {error && <div style={{ background: "#fef2f2", borderRadius: 8, padding: "8px 12px", marginBottom: 12, color: "#dc2626", fontSize: 12 }}>{error}</div>}
            <input value={itemForm.name} onChange={(e) => setItemForm({ ...itemForm, name: e.target.value })} placeholder="Item name *" style={{ width: "100%", padding: "12px 14px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 14, fontFamily: "inherit", marginBottom: 10, boxSizing: "border-box", outline: "none" }} />
            <textarea value={itemForm.description} onChange={(e) => setItemForm({ ...itemForm, description: e.target.value })} placeholder="Description" rows={2} style={{ width: "100%", padding: "12px 14px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 14, fontFamily: "inherit", marginBottom: 10, boxSizing: "border-box", resize: "none", outline: "none" }} />
            <input value={itemForm.price} onChange={(e) => setItemForm({ ...itemForm, price: e.target.value })} placeholder="Price (₱) *" type="number" min="0" style={{ width: "100%", padding: "12px 14px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 14, fontFamily: "inherit", marginBottom: 10, boxSizing: "border-box", outline: "none" }} />
            <input value={itemForm.image_url} onChange={(e) => setItemForm({ ...itemForm, image_url: e.target.value })} placeholder="Image URL (optional)" style={{ width: "100%", padding: "12px 14px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 14, fontFamily: "inherit", marginBottom: 10, boxSizing: "border-box", outline: "none" }} />
            <select value={itemForm.category_id} onChange={(e) => setItemForm({ ...itemForm, category_id: e.target.value })} style={{ width: "100%", padding: "12px 14px", borderRadius: 10, border: "1.5px solid #e2e8f0", fontSize: 14, fontFamily: "inherit", marginBottom: 16, background: "#fff", outline: "none" }}>
              <option value="">Select category *</option>
              {categories.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
            </select>
            <label style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: 20, cursor: "pointer" }}>
              <input type="checkbox" checked={itemForm.is_available} onChange={(e) => setItemForm({ ...itemForm, is_available: e.target.checked })} style={{ width: 16, height: 16 }} />
              <span style={{ fontSize: 14, color: "#0f172a" }}>Available for ordering</span>
            </label>
            <div style={{ display: "flex", gap: 10 }}>
              <button onClick={() => { setShowItemModal(false); setItemForm(EMPTY_FORM); setError(""); }} style={{ flex: 1, padding: 14, border: "1.5px solid #e2e8f0", borderRadius: 12, background: "#fff", fontSize: 14, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", color: "#64748b" }}>Cancel</button>
              <button onClick={handleSaveItem} disabled={saving} style={{ flex: 2, padding: 14, border: "none", borderRadius: 12, background: GREEN, color: "#fff", fontSize: 14, fontWeight: 800, cursor: "pointer", fontFamily: "inherit" }}>
                {saving ? "Saving..." : "Save Item"}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
