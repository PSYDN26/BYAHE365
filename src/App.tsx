import { Router, useRouter, Navigate } from "./lib/router";
import { AuthProvider, useAuth } from "./lib/AuthContext";
import SplashPage from "./pages/SplashPage";
import LoginPage from "./pages/LoginPage";
import RegisterPage from "./pages/RegisterPage";
import HomePage from "./pages/HomePage";
import ProfilePage from "./pages/ProfilePage";
import ServicesPage from "./pages/ServicesPage";
import FeedPage from "./pages/FeedPage";
import QRPage from "./pages/QRPage";
import CouponsPage from "./pages/CouponsPage";
import ActivityPage from "./pages/ActivityPage";
import AppShell from "./components/AppShell";
import AdminShell from "./admin/AdminShell";
import AdminDashboard from "./admin/AdminDashboard";
import AdminApplicationsPage from "./admin/AdminApplicationsPage";
import AdminUsersPage from "./admin/AdminUsersPage";
import AdminAuditPage from "./admin/AdminAuditPage";
import AdminOrgsPage from "./admin/AdminOrgsPage";
import AdminPermissionsPage from "./admin/AdminPermissionsPage";
import ArchitectureExplorer from "./admin/ArchitectureExplorer";
import OrganizerDashboard from "./organizer/OrganizerDashboard";
import OrganizerEventsPage from "./organizer/OrganizerEventsPage";
import OrganizerScannerPage from "./organizer/OrganizerScannerPage";
import OrganizerBookingsPage from "./organizer/OrganizerBookingsPage";
import OrganizerEventEditorPage from "./organizer/OrganizerEventEditorPage";
import OrganizerTicketTypesPage from "./organizer/OrganizerTicketTypesPage";
import OrganizerEventBookingsPage from "./organizer/OrganizerEventBookingsPage";
import TicketsPage from "./pages/tickets/TicketsPage";
import EventDetailPage from "./pages/tickets/EventDetailPage";
import CheckoutPage from "./pages/tickets/CheckoutPage";
import BookingConfirmPage from "./pages/tickets/BookingConfirmPage";
import MyTicketsPage from "./pages/tickets/MyTicketsPage";
import QRViewerPage from "./pages/tickets/QRViewerPage";
import NotificationsPage from "./pages/NotificationsPage";
import FoodPage from "./pages/food/FoodPage";
import RestaurantPage from "./pages/food/RestaurantPage";
import CartPage from "./pages/food/CartPage";
import OrderConfirmPage from "./pages/food/OrderConfirmPage";
import OrderTrackingPage from "./pages/food/OrderTrackingPage";
import MyOrdersPage from "./pages/food/MyOrdersPage";
import MerchantDashboard from "./merchant/MerchantDashboard";
import MerchantOrdersPage from "./merchant/MerchantOrdersPage";
import MerchantOrderDetailPage from "./merchant/MerchantOrderDetailPage";
import MerchantMenuPage from "./merchant/MerchantMenuPage";
import MerchantRestaurantPage from "./merchant/MerchantRestaurantPage";
import RiderHomePage from "./pages/rider/RiderHomePage";
import RiderPoolPage from "./pages/rider/RiderPoolPage";
import RiderDeliveryPage from "./pages/rider/RiderDeliveryPage";
import RiderHistoryPage from "./pages/rider/RiderHistoryPage";
import AdminLiveOrdersPage from "./admin/AdminLiveOrdersPage";
import AdminRidersPage from "./admin/AdminRidersPage";
import AdminAssignmentsPage from "./admin/AdminAssignmentsPage";
import AdminPresentationPage from "./admin/AdminPresentationPage";

const ADMIN_ROLES = ["super_admin", "admin_manager", "admin_executive"];
const ORGANIZER_ROLES = ["event_organizer"];
const MERCHANT_ROLES = ["merchant"];
const RIDER_ROLES = ["delivery_rider"];

function LoadingScreen() {
  return (
    <div
      style={{
        minHeight: "100vh",
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        fontFamily: "'Plus Jakarta Sans', sans-serif",
      }}
    >
      <div style={{ textAlign: "center" }}>
        <img
          src="/icons/ByaheOfficialLogo.svg"
          alt="Loading"
          style={{ width: 48, height: 48, marginBottom: 12 }}
        />
        <div style={{ fontSize: 13, color: "#64748b", fontWeight: 600 }}>
          Loading...
        </div>
      </div>
    </div>
  );
}

function ProtectedRoute({ children }: { children: React.ReactNode }) {
  const { user, loading } = useAuth();
  if (loading) return <LoadingScreen />;
  if (!user) return <Navigate to="/login" replace />;
  return <>{children}</>;
}

function AdminRoute({ children }: { children: React.ReactNode }) {
  const { user, loading, activePersona } = useAuth();
  if (loading) return <LoadingScreen />;
  if (!user) return <Navigate to="/login" replace />;
  if (!user.roles.some((r) => ADMIN_ROLES.includes(r))) {
    return <Navigate to="/home" replace />;
  }
  if (!ADMIN_ROLES.includes(activePersona)) {
    return <Navigate to="/home" replace />;
  }
  return <>{children}</>;
}

function OrganizerRoute({ children }: { children: React.ReactNode }) {
  const { user, loading, activePersona } = useAuth();
  if (loading) return <LoadingScreen />;
  if (!user) return <Navigate to="/login" replace />;
  if (!user.roles.some((r) => ORGANIZER_ROLES.includes(r))) {
    return <Navigate to="/home" replace />;
  }
  if (!ORGANIZER_ROLES.includes(activePersona)) {
    return <Navigate to="/home" replace />;
  }
  return <>{children}</>;
}

function MerchantRoute({ children }: { children: React.ReactNode }) {
  const { user, loading, activePersona } = useAuth();
  if (loading) return <LoadingScreen />;
  if (!user) return <Navigate to="/login" replace />;
  if (!user.roles.some((r) => MERCHANT_ROLES.includes(r))) {
    return <Navigate to="/home" replace />;
  }
  if (!MERCHANT_ROLES.includes(activePersona)) {
    return <Navigate to="/home" replace />;
  }
  return <>{children}</>;
}

function RiderRoute({ children }: { children: React.ReactNode }) {
  const { user, loading, activePersona } = useAuth();
  if (loading) return <LoadingScreen />;
  if (!user) return <Navigate to="/login" replace />;
  if (!user.roles.some((r) => RIDER_ROLES.includes(r))) {
    return <Navigate to="/home" replace />;
  }
  if (!RIDER_ROLES.includes(activePersona)) {
    return <Navigate to="/home" replace />;
  }
  return <>{children}</>;
}

function PublicOnlyRoute({ children }: { children: React.ReactNode }) {
  const { user, loading } = useAuth();
  if (loading) return null;
  if (user) return <Navigate to="/home" replace />;
  return <>{children}</>;
}

const PROTECTED_ROUTES: Record<string, React.ReactNode> = {
  "/home": <HomePage />,
  "/services": <ServicesPage />,
  "/profile": <ProfilePage />,
  "/feed": <FeedPage />,
  "/qr": <QRPage />,
  "/coupons": <CouponsPage />,
  "/activity": <ActivityPage />,
  "/notifications": <NotificationsPage />,
  "/tickets": <TicketsPage />,
  "/tickets/my": <MyTicketsPage />,
  "/tickets/checkout": <CheckoutPage />,
  "/food": <FoodPage />,
  "/food/cart": <CartPage />,
  "/food/orders": <MyOrdersPage />,
};

const MERCHANT_ROUTES: Record<string, React.ReactNode> = {
  "/merchant": <MerchantDashboard />,
  "/merchant/orders": <MerchantOrdersPage />,
  "/merchant/menu": <MerchantMenuPage />,
  "/merchant/restaurant": <MerchantRestaurantPage />,
};

const RIDER_ROUTES: Record<string, React.ReactNode> = {
  "/rider": <RiderHomePage />,
  "/rider/pool": <RiderPoolPage />,
  "/rider/delivery": <RiderDeliveryPage />,
  "/rider/history": <RiderHistoryPage />,
};

const ADMIN_ROUTES: Record<string, React.ReactNode> = {
  "/admin": <AdminDashboard />,
  "/admin/applications": <AdminApplicationsPage />,
  "/admin/users": <AdminUsersPage />,
  "/admin/orgs": <AdminOrgsPage />,
  "/admin/audit": <AdminAuditPage />,
  "/admin/permissions": <AdminPermissionsPage />,
  "/admin/architecture": <ArchitectureExplorer />,
  "/admin/orders-live": <AdminLiveOrdersPage />,
  "/admin/riders": <AdminRidersPage />,
  "/admin/assignments": <AdminAssignmentsPage />,
  "/admin/presentation": <AdminPresentationPage />,
};

const ORGANIZER_ROUTES: Record<string, React.ReactNode> = {
  "/organizer": <OrganizerDashboard />,
  "/organizer/events": <OrganizerEventsPage />,
  "/organizer/scanner": <OrganizerScannerPage />,
  "/organizer/bookings": <OrganizerBookingsPage />,
};

function resolveOrganizerDynamic(path: string): React.ReactNode | null {
  // /organizer/events/new
  if (path === "/organizer/events/new") return <OrganizerEventEditorPage />;

  // /organizer/events/:id/edit
  const editMatch = path.match(/^\/organizer\/events\/([^/]+)\/edit$/);
  if (editMatch) return <OrganizerEventEditorPage />;

  // /organizer/events/:id/tickets
  const ticketsMatch = path.match(/^\/organizer\/events\/([^/]+)\/tickets$/);
  if (ticketsMatch) return <OrganizerTicketTypesPage />;

  // /organizer/events/:id/bookings
  const bookingsMatch = path.match(/^\/organizer\/events\/([^/]+)\/bookings$/);
  if (bookingsMatch) return <OrganizerEventBookingsPage />;

  return null;
}

function resolveTicketDynamic(path: string): React.ReactNode | null {
  // /tickets/event/:slug
  if (path.startsWith("/tickets/event/")) return <EventDetailPage />;

  // /tickets/booking/:id/confirm
  const confirmMatch = path.match(/^\/tickets\/booking\/([^/]+)\/confirm$/);
  if (confirmMatch) return <BookingConfirmPage />;

  // /tickets/booking/:id/qr
  const qrMatch = path.match(/^\/tickets\/booking\/([^/]+)\/qr$/);
  if (qrMatch) return <QRViewerPage />;

  return null;
}

function resolveFoodDynamic(path: string): React.ReactNode | null {
  // /food/restaurant/:slug
  if (path.startsWith("/food/restaurant/")) return <RestaurantPage />;

  // /food/order/:id/confirm
  const confirmMatch = path.match(/^\/food\/order\/([^/]+)\/confirm$/);
  if (confirmMatch) return <OrderConfirmPage />;

  // /food/order/:id
  const trackMatch = path.match(/^\/food\/order\/([^/]+)$/);
  if (trackMatch) return <OrderTrackingPage />;

  return null;
}

function resolveMerchantDynamic(path: string): React.ReactNode | null {
  // /merchant/orders/:id
  const orderMatch = path.match(/^\/merchant\/orders\/([^/]+)$/);
  if (orderMatch) return <MerchantOrderDetailPage />;
  return null;
}

function AppRoutes() {
  const { path } = useRouter();

  if (path === "/") return <SplashPage />;

  if (path === "/login") {
    return (
      <PublicOnlyRoute>
        <LoginPage />
      </PublicOnlyRoute>
    );
  }

  if (path === "/register") {
    return (
      <PublicOnlyRoute>
        <RegisterPage />
      </PublicOnlyRoute>
    );
  }

  if (path in ADMIN_ROUTES) {
    return (
      <AdminRoute>
        <AdminShell>{ADMIN_ROUTES[path]}</AdminShell>
      </AdminRoute>
    );
  }

  // Organizer exact routes
  if (path in ORGANIZER_ROUTES) {
    return (
      <OrganizerRoute>
        <AppShell>{ORGANIZER_ROUTES[path]}</AppShell>
      </OrganizerRoute>
    );
  }

  // Organizer dynamic routes — all are detail/editor pages, hide nav
  const orgDynamic = resolveOrganizerDynamic(path);
  if (orgDynamic) {
    return (
      <OrganizerRoute>
        <AppShell hideNav>{orgDynamic}</AppShell>
      </OrganizerRoute>
    );
  }

  // Customer ticket dynamic routes — all are flow/detail pages, hide nav
  const ticketDynamic = resolveTicketDynamic(path);
  if (ticketDynamic) {
    return (
      <ProtectedRoute>
        <AppShell hideNav>{ticketDynamic}</AppShell>
      </ProtectedRoute>
    );
  }

  // Customer food dynamic routes — all are flow/detail pages, hide nav
  const foodDynamic = resolveFoodDynamic(path);
  if (foodDynamic) {
    return (
      <ProtectedRoute>
        <AppShell hideNav>{foodDynamic}</AppShell>
      </ProtectedRoute>
    );
  }

  // Merchant exact routes
  if (path in MERCHANT_ROUTES) {
    return (
      <MerchantRoute>
        <AppShell>{MERCHANT_ROUTES[path]}</AppShell>
      </MerchantRoute>
    );
  }

  // Merchant dynamic routes — detail pages, hide nav
  const merchantDynamic = resolveMerchantDynamic(path);
  if (merchantDynamic) {
    return (
      <MerchantRoute>
        <AppShell hideNav>{merchantDynamic}</AppShell>
      </MerchantRoute>
    );
  }

  // Rider exact routes
  if (path in RIDER_ROUTES) {
    return (
      <RiderRoute>
        <AppShell>{RIDER_ROUTES[path]}</AppShell>
      </RiderRoute>
    );
  }

  if (path in PROTECTED_ROUTES) {
    const noNavPaths = ["/food/cart", "/tickets/checkout"];
    return (
      <ProtectedRoute>
        <AppShell hideNav={noNavPaths.includes(path)}>{PROTECTED_ROUTES[path]}</AppShell>
      </ProtectedRoute>
    );
  }

  return <Navigate to="/" replace />;
}

export default function App() {
  return (
    <Router>
      <AuthProvider>
        <AppRoutes />
      </AuthProvider>
    </Router>
  );
}
