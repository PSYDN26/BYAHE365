import { useState, useEffect, useRef, useCallback } from "react";
import {
  Search,
  MapPin,
  Star,
  Plus,
  Minus,
  ShoppingBag,
  ArrowLeft,
  Bike,
  CheckCircle2,
  Store,
  ChefHat,
  Package,
  UserCheck,
  Home,
  CreditCard,
  Wallet,
  Receipt,
  Star as StarIcon,
} from "lucide-react";

const GREEN = "#0F5C4D";
const ORANGE = "#F7941D";
const DELIVERY_FEE = 49;

interface Restaurant {
  name: string;
  category: string;
  city: string;
  cover: string;
  rating: number;
  isOpen: boolean;
  menu: { name: string; price: number; desc: string; image: string }[];
}

const RESTAURANTS: Restaurant[] = [
  {
    name: "Mang Inasal Calapan",
    category: "Fastfood",
    city: "Calapan City",
    cover: "https://images.pexels.com/photos/36982101/pexels-photo-36982101.jpeg?auto=compress&cs=tinysrgb&h=650&w=940",
    rating: 4.7,
    isOpen: true,
    menu: [
      { name: "Chicken Inasal", price: 149, desc: "Grilled chicken marinated in local spices, served with rice", image: "https://images.pexels.com/photos/36982101/pexels-photo-36982101.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
      { name: "Pork Barbecue (4 pcs)", price: 99, desc: "Sweet glazed pork skewers grilled to perfection", image: "https://images.pexels.com/photos/15354962/pexels-photo-15354962.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
      { name: "Garlic Rice", price: 35, desc: "Steamed rice with toasted garlic", image: "https://images.pexels.com/photos/35838671/pexels-photo-35838671.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
    ],
  },
  {
    name: "Jollibee Calapan",
    category: "Fastfood",
    city: "Calapan City",
    cover: "https://images.pexels.com/photos/34407059/pexels-photo-34407059.jpeg?auto=compress&cs=tinysrgb&h=650&w=940",
    rating: 4.8,
    isOpen: true,
    menu: [
      { name: "Chickenjoy Bucket", price: 299, desc: "Crispy fried chicken with gravy", image: "https://images.pexels.com/photos/34407059/pexels-photo-34407059.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
      { name: "Cheeseburger Combo", price: 159, desc: "Beef patty with cheese, fries and drink", image: "https://images.pexels.com/photos/4109233/pexels-photo-4109233.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
      { name: "Jolly Spaghetti", price: 89, desc: "Sweet-style spaghetti with hotdog slices", image: "https://images.pexels.com/photos/10701942/pexels-photo-10701942.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
    ],
  },
  {
    name: "Oriental Café",
    category: "Cafe",
    city: "Calapan City",
    cover: "https://images.pexels.com/photos/6612572/pexels-photo-6612572.jpeg?auto=compress&cs=tinysrgb&h=650&w=940",
    rating: 4.6,
    isOpen: true,
    menu: [
      { name: "Cappuccino", price: 120, desc: "Espresso with steamed milk and foam", image: "https://images.pexels.com/photos/6612572/pexels-photo-6612572.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
      { name: "Café Latte", price: 130, desc: "Smooth espresso with silky steamed milk", image: "https://images.pexels.com/photos/14490407/pexels-photo-14490407.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
      { name: "Cold Brew", price: 140, desc: "12-hour steeped cold coffee, smooth and bold", image: "https://images.pexels.com/photos/34493528/pexels-photo-34493528.jpeg?auto=compress&cs=tinysrgb&h=200&w=200" },
    ],
  },
];

type Phase =
  | "launch"
  | "foodList"
  | "restaurant"
  | "menu"
  | "addToCart"
  | "cart"
  | "checkout"
  | "placing"
  | "orderConfirm"
  | "merchantAccept"
  | "preparing"
  | "assignRider"
  | "riderAccept"
  | "tracking"
  | "nearDestination"
  | "delivered"
  | "rate";

const PHASE_SEQUENCE: { phase: Phase; duration: number; label: string }[] = [
  { phase: "launch", duration: 2000, label: "Launch" },
  { phase: "foodList", duration: 3500, label: "Browse" },
  { phase: "restaurant", duration: 1500, label: "Browse" },
  { phase: "menu", duration: 3500, label: "Browse" },
  { phase: "addToCart", duration: 2500, label: "Order" },
  { phase: "cart", duration: 2500, label: "Order" },
  { phase: "checkout", duration: 2500, label: "Order" },
  { phase: "placing", duration: 1500, label: "Order" },
  { phase: "orderConfirm", duration: 1500, label: "Order" },
  { phase: "merchantAccept", duration: 2000, label: "Order" },
  { phase: "preparing", duration: 2000, label: "Order" },
  { phase: "assignRider", duration: 2500, label: "Track" },
  { phase: "riderAccept", duration: 2000, label: "Track" },
  { phase: "tracking", duration: 3500, label: "Track" },
  { phase: "nearDestination", duration: 2000, label: "Track" },
  { phase: "delivered", duration: 2000, label: "Delivered" },
  { phase: "rate", duration: 2500, label: "Delivered" },
];

const STATUS_STEPS = [
  { label: "Order Placed", icon: Receipt },
  { label: "Accepted by Restaurant", icon: CheckCircle2 },
  { label: "Preparing Your Order", icon: ChefHat },
  { label: "Ready for Pickup", icon: Package },
  { label: "Rider Assigned", icon: UserCheck },
  { label: "On the Way", icon: Bike },
  { label: "Delivered", icon: Home },
];

const STATUS_PROGRESS: Record<Phase, number> = {
  launch: 0, foodList: 0, restaurant: 0, menu: 0, addToCart: 0, cart: 0,
  checkout: 0, placing: 0, orderConfirm: 0, merchantAccept: 1,
  preparing: 2, assignRider: 3, riderAccept: 4, tracking: 5,
  nearDestination: 5, delivered: 6, rate: 6,
};

export default function MvpDemoSlide() {
  const [phaseIdx, setPhaseIdx] = useState(0);
  const [playing, setPlaying] = useState(true);
  const [cartQty, setCartQty] = useState(0);
  const [scrollY, setScrollY] = useState(0);
  const [riderProgress, setRiderProgress] = useState(0);
  const timerRef = useRef<ReturnType<typeof setTimeout> | null>(null);
  const scrollRef = useRef<ReturnType<typeof setInterval> | null>(null);
  const riderRef = useRef<ReturnType<typeof setInterval> | null>(null);

  const phase = PHASE_SEQUENCE[phaseIdx]?.phase ?? "launch";
  const phaseLabel = PHASE_SEQUENCE[phaseIdx]?.label ?? "Browse";
  const selectedRestaurant = RESTAURANTS[0];
  const selectedItem = selectedRestaurant.menu[0];
  const subtotal = selectedItem.price * Math.max(cartQty, 1);
  const total = subtotal + DELIVERY_FEE;

  const advance = useCallback(() => {
    setPhaseIdx((i) => {
      if (i >= PHASE_SEQUENCE.length - 1) return i;
      return i + 1;
    });
  }, []);

  useEffect(() => {
    if (!playing) return;
    const dur = PHASE_SEQUENCE[phaseIdx]?.duration ?? 2000;
    timerRef.current = setTimeout(advance, dur);
    return () => { if (timerRef.current) clearTimeout(timerRef.current); };
  }, [phaseIdx, playing, advance]);

  // Smooth scroll effect during menu browse
  useEffect(() => {
    if (phase === "menu" || phase === "foodList") {
      setScrollY(0);
      scrollRef.current = setInterval(() => {
        setScrollY((y) => y + 1.5);
      }, 30);
      return () => { if (scrollRef.current) clearInterval(scrollRef.current); };
    }
    setScrollY(0);
  }, [phase]);

  // Rider movement during tracking
  useEffect(() => {
    if (phase === "tracking" || phase === "nearDestination") {
      setRiderProgress(0);
      riderRef.current = setInterval(() => {
        setRiderProgress((p) => Math.min(p + (phase === "nearDestination" ? 2.5 : 1.2), 100));
      }, 50);
      return () => { if (riderRef.current) clearInterval(riderRef.current); };
    }
  }, [phase]);

  // Add to cart animation
  useEffect(() => {
    if (phase === "addToCart") {
      setCartQty(0);
      const t = setTimeout(() => setCartQty(1), 800);
      return () => clearTimeout(t);
    }
    if (phase === "cart" || phase === "checkout" || phase === "placing" || phase === "orderConfirm") {
      setCartQty(1);
    }
  }, [phase]);

  const replay = () => {
    setPhaseIdx(0);
    setPlaying(true);
    setCartQty(0);
    setScrollY(0);
    setRiderProgress(0);
  };

  const currentStepIdx = STATUS_PROGRESS[phase] ?? 0;

  return (
    <div
      style={{
        position: "relative",
        width: "100%",
        height: "100%",
        background: `linear-gradient(135deg, #0a1a16 0%, #0f172a 50%, #0a2d24 100%)`,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        overflow: "hidden",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
      }}
    >
      {/* Ambient glow */}
      <div style={{ position: "absolute", top: -100, left: "20%", width: 400, height: 400, borderRadius: "50%", background: `${GREEN}20`, filter: "blur(80px)" }} />
      <div style={{ position: "absolute", bottom: -100, right: "10%", width: 350, height: 350, borderRadius: "50%", background: `${ORANGE}15`, filter: "blur(80px)" }} />

      {/* Floating labels */}
      <div style={{ position: "absolute", top: 30, left: 0, right: 0, display: "flex", justifyContent: "center", gap: 24, zIndex: 5 }}>
        {["Browse", "Order", "Track", "Delivered"].map((label, i) => {
          const isActive = phaseLabel === label;
          const labels = ["Browse", "Order", "Track", "Delivered"];
          const activeIdx = labels.indexOf(phaseLabel);
          const isPast = i < activeIdx;
          return (
            <div key={label} style={{ display: "flex", alignItems: "center", gap: 8 }}>
              {i > 0 && (
                <div style={{
                  width: 30, height: 2,
                  background: isPast ? ORANGE : "rgba(255,255,255,0.15)",
                  transition: "background 0.4s",
                }} />
              )}
              <span style={{
                fontSize: 13,
                fontWeight: isActive ? 800 : 600,
                color: isActive ? ORANGE : isPast ? "rgba(255,255,255,0.5)" : "rgba(255,255,255,0.25)",
                transition: "all 0.4s",
                textTransform: "uppercase",
                letterSpacing: 1,
              }}>
                {label}
              </span>
            </div>
          );
        })}
      </div>

      {/* Phone frame */}
      <div
        style={{
          position: "relative",
          width: 300,
          height: 620,
          borderRadius: 42,
          background: "#0f172a",
          padding: 10,
          boxShadow: "0 20px 60px rgba(0,0,0,0.5), 0 0 0 2px rgba(255,255,255,0.05), inset 0 0 0 2px rgba(255,255,255,0.03)",
          zIndex: 10,
          flexShrink: 0,
        }}
      >
        {/* Notch */}
        <div style={{
          position: "absolute", top: 10, left: "50%", transform: "translateX(-50%)",
          width: 120, height: 24, background: "#0f172a", borderRadius: "0 0 16px 16px", zIndex: 20,
        }} />

        {/* Screen */}
        <div style={{
          width: "100%", height: "100%", borderRadius: 34, overflow: "hidden",
          background: "#f8fafc", position: "relative",
        }}>
          <PhoneScreen
            phase={phase}
            scrollY={scrollY}
            cartQty={cartQty}
            riderProgress={riderProgress}
            currentStepIdx={currentStepIdx}
            subtotal={subtotal}
            total={total}
            restaurant={selectedRestaurant}
            item={selectedItem}
          />
        </div>
      </div>

      {/* Replay button */}
      <button
        onClick={replay}
        style={{
          position: "absolute", bottom: 20, right: 20,
          display: "flex", alignItems: "center", gap: 8,
          padding: "10px 18px", borderRadius: 100,
          background: "rgba(255,255,255,0.1)", border: "1px solid rgba(255,255,255,0.15)",
          color: "#fff", fontSize: 12, fontWeight: 700, cursor: "pointer",
          fontFamily: "inherit", backdropFilter: "blur(10px)",
          transition: "all 0.2s",
        }}
      >
        <span style={{ fontSize: 14 }}>↻</span> Replay
      </button>

      {/* Progress bar */}
      <div style={{
        position: "absolute", bottom: 0, left: 0, right: 0, height: 3,
        background: "rgba(255,255,255,0.05)",
      }}>
        <div style={{
          height: "100%", width: `${((phaseIdx + 1) / PHASE_SEQUENCE.length) * 100}%`,
          background: `linear-gradient(90deg, ${GREEN}, ${ORANGE})`,
          transition: "width 0.5s ease",
          borderRadius: 3,
        }} />
      </div>
    </div>
  );
}

// ─── Phone Screen ───────────────────────────────────────────────────────────

function PhoneScreen({
  phase, scrollY, cartQty, riderProgress, currentStepIdx, subtotal, total, restaurant, item,
}: {
  phase: Phase;
  scrollY: number;
  cartQty: number;
  riderProgress: number;
  currentStepIdx: number;
  subtotal: number;
  total: number;
  restaurant: Restaurant;
  item: { name: string; price: number; desc: string; image: string };
}) {
  if (phase === "launch") return <LaunchScreen />;
  if (phase === "foodList") return <FoodListScreen scrollY={scrollY} />;
  if (phase === "restaurant") return <RestaurantScreen restaurant={restaurant} />;
  if (phase === "menu") return <MenuScreen restaurant={restaurant} scrollY={scrollY} />;
  if (phase === "addToCart") return <AddToCartScreen restaurant={restaurant} item={item} cartQty={cartQty} />;
  if (phase === "cart") return <CartScreen item={item} total={total} />;
  if (phase === "checkout") return <CheckoutScreen item={item} total={total} />;
  if (phase === "placing") return <PlacingScreen />;
  if (phase === "orderConfirm") return <OrderConfirmScreen />;
  if (phase === "merchantAccept" || phase === "preparing") return <MerchantScreen phase={phase} restaurant={restaurant} />;
  if (phase === "assignRider" || phase === "riderAccept") return <RiderAssignScreen phase={phase} />;
  if (phase === "tracking" || phase === "nearDestination") return <TrackingScreen riderProgress={riderProgress} currentStepIdx={currentStepIdx} phase={phase} />;
  if (phase === "delivered") return <DeliveredScreen />;
  if (phase === "rate") return <RateScreen />;
  return <LaunchScreen />;
}

// ─── Launch Screen ──────────────────────────────────────────────────────────

function LaunchScreen() {
  return (
    <div style={{
      width: "100%", height: "100%",
      background: `linear-gradient(135deg, ${GREEN} 0%, #0a3d33 100%)`,
      display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center",
      gap: 16, animation: "fadeIn 0.5s ease",
    }}>
      <style>{`@keyframes fadeIn { from { opacity: 0 } to { opacity: 1 } } @keyframes scaleIn { from { transform: scale(0.8); opacity: 0 } to { transform: scale(1); opacity: 1 } } @keyframes slideUp { from { transform: translateY(100%); opacity: 0 } to { transform: translateY(0); opacity: 1 } } @keyframes slideInRight { from { transform: translateX(100%); opacity: 0 } to { transform: translateX(0); opacity: 1 } } @keyframes slideInLeft { from { transform: translateX(-100%); opacity: 0 } to { transform: translateX(0); opacity: 1 } } @keyframes pulse { 0%,100% { opacity: 1 } 50% { opacity: 0.5 } } @keyframes spin { to { transform: rotate(360deg) } } @keyframes toastIn { from { transform: translateY(-20px); opacity: 0 } to { transform: translateY(0); opacity: 1 } } @keyframes ripple { from { transform: scale(0); opacity: 0.6 } to { transform: scale(2.5); opacity: 0 } } @keyframes checkPop { 0% { transform: scale(0) } 60% { transform: scale(1.2) } 100% { transform: scale(1) } }`}</style>
      <img src="/icons/ByaheOfficialLogo.svg" alt="Byahe365" style={{ width: 64, height: 64, animation: "scaleIn 0.8s ease" }} />
      <div style={{ color: "#fff", fontSize: 22, fontWeight: 900, animation: "fadeIn 1s ease 0.3s both" }}>Byahe365</div>
      <div style={{ color: ORANGE, fontSize: 12, fontWeight: 700, animation: "fadeIn 1s ease 0.6s both" }}>Your Digital Tourism & Mobility Super App</div>
      <div style={{ marginTop: 20, display: "flex", gap: 6, animation: "fadeIn 1s ease 1s both" }}>
        {[0, 1, 2].map((i) => (
          <div key={i} style={{
            width: 6, height: 6, borderRadius: "50%", background: "#fff",
            animation: `pulse 1.5s ease ${i * 0.2}s infinite`,
          }} />
        ))}
      </div>
    </div>
  );
}

// ─── Food List Screen ────────────────────────────────────────────────────────

function FoodListScreen({ scrollY }: { scrollY: number }) {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.4s ease" }}>
      {/* Header */}
      <div style={{ background: GREEN, padding: "20px 16px 16px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", marginBottom: 12 }}>
          <div>
            <h1 style={{ fontSize: 18, fontWeight: 900, color: "#fff", margin: 0 }}>Food Delivery</h1>
            <p style={{ fontSize: 11, color: "rgba(255,255,255,0.7)", margin: 0 }}>Order from local restaurants</p>
          </div>
          <div style={{ background: ORANGE, borderRadius: 12, padding: "8px 14px", color: "#fff", fontWeight: 800, fontSize: 12, display: "flex", alignItems: "center", gap: 6 }}>
            <ShoppingBag size={12} /> 1
          </div>
        </div>
        <div style={{ position: "relative" }}>
          <Search size={14} style={{ position: "absolute", left: 12, top: "50%", transform: "translateY(-50%)", color: "#94a3b8" }} />
          <div style={{ width: "100%", padding: "10px 12px 10px 36px", borderRadius: 12, border: "none", fontSize: 13, background: "rgba(255,255,255,0.15)", color: "#fff", boxSizing: "border-box" }}>
            Search restaurants...
          </div>
        </div>
      </div>

      {/* Category filter */}
      <div style={{ display: "flex", gap: 8, padding: "12px 16px", overflow: "hidden" }}>
        {["All", "Fastfood", "Cafe", "Casual"].map((cat, i) => (
          <div key={cat} style={{
            flexShrink: 0, padding: "7px 16px", borderRadius: 20, border: "none",
            background: i === 0 ? GREEN : "#fff", color: i === 0 ? "#fff" : "#64748b",
            fontSize: 11, fontWeight: 700, boxShadow: "0 1px 4px rgba(0,0,0,0.08)",
          }}>{cat}</div>
        ))}
      </div>

      {/* Restaurant cards */}
      <div style={{ padding: "0 16px", transform: `translateY(-${scrollY * 0.3}px)`, transition: "transform 0.1s linear" }}>
        <div style={{ display: "grid", gridTemplateColumns: "1fr 1fr", gap: 10 }}>
          {RESTAURANTS.map((r, i) => (
            <div key={i} style={{
              background: "#fff", borderRadius: 14, overflow: "hidden",
              boxShadow: "0 2px 8px rgba(0,0,0,0.06)",
              animation: `slideUp 0.4s ease ${i * 0.15}s both`,
            }}>
              <div style={{ height: 80, position: "relative", overflow: "hidden" }}>
                <img src={r.cover} alt={r.name} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
                <div style={{ position: "absolute", top: 6, right: 6, background: "#dcfce7", color: "#166534", fontSize: 9, fontWeight: 800, padding: "2px 7px", borderRadius: 6 }}>OPEN</div>
              </div>
              <div style={{ padding: "8px 10px 10px" }}>
                <div style={{ fontSize: 12, fontWeight: 800, color: "#0f172a", marginBottom: 2, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{r.name}</div>
                <div style={{ fontSize: 10, color: "#64748b", textTransform: "capitalize" }}>{r.category}</div>
                <div style={{ display: "flex", alignItems: "center", gap: 4, marginTop: 4 }}>
                  <Star size={10} style={{ color: ORANGE, fill: ORANGE }} />
                  <span style={{ fontSize: 10, fontWeight: 700, color: "#0f172a" }}>{r.rating}</span>
                  <span style={{ fontSize: 10, color: "#94a3b8" }}>·</span>
                  <MapPin size={10} style={{ color: "#94a3b8" }} />
                  <span style={{ fontSize: 10, color: "#94a3b8" }}>{r.city}</span>
                </div>
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

// ─── Restaurant Screen ──────────────────────────────────────────────────────

function RestaurantScreen({ restaurant }: { restaurant: Restaurant }) {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "slideInRight 0.4s ease" }}>
      <div style={{ height: 160, position: "relative", overflow: "hidden" }}>
        <img src={restaurant.cover} alt={restaurant.name} style={{ width: "100%", height: "100%", objectFit: "cover" }} />
        <div style={{ position: "absolute", top: 14, left: 14, width: 32, height: 32, borderRadius: 10, background: "rgba(0,0,0,0.5)", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <ArrowLeft size={14} color="#fff" />
        </div>
      </div>
      <div style={{ background: "#fff", padding: "14px 16px", borderBottom: "1px solid #f1f5f9" }}>
        <h1 style={{ fontSize: 16, fontWeight: 900, color: "#0f172a", margin: "0 0 4px" }}>{restaurant.name}</h1>
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
          <span style={{ fontSize: 11, color: "#64748b", textTransform: "capitalize" }}>{restaurant.category}</span>
          <span style={{ width: 3, height: 3, borderRadius: "50%", background: "#cbd5e1" }} />
          <span style={{ fontSize: 11, color: "#64748b" }}>{restaurant.city}</span>
          <span style={{ fontSize: 10, fontWeight: 800, padding: "2px 8px", borderRadius: 8, background: "#dcfce7", color: "#166534" }}>OPEN</span>
        </div>
        <div style={{ marginTop: 8, fontSize: 11, color: "#64748b", display: "flex", gap: 16 }}>
          <span style={{ display: "flex", alignItems: "center", gap: 4 }}>
            <Bike size={12} style={{ color: GREEN }} /> ₱{DELIVERY_FEE} delivery
          </span>
          <span style={{ display: "flex", alignItems: "center", gap: 4 }}>
            <Star size={12} style={{ color: ORANGE, fill: ORANGE }} /> {restaurant.rating}
          </span>
        </div>
      </div>
      {/* Category tab */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "0 16px" }}>
        <div style={{ display: "flex", gap: 0 }}>
          <div style={{ padding: "10px 14px", borderBottom: `2px solid ${GREEN}`, color: GREEN, fontWeight: 800, fontSize: 12 }}>Bestsellers</div>
          <div style={{ padding: "10px 14px", borderBottom: "2px solid transparent", color: "#64748b", fontWeight: 600, fontSize: 12 }}>Drinks</div>
        </div>
      </div>
      <div style={{ padding: "8px 0" }}>
        <div style={{ padding: "8px 16px 4px", fontSize: 10, fontWeight: 800, color: "#94a3b8", textTransform: "uppercase", letterSpacing: "0.05em" }}>Bestsellers</div>
        {restaurant.menu.slice(0, 2).map((m, i) => (
          <div key={i} style={{ display: "flex", alignItems: "center", gap: 10, padding: "10px 16px", background: "#fff", marginBottom: 1, animation: `fadeIn 0.3s ease ${i * 0.2}s both` }}>
            <img src={m.image} alt={m.name} style={{ width: 56, height: 56, borderRadius: 10, objectFit: "cover", flexShrink: 0 }} />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a", marginBottom: 2 }}>{m.name}</div>
              <div style={{ fontSize: 10, color: "#64748b", marginBottom: 4, lineHeight: 1.3, overflow: "hidden", display: "-webkit-box", WebkitLineClamp: 1, WebkitBoxOrient: "vertical" }}>{m.desc}</div>
              <div style={{ fontSize: 12, fontWeight: 800, color: GREEN }}>₱{m.price}</div>
            </div>
            <div style={{ width: 24, height: 24, borderRadius: 8, background: GREEN, color: "#fff", display: "flex", alignItems: "center", justifyContent: "center" }}>
              <Plus size={14} />
            </div>
          </div>
        ))}
      </div>
    </div>
  );
}

// ─── Menu Screen (scrolling) ─────────────────────────────────────────────────

function MenuScreen({ restaurant, scrollY }: { restaurant: Restaurant; scrollY: number }) {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.3s ease" }}>
      <div style={{ height: 140, position: "relative", overflow: "hidden" }}>
        <img src={restaurant.cover} alt="" style={{ width: "100%", height: "100%", objectFit: "cover" }} />
        <div style={{ position: "absolute", top: 12, left: 12, width: 30, height: 30, borderRadius: 10, background: "rgba(0,0,0,0.5)", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <ArrowLeft size={13} color="#fff" />
        </div>
      </div>
      <div style={{ background: "#fff", padding: "12px 16px", borderBottom: "1px solid #f1f5f9" }}>
        <div style={{ fontSize: 15, fontWeight: 900, color: "#0f172a" }}>{restaurant.name}</div>
        <div style={{ fontSize: 11, color: "#64748b", marginTop: 2 }}>{restaurant.category} · {restaurant.city}</div>
      </div>
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "0 16px" }}>
        <div style={{ display: "flex" }}>
          <div style={{ padding: "8px 12px", borderBottom: `2px solid ${GREEN}`, color: GREEN, fontWeight: 800, fontSize: 11 }}>Bestsellers</div>
          <div style={{ padding: "8px 12px", borderBottom: "2px solid transparent", color: "#64748b", fontWeight: 600, fontSize: 11 }}>Drinks</div>
          <div style={{ padding: "8px 12px", borderBottom: "2px solid transparent", color: "#64748b", fontWeight: 600, fontSize: 11 }}>Sides</div>
        </div>
      </div>
      <div style={{ overflow: "hidden", height: 380, position: "relative" }}>
        <div style={{ transform: `translateY(-${scrollY}px)`, transition: "transform 0.1s linear" }}>
          {restaurant.menu.concat(restaurant.menu).map((m, i) => (
            <div key={i} style={{ display: "flex", alignItems: "center", gap: 10, padding: "10px 16px", background: "#fff", marginBottom: 1 }}>
              <img src={m.image} alt={m.name} style={{ width: 52, height: 52, borderRadius: 10, objectFit: "cover", flexShrink: 0 }} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a", marginBottom: 2 }}>{m.name}</div>
                <div style={{ fontSize: 10, color: "#64748b", marginBottom: 4, lineHeight: 1.3, overflow: "hidden", display: "-webkit-box", WebkitLineClamp: 1, WebkitBoxOrient: "vertical" }}>{m.desc}</div>
                <div style={{ fontSize: 12, fontWeight: 800, color: GREEN }}>₱{m.price}</div>
              </div>
              <div style={{ width: 24, height: 24, borderRadius: 8, background: GREEN, color: "#fff", display: "flex", alignItems: "center", justifyContent: "center" }}>
                <Plus size={14} />
              </div>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}

// ─── Add to Cart Screen ──────────────────────────────────────────────────────

function AddToCartScreen({ restaurant, item, cartQty }: { restaurant: Restaurant; item: { name: string; price: number; desc: string; image: string }; cartQty: number }) {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.3s ease" }}>
      <div style={{ height: 120, position: "relative", overflow: "hidden" }}>
        <img src={restaurant.cover} alt="" style={{ width: "100%", height: "100%", objectFit: "cover" }} />
      </div>
      <div style={{ background: "#fff", padding: "12px 16px" }}>
        <div style={{ fontSize: 14, fontWeight: 900, color: "#0f172a" }}>{restaurant.name}</div>
      </div>
      <div style={{ padding: "8px 0" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "12px 16px", background: "#fff" }}>
          <img src={item.image} alt={item.name} style={{ width: 60, height: 60, borderRadius: 12, objectFit: "cover", flexShrink: 0 }} />
          <div style={{ flex: 1 }}>
            <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a", marginBottom: 2 }}>{item.name}</div>
            <div style={{ fontSize: 11, color: "#64748b", marginBottom: 4, lineHeight: 1.3 }}>{item.desc}</div>
            <div style={{ fontSize: 13, fontWeight: 800, color: GREEN }}>₱{item.price}</div>
          </div>
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            {cartQty > 0 && (
              <>
                <div style={{ width: 26, height: 26, borderRadius: 8, border: `1.5px solid ${GREEN}`, background: "#fff", color: GREEN, display: "flex", alignItems: "center", justifyContent: "center", fontWeight: 800, fontSize: 14 }}>−</div>
                <span style={{ fontSize: 13, fontWeight: 800, color: "#0f172a", minWidth: 14, textAlign: "center" }}>{cartQty}</span>
              </>
            )}
            <div style={{
              width: 26, height: 26, borderRadius: 8, border: "none", background: GREEN, color: "#fff",
              display: "flex", alignItems: "center", justifyContent: "center", fontWeight: 800,
              animation: cartQty === 0 ? "ripple 0.6s ease" : "none",
            }}>
              <Plus size={14} />
            </div>
          </div>
        </div>
      </div>
      {/* Sticky cart bar */}
      {cartQty > 0 && (
        <div style={{ position: "absolute", bottom: 0, left: 0, right: 0, padding: "12px 16px", background: "linear-gradient(to top, rgba(248,250,252,0.98) 80%, transparent)", animation: "slideUp 0.3s ease" }}>
          <div style={{
            width: "100%", background: GREEN, color: "#fff", borderRadius: 14, padding: "12px 18px",
            fontWeight: 800, fontSize: 13, display: "flex", alignItems: "center", justifyContent: "space-between",
          }}>
            <span style={{ background: "rgba(255,255,255,0.2)", borderRadius: 8, padding: "2px 10px", fontSize: 11 }}>1</span>
            <span>View Cart</span>
            <span>₱{item.price}</span>
          </div>
        </div>
      )}
    </div>
  );
}

// ─── Cart Screen ─────────────────────────────────────────────────────────────

function CartScreen({ item, total }: { item: { name: string; price: number }; total: number }) {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "slideInRight 0.4s ease" }}>
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "14px 16px", display: "flex", alignItems: "center", gap: 10 }}>
        <div style={{ width: 32, height: 32, borderRadius: 10, background: "#f1f5f9", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <ArrowLeft size={13} color="#0f172a" />
        </div>
        <div>
          <div style={{ fontSize: 15, fontWeight: 900, color: "#0f172a" }}>Your Order</div>
          <div style={{ fontSize: 11, color: "#64748b" }}>Mang Inasal Calapan</div>
        </div>
      </div>
      <div style={{ padding: "12px 16px 0" }}>
        {/* Items */}
        <div style={{ background: "#fff", borderRadius: 14, overflow: "hidden", marginBottom: 10, animation: "fadeIn 0.4s ease" }}>
          <div style={{ padding: "12px 14px 8px", borderBottom: "1px solid #f8fafc", fontSize: 12, fontWeight: 800, color: "#0f172a" }}>Items</div>
          <div style={{ display: "flex", alignItems: "center", gap: 10, padding: "10px 14px", borderBottom: "1px solid #f8fafc" }}>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{item.name}</div>
              <div style={{ fontSize: 11, color: "#64748b" }}>₱{item.price} each</div>
            </div>
            <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
              <div style={{ width: 24, height: 24, borderRadius: 8, border: "1.5px solid #e2e8f0", display: "flex", alignItems: "center", justifyContent: "center", fontSize: 14, fontWeight: 800 }}>−</div>
              <span style={{ fontSize: 12, fontWeight: 800, minWidth: 16, textAlign: "center" }}>1</span>
              <div style={{ width: 24, height: 24, borderRadius: 8, border: "none", background: GREEN, color: "#fff", display: "flex", alignItems: "center", justifyContent: "center", fontSize: 14, fontWeight: 800 }}>+</div>
            </div>
            <div style={{ fontSize: 12, fontWeight: 800, color: GREEN, minWidth: 50, textAlign: "right" }}>₱{item.price}</div>
          </div>
        </div>
        {/* Address */}
        <div style={{ background: "#fff", borderRadius: 14, padding: "14px", marginBottom: 10, animation: "fadeIn 0.4s ease 0.1s both" }}>
          <div style={{ fontSize: 12, fontWeight: 800, color: "#0f172a", marginBottom: 10, display: "flex", alignItems: "center", gap: 6 }}>
            <MapPin size={13} style={{ color: GREEN }} /> Delivery Address
          </div>
          <div style={{ border: `1.5px solid ${GREEN}`, borderRadius: 10, padding: "10px 12px", background: `${GREEN}06` }}>
            <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>123 Rizal Street</div>
            <div style={{ fontSize: 10, color: "#64748b", marginTop: 1 }}>Barangay 1 · Calapan City</div>
          </div>
        </div>
        {/* Summary */}
        <div style={{ background: "#fff", borderRadius: 14, padding: "14px", marginBottom: 10, animation: "fadeIn 0.4s ease 0.2s both" }}>
          <div style={{ fontSize: 12, fontWeight: 800, color: "#0f172a", marginBottom: 10 }}>Order Summary</div>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 6, fontSize: 12, color: "#64748b" }}>
            <span>Subtotal</span><span>₱{item.price}</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 10, fontSize: 12, color: "#64748b" }}>
            <span>Delivery fee</span><span>₱{DELIVERY_FEE}</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", fontSize: 14, fontWeight: 900, borderTop: "1px solid #f1f5f9", paddingTop: 10 }}>
            <span style={{ color: "#0f172a" }}>Total</span><span style={{ color: GREEN }}>₱{total}</span>
          </div>
        </div>
      </div>
    </div>
  );
}

// ─── Checkout Screen ─────────────────────────────────────────────────────────

function CheckoutScreen({ item, total }: { item: { name: string; price: number }; total: number }) {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.3s ease" }}>
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "14px 16px", display: "flex", alignItems: "center", gap: 10 }}>
        <div style={{ width: 32, height: 32, borderRadius: 10, background: "#f1f5f9", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <ArrowLeft size={13} color="#0f172a" />
        </div>
        <div style={{ fontSize: 15, fontWeight: 900, color: "#0f172a" }}>Checkout</div>
      </div>
      <div style={{ padding: "12px 16px 0" }}>
        {/* Payment method */}
        <div style={{ background: "#fff", borderRadius: 14, padding: "14px", marginBottom: 10, animation: "fadeIn 0.3s ease" }}>
          <div style={{ fontSize: 12, fontWeight: 800, color: "#0f172a", marginBottom: 10 }}>Payment Method</div>
          {[
            { icon: Wallet, label: "GCash", sub: "Balance: ₱2,500", selected: true },
            { icon: CreditCard, label: "Cash on Delivery", sub: "Pay when food arrives", selected: false },
          ].map((p, i) => {
            const Icon = p.icon;
            return (
              <div key={i} style={{
                display: "flex", alignItems: "center", gap: 10, padding: "10px 12px", borderRadius: 10,
                border: p.selected ? `1.5px solid ${GREEN}` : "1.5px solid #e2e8f0",
                background: p.selected ? `${GREEN}06` : "#fff", marginBottom: 8,
                animation: `fadeIn 0.3s ease ${0.1 + i * 0.15}s both`,
              }}>
                <div style={{ width: 32, height: 32, borderRadius: 8, background: p.selected ? `${GREEN}15` : "#f1f5f9", display: "flex", alignItems: "center", justifyContent: "center" }}>
                  <Icon size={14} style={{ color: p.selected ? GREEN : "#64748b" }} />
                </div>
                <div style={{ flex: 1 }}>
                  <div style={{ fontSize: 12, fontWeight: 700, color: "#0f172a" }}>{p.label}</div>
                  <div style={{ fontSize: 10, color: "#64748b" }}>{p.sub}</div>
                </div>
                {p.selected && (
                  <div style={{ width: 18, height: 18, borderRadius: "50%", background: GREEN, display: "flex", alignItems: "center", justifyContent: "center", animation: "checkPop 0.3s ease" }}>
                    <CheckCircle2 size={12} color="#fff" />
                  </div>
                )}
              </div>
            );
          })}
        </div>
        {/* Summary */}
        <div style={{ background: "#fff", borderRadius: 14, padding: "14px", marginBottom: 10, animation: "fadeIn 0.3s ease 0.2s both" }}>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 6, fontSize: 12, color: "#64748b" }}>
            <span>{item.name} × 1</span><span>₱{item.price}</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", marginBottom: 6, fontSize: 12, color: "#64748b" }}>
            <span>Delivery fee</span><span>₱{DELIVERY_FEE}</span>
          </div>
          <div style={{ display: "flex", justifyContent: "space-between", fontSize: 14, fontWeight: 900, borderTop: "1px solid #f1f5f9", paddingTop: 10 }}>
            <span style={{ color: "#0f172a" }}>Total</span><span style={{ color: GREEN }}>₱{total}</span>
          </div>
        </div>
        {/* Place order button */}
        <div style={{
          width: "100%", background: GREEN, color: "#fff", borderRadius: 14, padding: "14px",
          fontWeight: 800, fontSize: 14, textAlign: "center",
          animation: "ripple 0.6s ease",
        }}>
          Place Order · ₱{total}
        </div>
      </div>
    </div>
  );
}

// ─── Placing Order Screen ────────────────────────────────────────────────────

function PlacingScreen() {
  return (
    <div style={{
      width: "100%", height: "100%", background: "#f8fafc",
      display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 16,
      animation: "fadeIn 0.3s ease",
    }}>
      <div style={{
        width: 56, height: 56, borderRadius: "50%", border: `3px solid ${GREEN}20`,
        borderTopColor: GREEN, animation: "spin 0.8s linear infinite",
      }} />
      <div style={{ fontSize: 14, fontWeight: 700, color: "#0f172a" }}>Placing your order...</div>
      <div style={{ fontSize: 12, color: "#94a3b8" }}>Connecting to Mang Inasal Calapan</div>
    </div>
  );
}

// ─── Order Confirm Screen ────────────────────────────────────────────────────

function OrderConfirmScreen() {
  return (
    <div style={{
      width: "100%", height: "100%", background: `linear-gradient(135deg, ${GREEN} 0%, #0a3d33 100%)`,
      display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12,
      animation: "fadeIn 0.4s ease",
    }}>
      <div style={{
        width: 64, height: 64, borderRadius: "50%", background: "rgba(255,255,255,0.15)",
        display: "flex", alignItems: "center", justifyContent: "center",
        animation: "checkPop 0.5s ease",
      }}>
        <CheckCircle2 size={36} color="#fff" />
      </div>
      <div style={{ color: "#fff", fontSize: 18, fontWeight: 900 }}>Order Confirmed!</div>
      <div style={{ color: "rgba(255,255,255,0.7)", fontSize: 12, textAlign: "center", maxWidth: 200 }}>
        Your order from Mang Inasal Calapan has been placed successfully.
      </div>
      <div style={{ marginTop: 8, padding: "6px 16px", borderRadius: 20, background: "rgba(255,255,255,0.1)", color: "#fff", fontSize: 11, fontWeight: 700 }}>
        Order #BYH2026
      </div>
    </div>
  );
}

// ─── Merchant Screen ─────────────────────────────────────────────────────────

function MerchantScreen({ phase, restaurant }: { phase: Phase; restaurant: Restaurant }) {
  const isAccept = phase === "merchantAccept";
  const isPrep = phase === "preparing";
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.3s ease" }}>
      {/* Merchant header */}
      <div style={{ background: "#1e293b", padding: "14px 16px", display: "flex", alignItems: "center", gap: 10 }}>
        <div style={{ width: 36, height: 36, borderRadius: 10, background: `${GREEN}30`, display: "flex", alignItems: "center", justifyContent: "center" }}>
          <Store size={16} color={GREEN} />
        </div>
        <div>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#fff" }}>Merchant Dashboard</div>
          <div style={{ fontSize: 10, color: "rgba(255,255,255,0.5)" }}>{restaurant.name}</div>
        </div>
      </div>
      {/* New order notification */}
      <div style={{ padding: "12px 16px" }}>
        <div style={{
          background: "#fff", borderRadius: 14, padding: "14px", marginBottom: 10,
          border: "1px solid #f1f5f9", animation: "toastIn 0.4s ease",
        }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8, marginBottom: 10 }}>
            <div style={{ width: 8, height: 8, borderRadius: "50%", background: ORANGE, animation: "pulse 1s infinite" }} />
            <span style={{ fontSize: 11, fontWeight: 800, color: ORANGE, textTransform: "uppercase", letterSpacing: 0.5 }}>New Order</span>
          </div>
          <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a", marginBottom: 4 }}>Chicken Inasal × 1</div>
          <div style={{ fontSize: 11, color: "#64748b", marginBottom: 10 }}>₱{restaurant.menu[0].price} · Calapan City</div>
          {isAccept && (
            <div style={{
              width: "100%", background: GREEN, color: "#fff", borderRadius: 10, padding: "10px",
              fontWeight: 800, fontSize: 12, textAlign: "center", animation: "ripple 0.5s ease",
            }}>
              ✓ Accept Order
            </div>
          )}
          {isPrep && (
            <div style={{ display: "flex", alignItems: "center", gap: 8, padding: "8px 10px", borderRadius: 10, background: "#fff7ed", border: "1px solid #fed7aa" }}>
              <ChefHat size={14} style={{ color: "#d97706" }} />
              <span style={{ fontSize: 11, fontWeight: 700, color: "#92400e" }}>Preparing order...</span>
              <div style={{ marginLeft: "auto", width: 16, height: 16, borderRadius: "50%", border: "2px solid #d9770620", borderTopColor: "#d97706", animation: "spin 0.8s linear infinite" }} />
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

// ─── Rider Assignment Screen ─────────────────────────────────────────────────

function RiderAssignScreen({ phase }: { phase: Phase }) {
  const isAssign = phase === "assignRider";
  const isAccept = phase === "riderAccept";
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.3s ease" }}>
      <div style={{ background: "#1e293b", padding: "14px 16px", display: "flex", alignItems: "center", gap: 10 }}>
        <div style={{ width: 36, height: 36, borderRadius: 10, background: `${ORANGE}30`, display: "flex", alignItems: "center", justifyContent: "center" }}>
          <Bike size={16} color={ORANGE} />
        </div>
        <div>
          <div style={{ fontSize: 13, fontWeight: 800, color: "#fff" }}>Rider Pool</div>
          <div style={{ fontSize: 10, color: "rgba(255,255,255,0.5)" }}>Juan Dela Cruz</div>
        </div>
      </div>
      <div style={{ padding: "12px 16px" }}>
        <div style={{ background: "#fff", borderRadius: 14, padding: "14px", marginBottom: 10, animation: "toastIn 0.4s ease" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 10, marginBottom: 10 }}>
            <div style={{ width: 40, height: 40, borderRadius: "50%", background: `${GREEN}15`, display: "flex", alignItems: "center", justifyContent: "center" }}>
              <Bike size={18} style={{ color: GREEN }} />
            </div>
            <div style={{ flex: 1 }}>
              <div style={{ fontSize: 13, fontWeight: 700, color: "#0f172a" }}>Juan Dela Cruz</div>
              <div style={{ fontSize: 10, color: "#64748b" }}>★ 4.9 · 2.1 km away</div>
            </div>
          </div>
          <div style={{ fontSize: 11, color: "#64748b", marginBottom: 10, lineHeight: 1.4 }}>
            Pickup: Mang Inasal Calapan → 123 Rizal Street, Calapan City
          </div>
          {isAssign && (
            <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 8, padding: "8px", borderRadius: 10, background: "#fff7ed" }}>
              <div style={{ width: 16, height: 16, borderRadius: "50%", border: "2px solid #f7941d20", borderTopColor: ORANGE, animation: "spin 0.8s linear infinite" }} />
              <span style={{ fontSize: 11, fontWeight: 700, color: "#92400e" }}>Notifying rider...</span>
            </div>
          )}
          {isAccept && (
            <div style={{
              width: "100%", background: GREEN, color: "#fff", borderRadius: 10, padding: "10px",
              fontWeight: 800, fontSize: 12, textAlign: "center", animation: "checkPop 0.4s ease",
            }}>
              ✓ Order Accepted
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

// ─── Tracking Screen ─────────────────────────────────────────────────────────

function TrackingScreen({ riderProgress, currentStepIdx, phase }: { riderProgress: number; currentStepIdx: number; phase: Phase }) {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.3s ease" }}>
      {/* Header */}
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "14px 16px", display: "flex", alignItems: "center", gap: 10 }}>
        <div style={{ width: 32, height: 32, borderRadius: 10, background: "#f1f5f9", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <ArrowLeft size={13} color="#0f172a" />
        </div>
        <div style={{ flex: 1 }}>
          <div style={{ fontSize: 14, fontWeight: 900, color: "#0f172a" }}>Order Tracking</div>
          <div style={{ fontSize: 11, color: "#64748b" }}>Mang Inasal Calapan</div>
        </div>
        <div style={{ padding: "3px 10px", borderRadius: 20, background: `${ORANGE}15`, fontSize: 11, fontWeight: 800, color: ORANGE }}>
          {phase === "nearDestination" ? "Arriving" : "On the way"}
        </div>
      </div>

      {/* Map */}
      <div style={{
        height: 200, position: "relative", overflow: "hidden",
        background: "linear-gradient(135deg, #e8f5e9 0%, #c8e6c9 50%, #e8f5e9 100%)",
      }}>
        {/* Map grid lines */}
        <div style={{ position: "absolute", inset: 0, opacity: 0.15 }}>
          {[...Array(8)].map((_, i) => (
            <div key={`h${i}`} style={{ position: "absolute", left: 0, right: 0, top: `${i * 14.3}%`, height: 1, background: GREEN }} />
          ))}
          {[...Array(6)].map((_, i) => (
            <div key={`v${i}`} style={{ position: "absolute", top: 0, bottom: 0, left: `${i * 16.6}%`, width: 1, background: GREEN }} />
          ))}
        </div>
        {/* Route line */}
        <svg style={{ position: "absolute", inset: 0, width: "100%", height: "100%" }} viewBox="0 0 300 200" preserveAspectRatio="none">
          <path d="M 50 160 Q 100 120, 150 100 T 250 40" stroke={GREEN} strokeWidth="3" fill="none" strokeDasharray="6 4" opacity="0.4" />
        </svg>
        {/* Restaurant pin */}
        <div style={{ position: "absolute", bottom: "15%", left: "12%", display: "flex", flexDirection: "column", alignItems: "center" }}>
          <div style={{ width: 28, height: 28, borderRadius: "50% 50% 50% 0", background: GREEN, transform: "rotate(-45deg)", display: "flex", alignItems: "center", justifyContent: "center", border: "2px solid #fff", boxShadow: "0 2px 8px rgba(0,0,0,0.2)" }}>
            <Store size={12} color="#fff" style={{ transform: "rotate(45deg)" }} />
          </div>
        </div>
        {/* Destination pin */}
        <div style={{ position: "absolute", top: "15%", right: "12%", display: "flex", flexDirection: "column", alignItems: "center" }}>
          <div style={{ width: 28, height: 28, borderRadius: "50% 50% 50% 0", background: ORANGE, transform: "rotate(-45deg)", display: "flex", alignItems: "center", justifyContent: "center", border: "2px solid #fff", boxShadow: "0 2px 8px rgba(0,0,0,0.2)" }}>
            <Home size={12} color="#fff" style={{ transform: "rotate(45deg)" }} />
          </div>
        </div>
        {/* Rider moving along route */}
        <div style={{
          position: "absolute",
          left: `${12 + riderProgress * 0.7}%`,
          top: `${75 - riderProgress * 0.55}%`,
          transition: "left 0.1s linear, top 0.1s linear",
          zIndex: 5,
        }}>
          <div style={{
            width: 32, height: 32, borderRadius: "50%", background: "#fff",
            display: "flex", alignItems: "center", justifyContent: "center",
            border: `2px solid ${ORANGE}`, boxShadow: "0 4px 12px rgba(0,0,0,0.15)",
            animation: "pulse 1.5s infinite",
          }}>
            <Bike size={16} style={{ color: ORANGE }} />
          </div>
        </div>
      </div>

      {/* Status timeline */}
      <div style={{ padding: "12px 16px 0" }}>
        <div style={{ background: "#fff", borderRadius: 14, padding: "14px", marginBottom: 10 }}>
          <div style={{ fontSize: 12, fontWeight: 800, color: "#0f172a", marginBottom: 12 }}>Order Status</div>
          {STATUS_STEPS.map((step, idx) => {
            const done = idx <= currentStepIdx;
            const isCurrent = idx === currentStepIdx && idx < 6;
            const Icon = step.icon;
            return (
              <div key={idx} style={{ display: "flex", gap: 10, marginBottom: idx < STATUS_STEPS.length - 1 ? 0 : 0 }}>
                <div style={{ display: "flex", flexDirection: "column", alignItems: "center" }}>
                  <div style={{
                    position: "relative", width: 26, height: 26, borderRadius: "50%",
                    background: done ? GREEN : "#f1f5f9",
                    display: "flex", alignItems: "center", justifyContent: "center",
                    flexShrink: 0, transition: "all 0.3s",
                    boxShadow: isCurrent ? `0 0 0 3px ${GREEN}30` : "none",
                  }}>
                    <Icon size={11} color={done ? "#fff" : "#94a3b8"} />
                  </div>
                  {idx < STATUS_STEPS.length - 1 && (
                    <div style={{ width: 2, flex: 1, minHeight: 16, background: done ? GREEN : "#f1f5f9", margin: "3px 0" }} />
                  )}
                </div>
                <div style={{ flex: 1, paddingBottom: idx < STATUS_STEPS.length - 1 ? 10 : 0 }}>
                  <div style={{ fontSize: 11, fontWeight: done ? 800 : 600, color: done ? "#0f172a" : "#94a3b8", paddingTop: 5 }}>
                    {step.label}
                  </div>
                </div>
              </div>
            );
          })}
        </div>
        {/* Rider info */}
        <div style={{ background: "#f0fdf4", borderRadius: 12, padding: "10px 14px", border: "1px solid #bbf7d0", display: "flex", alignItems: "center", gap: 8 }}>
          <Bike size={14} style={{ color: GREEN }} />
          <div>
            <div style={{ fontSize: 10, fontWeight: 800, color: "#14532d" }}>Your Rider</div>
            <div style={{ fontSize: 11, color: "#166534" }}>Juan Dela Cruz · 0917 123 4567</div>
          </div>
        </div>
      </div>
    </div>
  );
}

// ─── Delivered Screen ────────────────────────────────────────────────────────

function DeliveredScreen() {
  return (
    <div style={{
      width: "100%", height: "100%", background: `linear-gradient(135deg, ${GREEN} 0%, #0a3d33 100%)`,
      display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12,
      animation: "fadeIn 0.4s ease",
    }}>
      <div style={{
        width: 72, height: 72, borderRadius: "50%", background: "rgba(255,255,255,0.15)",
        display: "flex", alignItems: "center", justifyContent: "center",
        animation: "checkPop 0.5s ease",
      }}>
        <CheckCircle2 size={40} color="#fff" />
      </div>
      <div style={{ color: "#fff", fontSize: 20, fontWeight: 900 }}>Delivered Successfully</div>
      <div style={{ color: ORANGE, fontSize: 14, fontWeight: 700 }}>Welcome to Byahe365.</div>
      <div style={{ marginTop: 8, color: "rgba(255,255,255,0.5)", fontSize: 11, textAlign: "center", maxWidth: 200 }}>
        Juan Dela Cruz has delivered your order from Mang Inasal Calapan.
      </div>
    </div>
  );
}

// ─── Rate Screen ─────────────────────────────────────────────────────────────

function RateScreen() {
  return (
    <div style={{ width: "100%", height: "100%", background: "#f8fafc", overflow: "hidden", animation: "fadeIn 0.3s ease" }}>
      <div style={{ background: "#fff", borderBottom: "1px solid #f1f5f9", padding: "14px 16px", display: "flex", alignItems: "center", gap: 10 }}>
        <div style={{ width: 32, height: 32, borderRadius: 10, background: "#f1f5f9", display: "flex", alignItems: "center", justifyContent: "center" }}>
          <ArrowLeft size={13} color="#0f172a" />
        </div>
        <div style={{ fontSize: 15, fontWeight: 900, color: "#0f172a" }}>Rate Your Experience</div>
      </div>
      <div style={{ padding: "24px 16px", display: "flex", flexDirection: "column", alignItems: "center", gap: 16 }}>
        <div style={{
          width: 56, height: 56, borderRadius: "50%", background: `${GREEN}15`,
          display: "flex", alignItems: "center", justifyContent: "center",
          animation: "checkPop 0.4s ease",
        }}>
          <Bike size={26} style={{ color: GREEN }} />
        </div>
        <div style={{ fontSize: 14, fontWeight: 800, color: "#0f172a" }}>How was your delivery?</div>
        <div style={{ display: "flex", gap: 8 }}>
          {[1, 2, 3, 4, 5].map((s) => (
            <div key={s} style={{
              width: 36, height: 36, borderRadius: 10, background: s <= 5 ? `${ORANGE}15` : "#f1f5f9",
              display: "flex", alignItems: "center", justifyContent: "center",
              animation: `checkPop 0.3s ease ${s * 0.08}s both`,
            }}>
              <StarIcon size={18} style={{ color: ORANGE, fill: ORANGE }} />
            </div>
          ))}
        </div>
        <div style={{
          width: "100%", background: GREEN, color: "#fff", borderRadius: 14, padding: "14px",
          fontWeight: 800, fontSize: 14, textAlign: "center", marginTop: 8,
          animation: "ripple 0.5s ease",
        }}>
          Submit Rating
        </div>
        <div style={{ marginTop: 8, textAlign: "center" }}>
          <div style={{ fontSize: 16, fontWeight: 900, color: GREEN }}>Delivered Successfully</div>
          <div style={{ fontSize: 13, fontWeight: 700, color: ORANGE, marginTop: 4 }}>Welcome to Byahe365.</div>
        </div>
      </div>
    </div>
  );
}
