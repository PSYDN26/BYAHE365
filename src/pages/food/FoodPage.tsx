import { useState, useEffect } from "react";
import { useNavigate } from "../../lib/router";
import { getRestaurants, Restaurant } from "../../lib/foodApi";
import { getItemCount } from "../../lib/cart";
import { resolveCityName } from "../../lib/addressApi";

const GREEN = "#0F5C4D";
const CATEGORIES = ["All", "Fastfood", "Cafe", "Casual", "BBQ", "Seafood", "Pizza", "Other"];

export default function FoodPage() {
  const navigate = useNavigate();
  const [restaurants, setRestaurants] = useState<Restaurant[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [q, setQ] = useState("");
  const [category, setCategory] = useState("All");
  const [cartCount, setCartCount] = useState(getItemCount());

  useEffect(() => {
    setCartCount(getItemCount());
    load();
  }, [q, category]);

  async function load() {
    setLoading(true);
    setError("");
    try {
      const res = await getRestaurants({
        q: q || undefined,
        category: category !== "All" ? category.toLowerCase() : undefined,
      });
      setRestaurants(res.restaurants);
    } catch (e: any) {
      setError(e.message);
    } finally {
      setLoading(false);
    }
  }

  return (
    <div style={{ minHeight: "100vh", background: "#f8fafc", fontFamily: "'Plus Jakarta Sans', sans-serif", paddingBottom: 100 }}>
      {/* Header */}
      <div style={{ background: GREEN, padding: "20px 16px 16px", position: "sticky", top: 0, zIndex: 10 }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 12 }}>
          <div>
            <h1 style={{ fontSize: 20, fontWeight: 900, color: "#fff", margin: 0 }}>Food Delivery</h1>
            <p style={{ fontSize: 12, color: "rgba(255,255,255,0.7)", margin: 0 }}>Order from local restaurants</p>
          </div>
          {cartCount > 0 && (
            <button
              onClick={() => navigate("/food/cart")}
              style={{ background: "#F7941D", border: "none", borderRadius: 12, padding: "8px 14px", color: "#fff", fontWeight: 800, fontSize: 13, cursor: "pointer", fontFamily: "inherit", display: "flex", alignItems: "center", gap: 6 }}
            >
              <i className="fa-solid fa-bag-shopping" />
              {cartCount}
            </button>
          )}
        </div>
        <div style={{ position: "relative" }}>
          <i className="fa-solid fa-magnifying-glass" style={{ position: "absolute", left: 12, top: "50%", transform: "translateY(-50%)", color: "#94a3b8", fontSize: 14 }} />
          <input
            value={q}
            onChange={(e) => setQ(e.target.value)}
            placeholder="Search restaurants..."
            style={{ width: "100%", padding: "10px 12px 10px 36px", borderRadius: 12, border: "none", fontSize: 14, fontFamily: "inherit", background: "rgba(255,255,255,0.15)", color: "#fff", outline: "none", boxSizing: "border-box" }}
          />
        </div>
      </div>

      {/* Category filter */}
      <div style={{ display: "flex", gap: 8, padding: "12px 16px", overflowX: "auto", scrollbarWidth: "none" }}>
        {CATEGORIES.map((cat) => (
          <button
            key={cat}
            onClick={() => setCategory(cat)}
            style={{ flexShrink: 0, padding: "7px 16px", borderRadius: 20, border: "none", background: category === cat ? GREEN : "#fff", color: category === cat ? "#fff" : "#64748b", fontSize: 12, fontWeight: 700, cursor: "pointer", fontFamily: "inherit", boxShadow: "0 1px 4px rgba(0,0,0,0.08)" }}
          >
            {cat}
          </button>
        ))}
      </div>

      <div style={{ padding: "0 16px" }}>
        {error && (
          <div style={{ background: "#fef2f2", border: "1px solid #fecaca", borderRadius: 12, padding: "12px 16px", marginBottom: 16, color: "#dc2626", fontSize: 13 }}>
            <i className="fa-solid fa-triangle-exclamation" style={{ marginRight: 8 }} />
            {error}
          </div>
        )}

        {loading ? (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(160px, 1fr))", gap: 12 }}>
            {[1, 2, 3, 4, 5, 6].map((i) => (
              <div key={i} style={{ background: "#fff", borderRadius: 16, overflow: "hidden", height: 200, animation: "pulse 1.5s infinite" }}>
                <div style={{ height: 110, background: "#f1f5f9" }} />
                <div style={{ padding: 12 }}>
                  <div style={{ height: 14, background: "#f1f5f9", borderRadius: 6, marginBottom: 8 }} />
                  <div style={{ height: 11, background: "#f1f5f9", borderRadius: 6, width: "60%" }} />
                </div>
              </div>
            ))}
          </div>
        ) : restaurants.length === 0 ? (
          <div style={{ textAlign: "center", padding: "60px 32px" }}>
            <div style={{ width: 72, height: 72, borderRadius: 20, background: `${GREEN}12`, display: "flex", alignItems: "center", justifyContent: "center", margin: "0 auto 16px" }}>
              <i className="fa-solid fa-utensils" style={{ fontSize: 28, color: `${GREEN}80` }} />
            </div>
            <div style={{ fontSize: 16, fontWeight: 800, color: "#0f172a", marginBottom: 6 }}>No restaurants found</div>
            <div style={{ fontSize: 13, color: "#64748b" }}>Try a different search or category</div>
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(160px, 1fr))", gap: 12 }}>
            {restaurants.map((r) => (
              <RestaurantCard key={r.id} restaurant={r} onClick={() => navigate(`/food/restaurant/${r.slug}`)} />
            ))}
          </div>
        )}
      </div>

      <style>{`@keyframes pulse { 0%,100%{opacity:1} 50%{opacity:0.5} }`}</style>
    </div>
  );
}

function RestaurantCard({ restaurant, onClick }: { restaurant: Restaurant; onClick: () => void }) {
  const [hovered, setHovered] = useState(false);
  const [cityName, setCityName] = useState(restaurant.city_psgc ?? "");

  useEffect(() => {
    if (restaurant.city_psgc) {
      resolveCityName(restaurant.city_psgc).then(setCityName);
    }
  }, [restaurant.city_psgc]);

  return (
    <div
      onMouseEnter={() => setHovered(true)}
      onMouseLeave={() => setHovered(false)}
      onClick={onClick}
      style={{ background: "#fff", borderRadius: 16, overflow: "hidden", cursor: "pointer", boxShadow: hovered ? "0 8px 24px rgba(0,0,0,0.1)" : "0 2px 8px rgba(0,0,0,0.06)", transition: "all 0.2s", transform: hovered ? "translateY(-2px)" : "none" }}
    >
      <div style={{ height: 110, background: `${GREEN}20`, position: "relative", overflow: "hidden" }}>
        {restaurant.cover_url ? (
          <img src={restaurant.cover_url} alt={restaurant.name} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
        ) : (
          <div style={{ width: "100%", height: "100%", display: "flex", alignItems: "center", justifyContent: "center" }}>
            <i className="fa-solid fa-utensils" style={{ fontSize: 32, color: `${GREEN}60` }} />
          </div>
        )}
        <div style={{ position: "absolute", top: 8, right: 8, background: restaurant.is_open ? "#dcfce7" : "#f1f5f9", color: restaurant.is_open ? "#166534" : "#64748b", fontSize: 10, fontWeight: 800, padding: "3px 8px", borderRadius: 8 }}>
          {restaurant.is_open ? "OPEN" : "CLOSED"}
        </div>
      </div>
      <div style={{ padding: "10px 12px 12px" }}>
        <div style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", marginBottom: 3, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{restaurant.name}</div>
        <div style={{ fontSize: 11, color: "#64748b", textTransform: "capitalize" }}>{restaurant.category}</div>
        <div style={{ fontSize: 11, color: "#94a3b8", marginTop: 4 }}>
          <i className="fa-solid fa-location-dot" style={{ marginRight: 4 }} />
          {cityName}
        </div>
      </div>
    </div>
  );
}
