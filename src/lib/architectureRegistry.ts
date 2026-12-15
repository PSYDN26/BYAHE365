// ─── Types ───────────────────────────────────────────────────────────────────

export type ModuleStatus = 'live' | 'beta' | 'planned';
export type LayerType = 'frontend' | 'edge_function' | 'database' | 'shared';

export interface ArchModule {
  id: string;
  name: string;
  description: string;
  color: string;
  bgColor: string;
  icon: string;
  status: ModuleStatus;
  position: { x: number; y: number };
  dependencies: string[];
  screens: string[];
  functions: string[];
  tables: string[];
}

export interface ArchScreen {
  id: string;
  name: string;
  path: string;
  file: string;
  module: string;
  personas: string[];
  description: string;
  apiCalls: string[];
  tables: string[];
  components: string[];
  entryPoints: string[];
  exitPoints: string[];
}

export interface ArchParam {
  name: string;
  type: string;
  required: boolean;
  description: string;
}

export interface ArchFunction {
  id: string;
  name: string;
  slug: string;
  file: string;
  module: string;
  methods: string[];
  auth: boolean;
  roles: string[];
  description: string;
  purpose: string;
  inputs: ArchParam[];
  outputs: ArchParam[];
  tables: string[];
  calledBy: string[];
  callsTo: string[];
  relatedScreens: string[];
}

export interface ArchColumn {
  name: string;
  type: string;
  nullable: boolean;
  default?: string;
  description: string;
}

export interface ArchFK {
  column: string;
  references: string;
  onDelete: string;
}

export interface ArchTable {
  id: string;
  name: string;
  module: string;
  description: string;
  columns: ArchColumn[];
  primaryKey: string;
  foreignKeys: ArchFK[];
  indexes: string[];
  rlsPolicies: string[];
  relatedFunctions: string[];
  relatedScreens: string[];
  migration: string;
}

export interface ArchPersona {
  id: string;
  label: string;
  icon: string;
  color: string;
  description: string;
  screens: string[];
  roles: string[];
  functions: string[];
  tables: string[];
  restrictions: string[];
}

export interface FlowStep {
  id: string;
  label: string;
  layer: 'user' | 'frontend' | 'gateway' | 'edge_fn' | 'database' | 'external';
  file?: string;
  description: string;
  detail?: string;
}

export interface ArchFlow {
  id: string;
  name: string;
  description: string;
  steps: FlowStep[];
}

export interface TraceScenario {
  id: string;
  name: string;
  description: string;
  module: string;
  steps: FlowStep[];
}

// ─── Modules ──────────────────────────────────────────────────────────────────

export const MODULES: ArchModule[] = [
  {
    id: 'core_identity',
    name: 'Core Identity',
    description: 'Authentication, users, profiles, KYC, roles, partner applications, and session management.',
    color: '#0F5C4D', bgColor: '#f0fdf4', icon: 'fa-shield-halved',
    status: 'live', position: { x: 520, y: 340 },
    dependencies: [],
    screens: ['splash', 'login', 'register', 'profile', 'qr'],
    functions: ['auth-register','auth-login','auth-logout','auth-me','auth-refresh','kyc-submit','kyc-upload','partner-apply','user-sync','assign-role'],
    tables: ['users','profiles','roles','user_roles','organizations','organization_members','partner_applications','user_sessions'],
  },
  {
    id: 'psgc',
    name: 'PSGC / Geography',
    description: 'Philippine Standard Geographic Code reference tables. Shared across all sub-apps for structured address resolution.',
    color: '#0284c7', bgColor: '#f0f9ff', icon: 'fa-map-location-dot',
    status: 'live', position: { x: 520, y: 530 },
    dependencies: [],
    screens: [],
    functions: ['psgc'],
    tables: ['regions','provinces','cities','barangays'],
  },
  {
    id: 'food',
    name: 'Food Ordering',
    description: 'Restaurant discovery, menus, cart, order placement, real-time tracking, and merchant management.',
    color: '#ea580c', bgColor: '#fff7ed', icon: 'fa-utensils',
    status: 'live', position: { x: 200, y: 320 },
    dependencies: ['core_identity', 'psgc'],
    screens: ['food','restaurant_detail','cart','order_confirm','order_tracking','my_orders','merchant_dashboard','merchant_orders','merchant_menu','merchant_restaurant'],
    functions: ['restaurant-list','restaurant-detail','order-create','order-detail','order-list','order-cancel','merchant-setup','merchant-restaurant','merchant-orders','merchant-order-status','menu-category-save','menu-item-save','menu-item-toggle'],
    tables: ['restaurants','menu_categories','menu_items','orders','order_items'],
  },
  {
    id: 'tickets',
    name: 'Events & Tickets',
    description: 'Event creation, ticket types, booking, QR code generation, and event organizer management.',
    color: '#7c3aed', bgColor: '#f5f3ff', icon: 'fa-ticket',
    status: 'live', position: { x: 840, y: 320 },
    dependencies: ['core_identity', 'psgc'],
    screens: ['tickets','event_detail','checkout','booking_confirm','my_tickets','qr_viewer','organizer_dashboard','organizer_events','organizer_scanner','organizer_bookings'],
    functions: ['event-list','event-detail','booking-create','booking-list','booking-qr','organizer-events','organizer-event-save','organizer-ticket-types','organizer-bookings'],
    tables: ['events','ticket_types','bookings'],
  },
  {
    id: 'tnvs',
    name: 'TNVS / Ride-Hailing',
    description: 'Transportation Network Vehicle Service — ride booking, driver management, and trip tracking.',
    color: '#2563eb', bgColor: '#eff6ff', icon: 'fa-car',
    status: 'planned', position: { x: 920, y: 490 },
    dependencies: ['core_identity', 'psgc'],
    screens: [], functions: [], tables: [],
  },
  {
    id: 'vehicle_rental',
    name: 'Vehicle Rental',
    description: 'Short and long-term vehicle rentals, availability management, and booking flows.',
    color: '#d97706', bgColor: '#fffbeb', icon: 'fa-car-side',
    status: 'planned', position: { x: 1050, y: 330 },
    dependencies: ['core_identity', 'psgc'],
    screens: [], functions: [], tables: [],
  },
  {
    id: 'tours',
    name: 'Tours & Activities',
    description: 'Tour packages, activity booking, and tour operator management.',
    color: '#16a34a', bgColor: '#f0fdf4', icon: 'fa-mountain-sun',
    status: 'planned', position: { x: 300, y: 530 },
    dependencies: ['core_identity', 'psgc'],
    screens: [], functions: [], tables: [],
  },
  {
    id: 'marketplace',
    name: 'Marketplace & Errands',
    description: 'Errand running, general delivery, parcel forwarding, and activity marketplace.',
    color: '#db2777', bgColor: '#fdf2f8', icon: 'fa-store',
    status: 'planned', position: { x: 150, y: 500 },
    dependencies: ['core_identity', 'psgc'],
    screens: [], functions: [], tables: [],
  },
  {
    id: 'lgu',
    name: 'LGU Dashboard',
    description: 'Local government unit analytics, partner oversight, and regional reporting.',
    color: '#0f766e', bgColor: '#f0fdfa', icon: 'fa-landmark',
    status: 'planned', position: { x: 920, y: 170 },
    dependencies: ['core_identity'],
    screens: [], functions: [], tables: [],
  },
  {
    id: 'admin',
    name: 'Admin Panel',
    description: 'Superadmin and admin interfaces for managing applications, users, organizations, audit logs, and permissions.',
    color: '#4f46e5', bgColor: '#eef2ff', icon: 'fa-shield',
    status: 'live', position: { x: 620, y: 140 },
    dependencies: ['core_identity'],
    screens: ['admin_dashboard','admin_applications','admin_users','admin_orgs','admin_audit','admin_permissions','architecture_explorer'],
    functions: ['admin-stats','admin-users','admin-applications','admin-review-application','admin-kyc-review','admin-organizations','admin-organization-detail','admin-org-members','admin-audit-log','admin-permissions'],
    tables: ['audit_log','permissions','role_permissions','user_permissions'],
  },
];

// ─── Screens ─────────────────────────────────────────────────────────────────

export const SCREENS: ArchScreen[] = [
  { id: 'login', name: 'Login', path: '/login', file: 'src/pages/LoginPage.tsx', module: 'core_identity', personas: ['all'], description: 'Email/password authentication entry point.', apiCalls: ['auth-login'], tables: [], components: [], entryPoints: ['/'], exitPoints: ['/home','/admin'] },
  { id: 'register', name: 'Register', path: '/register', file: 'src/pages/RegisterPage.tsx', module: 'core_identity', personas: ['all'], description: 'New account creation.', apiCalls: ['auth-register'], tables: [], components: [], entryPoints: ['/login'], exitPoints: ['/home'] },
  { id: 'profile', name: 'Profile', path: '/profile', file: 'src/pages/ProfilePage.tsx', module: 'core_identity', personas: ['customer','merchant','organizer'], description: 'User profile, KYC submission, partner applications, and persona switching.', apiCalls: ['auth-me','kyc-submit','kyc-upload','partner-apply'], tables: ['profiles','partner_applications'], components: ['AddressSelector'], entryPoints: ['/home'], exitPoints: ['/home'] },
  { id: 'food', name: 'Food Discovery', path: '/food', file: 'src/pages/food/FoodPage.tsx', module: 'food', personas: ['customer'], description: 'Browse and search restaurants.', apiCalls: ['restaurant-list'], tables: ['restaurants'], components: [], entryPoints: ['/home','/services'], exitPoints: ['/food/restaurant/:slug'] },
  { id: 'restaurant_detail', name: 'Restaurant', path: '/food/restaurant/:slug', file: 'src/pages/food/RestaurantPage.tsx', module: 'food', personas: ['customer'], description: 'Restaurant menu with add-to-cart.', apiCalls: ['restaurant-detail'], tables: ['restaurants','menu_categories','menu_items'], components: [], entryPoints: ['/food'], exitPoints: ['/food/cart'] },
  { id: 'cart', name: 'Cart & Checkout', path: '/food/cart', file: 'src/pages/food/CartPage.tsx', module: 'food', personas: ['customer'], description: 'Review cart, set delivery address (PSGC+coords), and place order.', apiCalls: ['order-create'], tables: ['orders','order_items'], components: ['AddressSelector'], entryPoints: ['/food/restaurant/:slug'], exitPoints: ['/food/order/:id/confirm'] },
  { id: 'order_tracking', name: 'Order Tracking', path: '/food/order/:id', file: 'src/pages/food/OrderTrackingPage.tsx', module: 'food', personas: ['customer'], description: 'Real-time order status with polling.', apiCalls: ['order-detail','order-cancel'], tables: ['orders'], components: [], entryPoints: ['/food/orders','/food/order/:id/confirm'], exitPoints: [] },
  { id: 'my_orders', name: 'My Orders', path: '/food/orders', file: 'src/pages/food/MyOrdersPage.tsx', module: 'food', personas: ['customer'], description: 'Customer order history.', apiCalls: ['order-list'], tables: ['orders'], components: [], entryPoints: ['/home'], exitPoints: ['/food/order/:id'] },
  { id: 'merchant_dashboard', name: 'Merchant Dashboard', path: '/merchant', file: 'src/merchant/MerchantDashboard.tsx', module: 'food', personas: ['merchant'], description: 'Merchant overview with active orders and restaurant status.', apiCalls: ['merchant-restaurant','merchant-orders'], tables: ['restaurants','orders'], components: [], entryPoints: [], exitPoints: ['/merchant/orders','/merchant/menu','/merchant/restaurant'] },
  { id: 'merchant_restaurant', name: 'Restaurant Settings', path: '/merchant/restaurant', file: 'src/merchant/MerchantRestaurantPage.tsx', module: 'food', personas: ['merchant'], description: 'Set up restaurant details including PSGC address + GPS pin.', apiCalls: ['merchant-setup'], tables: ['restaurants'], components: ['AddressSelector'], entryPoints: ['/merchant'], exitPoints: ['/merchant'] },
  { id: 'tickets', name: 'Events Discovery', path: '/tickets', file: 'src/pages/tickets/TicketsPage.tsx', module: 'tickets', personas: ['customer'], description: 'Browse published events.', apiCalls: ['event-list'], tables: ['events'], components: [], entryPoints: ['/home','/services'], exitPoints: ['/tickets/event/:slug'] },
  { id: 'event_detail', name: 'Event Detail', path: '/tickets/event/:slug', file: 'src/pages/tickets/EventDetailPage.tsx', module: 'tickets', personas: ['customer'], description: 'Event info and ticket type selection.', apiCalls: ['event-detail'], tables: ['events','ticket_types'], components: [], entryPoints: ['/tickets'], exitPoints: ['/tickets/checkout'] },
  { id: 'organizer_dashboard', name: 'Organizer Dashboard', path: '/organizer', file: 'src/organizer/OrganizerDashboard.tsx', module: 'tickets', personas: ['event_organizer'], description: 'Event organizer overview.', apiCalls: ['organizer-events'], tables: ['events','bookings'], components: [], entryPoints: [], exitPoints: ['/organizer/events'] },
  { id: 'admin_dashboard', name: 'Admin Dashboard', path: '/admin', file: 'src/admin/AdminDashboard.tsx', module: 'admin', personas: ['super_admin','admin_manager','admin_executive'], description: 'Stats overview and recent applications.', apiCalls: ['admin-stats','admin-applications'], tables: [], components: [], entryPoints: [], exitPoints: ['/admin/applications','/admin/users'] },
  { id: 'architecture_explorer', name: 'Architecture Explorer', path: '/admin/architecture', file: 'src/admin/ArchitectureExplorer.tsx', module: 'admin', personas: ['super_admin'], description: 'Interactive visual map of the entire Byahe365 ecosystem.', apiCalls: [], tables: [], components: [], entryPoints: ['/admin'], exitPoints: [] },
];

// ─── Edge Functions ───────────────────────────────────────────────────────────

export const FUNCTIONS: ArchFunction[] = [
  {
    id: 'auth-register', name: 'Register', slug: 'auth-register', file: 'supabase/functions/auth-register/index.ts', module: 'core_identity',
    methods: ['POST'], auth: false, roles: [],
    description: 'Creates a new user account with hashed password and assigns customer role.',
    purpose: 'New user registration',
    inputs: [
      { name: 'email', type: 'string', required: true, description: 'User email address' },
      { name: 'password', type: 'string', required: true, description: 'Plain-text password (hashed server-side)' },
      { name: 'display_name', type: 'string', required: false, description: 'Display name' },
    ],
    outputs: [{ name: 'token', type: 'string', required: true, description: 'JWT access token' }, { name: 'user', type: 'ByaheUser', required: true, description: 'User object' }],
    tables: ['users','profiles','user_roles'],
    calledBy: ['RegisterPage'],
    callsTo: [],
    relatedScreens: ['register'],
  },
  {
    id: 'auth-login', name: 'Login', slug: 'auth-login', file: 'supabase/functions/auth-login/index.ts', module: 'core_identity',
    methods: ['POST'], auth: false, roles: [],
    description: 'Verifies credentials, creates a session, and returns a signed JWT.',
    purpose: 'User authentication',
    inputs: [
      { name: 'email', type: 'string', required: true, description: 'Email address' },
      { name: 'password', type: 'string', required: true, description: 'Plain-text password' },
    ],
    outputs: [{ name: 'token', type: 'string', required: true, description: 'Signed JWT' }, { name: 'user', type: 'ByaheUser', required: true, description: 'User with roles' }],
    tables: ['users','profiles','user_roles','user_sessions'],
    calledBy: ['LoginPage'],
    callsTo: [],
    relatedScreens: ['login'],
  },
  {
    id: 'auth-logout', name: 'Logout', slug: 'auth-logout', file: 'supabase/functions/auth-logout/index.ts', module: 'core_identity',
    methods: ['POST'], auth: true, roles: ['any'],
    description: 'Revokes the active session token.',
    purpose: 'Session revocation',
    inputs: [], outputs: [{ name: 'success', type: 'boolean', required: true, description: 'Logout confirmation' }],
    tables: ['user_sessions'],
    calledBy: ['AuthContext','AdminShell'],
    callsTo: [],
    relatedScreens: ['login'],
  },
  {
    id: 'auth-me', name: 'Get Me', slug: 'auth-me', file: 'supabase/functions/auth-me/index.ts', module: 'core_identity',
    methods: ['GET'], auth: true, roles: ['any'],
    description: 'Returns the authenticated user\'s profile, roles, and KYC status.',
    purpose: 'Session hydration on app load',
    inputs: [],
    outputs: [{ name: 'user', type: 'ByaheUser', required: true, description: 'Full user object with roles' }],
    tables: ['users','profiles','user_roles'],
    calledBy: ['AuthContext'],
    callsTo: [],
    relatedScreens: ['all'],
  },
  {
    id: 'kyc-submit', name: 'Submit KYC', slug: 'kyc-submit', file: 'supabase/functions/kyc-submit/index.ts', module: 'core_identity',
    methods: ['POST'], auth: true, roles: ['customer'],
    description: 'Submits KYC data including address (with optional PSGC codes) and ID image path.',
    purpose: 'Identity verification submission',
    inputs: [
      { name: 'full_name', type: 'string', required: true, description: 'Legal full name' },
      { name: 'birthdate', type: 'string', required: true, description: 'ISO date string' },
      { name: 'id_type', type: 'string', required: true, description: 'Government ID type' },
      { name: 'id_number', type: 'string', required: true, description: 'ID number' },
      { name: 'address', type: 'string', required: true, description: 'Street / house address' },
      { name: 'municipality', type: 'string', required: false, description: 'City/municipality name (legacy)' },
      { name: 'region_psgc', type: 'string', required: false, description: 'PSGC region code' },
      { name: 'city_psgc', type: 'string', required: false, description: 'PSGC city code' },
      { name: 'barangay_psgc', type: 'string', required: false, description: 'PSGC barangay code' },
      { name: 'id_image_path', type: 'string', required: false, description: 'Storage path of uploaded ID' },
    ],
    outputs: [{ name: 'kyc_status', type: '"pending"', required: true, description: 'Always "pending" after submission' }],
    tables: ['profiles'],
    calledBy: ['ProfilePage'],
    callsTo: [],
    relatedScreens: ['profile'],
  },
  {
    id: 'partner-apply', name: 'Partner Apply', slug: 'partner-apply', file: 'supabase/functions/partner-apply/index.ts', module: 'core_identity',
    methods: ['GET','POST'], auth: true, roles: ['customer'],
    description: 'GET: lists user\'s applications. POST: submits a new partner role application with PSGC-validated address.',
    purpose: 'Partner role application',
    inputs: [
      { name: 'role_name', type: 'string', required: true, description: 'Desired role (merchant, errand_runner, etc.)' },
      { name: 'form_data', type: 'Record<string,string>', required: true, description: 'Role-specific fields including PSGC codes' },
    ],
    outputs: [{ name: 'application', type: 'PartnerApplication', required: true, description: 'Submitted application' }],
    tables: ['partner_applications'],
    calledBy: ['ProfilePage'],
    callsTo: [],
    relatedScreens: ['profile'],
  },
  {
    id: 'psgc', name: 'PSGC Lookup', slug: 'psgc', file: 'supabase/functions/psgc/index.ts', module: 'psgc',
    methods: ['GET'], auth: false, roles: [],
    description: 'Cascading address lookup API: regions → provinces → cities → barangays. Includes search and address-detail resolution.',
    purpose: 'Philippine geographic reference data',
    inputs: [
      { name: 'region_id', type: 'uuid', required: false, description: 'Filter provinces by region' },
      { name: 'province_id', type: 'uuid', required: false, description: 'Filter cities by province' },
      { name: 'city_id', type: 'uuid', required: false, description: 'Filter barangays by city' },
      { name: 'q', type: 'string', required: false, description: 'Search keyword' },
      { name: 'psgc_code', type: 'string', required: false, description: 'Resolve full hierarchy from code' },
    ],
    outputs: [{ name: 'data', type: 'Region[]|Province[]|City[]|Barangay[]', required: true, description: 'Geographic records with lat/lng' }],
    tables: ['regions','provinces','cities','barangays'],
    calledBy: ['AddressSelector','addressApi'],
    callsTo: [],
    relatedScreens: ['profile','cart','merchant_restaurant','organizer_event_editor'],
  },
  {
    id: 'restaurant-list', name: 'Restaurant List', slug: 'restaurant-list', file: 'supabase/food-backend/functions/restaurant-list/index.ts', module: 'food',
    methods: ['GET'], auth: false, roles: [],
    description: 'Paginated list of active restaurants. Filterable by city_psgc and category. Computes is_open from PH timezone.',
    purpose: 'Restaurant discovery',
    inputs: [
      { name: 'q', type: 'string', required: false, description: 'Search term' },
      { name: 'category', type: 'string', required: false, description: 'Food category filter' },
      { name: 'city_psgc', type: 'string', required: false, description: 'PSGC city code filter' },
      { name: 'page', type: 'number', required: false, description: 'Page number (default 1)' },
    ],
    outputs: [{ name: 'restaurants', type: 'Restaurant[]', required: true, description: 'Paginated list with is_open' }, { name: 'total', type: 'number', required: true, description: 'Total count' }],
    tables: ['restaurants'],
    calledBy: ['FoodPage'],
    callsTo: [],
    relatedScreens: ['food'],
  },
  {
    id: 'restaurant-detail', name: 'Restaurant Detail', slug: 'restaurant-detail', file: 'supabase/food-backend/functions/restaurant-detail/index.ts', module: 'food',
    methods: ['GET'], auth: false, roles: [],
    description: 'Full restaurant record with nested menu categories and items. Computes is_open.',
    purpose: 'Restaurant menu display',
    inputs: [{ name: 'slug', type: 'string', required: true, description: 'Restaurant slug' }],
    outputs: [{ name: 'restaurant', type: 'Restaurant', required: true, description: 'Full restaurant with menu' }],
    tables: ['restaurants','menu_categories','menu_items'],
    calledBy: ['RestaurantPage'],
    callsTo: [],
    relatedScreens: ['restaurant_detail'],
  },
  {
    id: 'order-create', name: 'Create Order', slug: 'order-create', file: 'supabase/food-backend/functions/order-create/index.ts', module: 'food',
    methods: ['POST'], auth: true, roles: ['customer'],
    description: 'Validates items, calculates total, stores order with PSGC delivery address + GPS coordinates.',
    purpose: 'Order placement',
    inputs: [
      { name: 'restaurant_id', type: 'uuid', required: true, description: 'Target restaurant' },
      { name: 'items', type: 'CartItem[]', required: true, description: 'Array of menu_item_id + quantity' },
      { name: 'delivery_address', type: 'object', required: true, description: '{ street, barangay_psgc, city_psgc, province_psgc, region_psgc, latitude, longitude, notes? }' },
      { name: 'special_instructions', type: 'string', required: false, description: 'Optional notes to restaurant' },
    ],
    outputs: [{ name: 'order', type: 'Order', required: true, description: 'Created order with restaurant details' }],
    tables: ['restaurants','menu_items','orders','order_items'],
    calledBy: ['CartPage'],
    callsTo: [],
    relatedScreens: ['cart','order_confirm'],
  },
  {
    id: 'merchant-setup', name: 'Merchant Setup', slug: 'merchant-setup', file: 'supabase/food-backend/functions/merchant-setup/index.ts', module: 'food',
    methods: ['POST'], auth: true, roles: ['merchant'],
    description: 'Creates or updates merchant restaurant record with PSGC address + GPS pin coordinates.',
    purpose: 'Restaurant setup/update',
    inputs: [
      { name: 'name', type: 'string', required: true, description: 'Restaurant name' },
      { name: 'category', type: 'string', required: true, description: 'Food category' },
      { name: 'region_psgc', type: 'string', required: true, description: 'PSGC region code' },
      { name: 'city_psgc', type: 'string', required: true, description: 'PSGC city code' },
      { name: 'barangay_psgc', type: 'string', required: true, description: 'PSGC barangay code' },
      { name: 'street_address', type: 'string', required: true, description: 'Street / house number' },
      { name: 'latitude', type: 'number', required: true, description: 'GPS latitude' },
      { name: 'longitude', type: 'number', required: true, description: 'GPS longitude' },
    ],
    outputs: [{ name: 'restaurant', type: 'Restaurant', required: true, description: 'Saved restaurant record' }],
    tables: ['restaurants'],
    calledBy: ['MerchantRestaurantPage'],
    callsTo: [],
    relatedScreens: ['merchant_restaurant'],
  },
  {
    id: 'admin-stats', name: 'Admin Stats', slug: 'admin-stats', file: 'supabase/functions/admin-stats/index.ts', module: 'admin',
    methods: ['GET'], auth: true, roles: ['super_admin','admin_manager','admin_executive'],
    description: 'Platform-wide statistics: total users, pending applications, active partners, weekly activity.',
    purpose: 'Dashboard metrics',
    inputs: [],
    outputs: [{ name: 'total_users', type: 'number', required: true, description: '' }, { name: 'pending_applications', type: 'number', required: true, description: '' }, { name: 'active_partners', type: 'number', required: true, description: '' }],
    tables: ['users','partner_applications','user_roles'],
    calledBy: ['AdminDashboard'],
    callsTo: [],
    relatedScreens: ['admin_dashboard'],
  },
];

// ─── Tables ───────────────────────────────────────────────────────────────────

export const TABLES: ArchTable[] = [
  {
    id: 'users', name: 'users', module: 'core_identity', description: 'Core user identity records. Stores credentials and base account info.',
    columns: [
      { name: 'id', type: 'uuid', nullable: false, default: 'gen_random_uuid()', description: 'Primary key' },
      { name: 'byahe_id', type: 'text', nullable: false, description: 'Human-readable unique ID (BYAHE-000001)' },
      { name: 'email', type: 'text', nullable: false, description: 'Unique email address' },
      { name: 'password_hash', type: 'text', nullable: false, description: 'bcrypt hashed password' },
      { name: 'phone', type: 'text', nullable: true, description: 'Optional phone number' },
      { name: 'status', type: 'text', nullable: false, default: "'active'", description: 'active | suspended' },
      { name: 'created_at', type: 'timestamptz', nullable: false, default: 'now()', description: '' },
      { name: 'updated_at', type: 'timestamptz', nullable: false, default: 'now()', description: '' },
    ],
    primaryKey: 'id',
    foreignKeys: [],
    indexes: ['idx_users_email','idx_users_byahe_id'],
    rlsPolicies: ['select_own_user (authenticated)','update_own_user (authenticated)'],
    relatedFunctions: ['auth-register','auth-login','auth-me','admin-users'],
    relatedScreens: ['login','register','profile'],
    migration: '20260623045542_create_core_identity_schema.sql',
  },
  {
    id: 'profiles', name: 'profiles', module: 'core_identity', description: 'Extended user profile including display name, KYC data, and avatar.',
    columns: [
      { name: 'id', type: 'uuid', nullable: false, default: 'gen_random_uuid()', description: '' },
      { name: 'user_id', type: 'uuid', nullable: false, description: 'FK → users.id' },
      { name: 'display_name', type: 'text', nullable: false, default: "''", description: '' },
      { name: 'avatar_url', type: 'text', nullable: true, description: '' },
      { name: 'kyc_status', type: 'text', nullable: false, default: "'none'", description: 'none | pending | verified | rejected' },
      { name: 'kyc_data', type: 'jsonb', nullable: true, description: 'KYC form fields including PSGC address codes' },
      { name: 'kyc_submitted_at', type: 'timestamptz', nullable: true, description: '' },
      { name: 'kyc_reviewed_at', type: 'timestamptz', nullable: true, description: '' },
      { name: 'reviewer_note', type: 'text', nullable: true, description: '' },
    ],
    primaryKey: 'id',
    foreignKeys: [{ column: 'user_id', references: 'users.id', onDelete: 'CASCADE' }],
    indexes: ['idx_profiles_user_id'],
    rlsPolicies: ['select_own_profile (authenticated)','insert_own_profile (authenticated)','update_own_profile (authenticated)','delete_own_profile (authenticated)'],
    relatedFunctions: ['auth-me','kyc-submit','admin-kyc-review'],
    relatedScreens: ['profile'],
    migration: '20260623045542_create_core_identity_schema.sql',
  },
  {
    id: 'restaurants', name: 'restaurants', module: 'food', description: 'Restaurant records with PSGC-backed address + GPS coordinates for geofencing.',
    columns: [
      { name: 'id', type: 'uuid', nullable: false, default: 'gen_random_uuid()', description: '' },
      { name: 'owner_byahe_id', type: 'text', nullable: false, description: 'Merchant\'s Byahe ID' },
      { name: 'slug', type: 'text', nullable: false, description: 'URL slug (unique)' },
      { name: 'name', type: 'text', nullable: false, description: '' },
      { name: 'category', type: 'text', nullable: false, description: 'Food category' },
      { name: 'region_psgc', type: 'text', nullable: false, description: 'PSGC region code' },
      { name: 'province_psgc', type: 'text', nullable: false, description: 'PSGC province code' },
      { name: 'city_psgc', type: 'text', nullable: false, description: 'PSGC city/municipality code' },
      { name: 'barangay_psgc', type: 'text', nullable: false, description: 'PSGC barangay code' },
      { name: 'street_address', type: 'text', nullable: false, description: 'House/unit/street' },
      { name: 'latitude', type: 'numeric(10,7)', nullable: false, default: '0', description: 'GPS latitude for geofencing' },
      { name: 'longitude', type: 'numeric(10,7)', nullable: false, default: '0', description: 'GPS longitude for geofencing' },
      { name: 'operating_hours', type: 'jsonb', nullable: false, description: 'Per-day open/close times' },
      { name: 'status', type: 'text', nullable: false, default: "'inactive'", description: 'active | inactive | suspended' },
    ],
    primaryKey: 'id',
    foreignKeys: [],
    indexes: ['idx_restaurants_city_psgc','idx_restaurants_barangay_psgc','idx_restaurants_lat_lng'],
    rlsPolicies: ['service_restaurants (service_role ALL)'],
    relatedFunctions: ['restaurant-list','restaurant-detail','merchant-setup','merchant-restaurant','order-create'],
    relatedScreens: ['food','restaurant_detail','merchant_restaurant'],
    migration: 'supabase/food-backend/migration.sql',
  },
  {
    id: 'orders', name: 'orders', module: 'food', description: 'Food orders with PSGC delivery address + GPS drop pin for geofencing and rider dispatch.',
    columns: [
      { name: 'id', type: 'uuid', nullable: false, description: '' },
      { name: 'customer_byahe_id', type: 'text', nullable: false, description: 'Customer Byahe ID' },
      { name: 'restaurant_id', type: 'uuid', nullable: false, description: 'FK → restaurants.id' },
      { name: 'status', type: 'text', nullable: false, description: 'pending|accepted|preparing|ready|assigned|on_the_way|delivered|cancelled' },
      { name: 'delivery_address', type: 'jsonb', nullable: false, description: '{ street, barangay_psgc, city_psgc, province_psgc, region_psgc, latitude, longitude, notes? }' },
      { name: 'subtotal', type: 'numeric(10,2)', nullable: false, description: '' },
      { name: 'delivery_fee', type: 'numeric(10,2)', nullable: false, default: '49', description: '' },
      { name: 'total', type: 'numeric(10,2)', nullable: false, description: '' },
    ],
    primaryKey: 'id',
    foreignKeys: [{ column: 'restaurant_id', references: 'restaurants.id', onDelete: 'RESTRICT' }],
    indexes: ['idx_orders_customer','idx_orders_restaurant','idx_orders_delivery_barangay','idx_orders_delivery_city'],
    rlsPolicies: ['service_orders (service_role ALL)'],
    relatedFunctions: ['order-create','order-detail','order-list','order-cancel','merchant-orders','merchant-order-status'],
    relatedScreens: ['cart','order_tracking','my_orders','merchant_orders'],
    migration: 'supabase/food-backend/migration.sql',
  },
  {
    id: 'regions', name: 'regions', module: 'psgc', description: 'Philippine administrative regions. Root of the 4-level PSGC hierarchy.',
    columns: [
      { name: 'id', type: 'uuid', nullable: false, description: '' },
      { name: 'psgc_code', type: 'text', nullable: false, description: 'Official PSGC code (unique)' },
      { name: 'name', type: 'text', nullable: false, description: 'Region name' },
    ],
    primaryKey: 'id',
    foreignKeys: [],
    indexes: ['idx_regions_psgc_code'],
    rlsPolicies: ['psgc_regions_select (anon, authenticated SELECT)'],
    relatedFunctions: ['psgc'],
    relatedScreens: ['profile','cart','merchant_restaurant'],
    migration: '20260626101142_20260626_create_psgc_reference_tables.sql',
  },
  {
    id: 'barangays', name: 'barangays', module: 'psgc', description: 'All Philippine barangays with GPS coordinates and postal code. Powers geofencing.',
    columns: [
      { name: 'id', type: 'uuid', nullable: false, description: '' },
      { name: 'city_id', type: 'uuid', nullable: false, description: 'FK → cities.id' },
      { name: 'psgc_code', type: 'text', nullable: false, description: 'Official PSGC code (unique)' },
      { name: 'name', type: 'text', nullable: false, description: 'Barangay name' },
      { name: 'postcode', type: 'text', nullable: true, description: 'Postal code' },
      { name: 'latitude', type: 'numeric(10,7)', nullable: false, default: '0', description: 'Centroid latitude' },
      { name: 'longitude', type: 'numeric(10,7)', nullable: false, default: '0', description: 'Centroid longitude' },
    ],
    primaryKey: 'id',
    foreignKeys: [{ column: 'city_id', references: 'cities.id', onDelete: 'CASCADE' }],
    indexes: ['idx_barangays_city_id','idx_barangays_psgc_code','idx_barangays_lat_lng'],
    rlsPolicies: ['psgc_barangays_select (anon, authenticated SELECT)'],
    relatedFunctions: ['psgc'],
    relatedScreens: ['profile','cart','merchant_restaurant'],
    migration: '20260626101142_20260626_create_psgc_reference_tables.sql',
  },
];

// ─── Personas ─────────────────────────────────────────────────────────────────

export const PERSONAS: ArchPersona[] = [
  {
    id: 'customer', label: 'Customer', icon: 'fa-user', color: '#0F5C4D',
    description: 'End-user who orders food, buys event tickets, books services, and manages their profile.',
    screens: ['login','register','profile','food','restaurant_detail','cart','order_tracking','my_orders','tickets','event_detail'],
    roles: ['customer'],
    functions: ['auth-login','auth-register','kyc-submit','partner-apply','restaurant-list','restaurant-detail','order-create','order-detail','order-list','order-cancel','psgc'],
    tables: ['users','profiles','orders','restaurants','menu_items','events','ticket_types','bookings'],
    restrictions: ['Cannot access /admin routes', 'Cannot access /merchant routes without merchant role', 'Cannot view other users\' data'],
  },
  {
    id: 'merchant', label: 'Merchant', icon: 'fa-store', color: '#ea580c',
    description: 'Manages a restaurant: sets up location (PSGC + GPS), manages menu, and processes orders.',
    screens: ['merchant_dashboard','merchant_restaurant','merchant_orders','merchant_menu'],
    roles: ['merchant'],
    functions: ['merchant-setup','merchant-restaurant','merchant-orders','merchant-order-status','menu-category-save','menu-item-save','menu-item-toggle'],
    tables: ['restaurants','menu_categories','menu_items','orders','order_items'],
    restrictions: ['Can only access own restaurant data', 'Cannot access admin panel', 'Cannot view other merchants\' orders'],
  },
  {
    id: 'event_organizer', label: 'Event Organizer', icon: 'fa-calendar-star', color: '#7c3aed',
    description: 'Creates and manages events, ticket types, and scans QR codes for attendance.',
    screens: ['organizer_dashboard','organizer_events'],
    roles: ['event_organizer'],
    functions: ['organizer-events','organizer-event-save','organizer-ticket-types','organizer-bookings'],
    tables: ['events','ticket_types','bookings'],
    restrictions: ['Can only manage own events', 'Cannot access admin panel'],
  },
  {
    id: 'super_admin', label: 'Super Admin', icon: 'fa-shield-halved', color: '#4f46e5',
    description: 'Full platform access. Reviews KYC, approves applications, manages organizations, and views Architecture Explorer.',
    screens: ['admin_dashboard','admin_applications','admin_users','admin_orgs','admin_audit','admin_permissions','architecture_explorer'],
    roles: ['super_admin'],
    functions: ['admin-stats','admin-users','admin-applications','admin-review-application','admin-kyc-review','admin-organizations','admin-permissions','admin-audit-log'],
    tables: ['users','profiles','partner_applications','organizations','audit_log','permissions'],
    restrictions: ['No restrictions — full read/write access via service_role edge functions'],
  },
  {
    id: 'admin_manager', label: 'Admin Manager', icon: 'fa-user-shield', color: '#0f766e',
    description: 'Reviews partner applications, manages users, and views audit logs.',
    screens: ['admin_dashboard','admin_applications','admin_users','admin_audit'],
    roles: ['admin_manager'],
    functions: ['admin-stats','admin-users','admin-applications','admin-review-application','admin-kyc-review','admin-audit-log'],
    tables: ['users','profiles','partner_applications','audit_log'],
    restrictions: ['Cannot access Architecture Explorer', 'Cannot manage system permissions'],
  },
];

// ─── Flows ────────────────────────────────────────────────────────────────────

export const FLOWS: ArchFlow[] = [
  {
    id: 'app_flow', name: 'Application Flow', description: 'End-to-end journey from opening the app to completing an action.',
    steps: [
      { id: 's1', label: 'User Opens App', layer: 'user', description: 'Browser or PWA launch' },
      { id: 's2', label: 'SplashPage', layer: 'frontend', file: 'src/pages/SplashPage.tsx', description: 'Checks auth state, redirects to login or home' },
      { id: 's3', label: 'LoginPage', layer: 'frontend', file: 'src/pages/LoginPage.tsx', description: 'Credentials entry' },
      { id: 's4', label: 'auth-login', layer: 'edge_fn', file: 'supabase/functions/auth-login/index.ts', description: 'Validates credentials, creates session, returns JWT' },
      { id: 's5', label: 'user_sessions table', layer: 'database', description: 'Session record stored with expiry' },
      { id: 's6', label: 'JWT stored in localStorage', layer: 'frontend', file: 'src/lib/auth.ts', description: 'Token persisted for subsequent requests' },
      { id: 's7', label: 'AuthContext hydration', layer: 'frontend', file: 'src/lib/AuthContext.tsx', description: 'auth-me called to hydrate user state' },
      { id: 's8', label: 'Persona Selection', layer: 'frontend', file: 'src/pages/HomePage.tsx', description: 'Active persona determined from localStorage + user roles' },
      { id: 's9', label: 'Module Access', layer: 'frontend', description: 'User navigates to Food, Tickets, or Partner portal' },
      { id: 's10', label: 'Edge Function Call', layer: 'edge_fn', description: 'Sub-app function called with Bearer JWT' },
      { id: 's11', label: 'JWT Verification', layer: 'edge_fn', file: 'supabase/functions/_shared/auth.ts', description: 'Shared auth middleware verifies and decodes token' },
      { id: 's12', label: 'Business Logic + DB', layer: 'database', description: 'Query executed via service_role Supabase client' },
      { id: 's13', label: 'Response → UI', layer: 'frontend', description: 'Data rendered and state updated' },
    ],
  },
  {
    id: 'auth_flow', name: 'Authentication Flow', description: 'JWT lifecycle from login to logout.',
    steps: [
      { id: 'a1', label: 'LoginPage', layer: 'frontend', file: 'src/pages/LoginPage.tsx', description: 'POST /auth-login with email + password' },
      { id: 'a2', label: 'auth-login edge fn', layer: 'edge_fn', file: 'supabase/functions/auth-login/index.ts', description: 'Verifies bcrypt hash, generates signed JWT' },
      { id: 'a3', label: 'user_sessions INSERT', layer: 'database', description: 'New session record with token hash + expiry' },
      { id: 'a4', label: 'JWT → Client', layer: 'frontend', description: 'Token stored in localStorage via setToken()' },
      { id: 'a5', label: 'AuthContext.login()', layer: 'frontend', file: 'src/lib/AuthContext.tsx', description: 'User state hydrated, persona set' },
      { id: 'a6', label: 'Protected Route', layer: 'frontend', file: 'src/App.tsx', description: 'AdminRoute / OrganizerRoute / ProtectedRoute checks user.roles' },
      { id: 'a7', label: 'API Call with Bearer JWT', layer: 'edge_fn', description: 'Authorization: Bearer <token> header sent' },
      { id: 'a8', label: 'requireAuth() / verifyToken()', layer: 'edge_fn', file: 'supabase/functions/_shared/auth.ts', description: 'JWT signature verified, claims extracted' },
      { id: 'a9', label: 'Session validity check', layer: 'database', description: 'user_sessions.revoked_at checked' },
      { id: 'a10', label: 'auth-logout edge fn', layer: 'edge_fn', file: 'supabase/functions/auth-logout/index.ts', description: 'Sets user_sessions.revoked_at = now()' },
      { id: 'a11', label: 'clearToken() + redirect /login', layer: 'frontend', description: 'Local token removed, user redirected' },
    ],
  },
  {
    id: 'food_order_flow', name: 'Food Order Flow', description: 'Customer journey from restaurant selection to delivered order.',
    steps: [
      { id: 'f1', label: 'FoodPage', layer: 'frontend', file: 'src/pages/food/FoodPage.tsx', description: 'Browse restaurants via restaurant-list' },
      { id: 'f2', label: 'restaurant-list', layer: 'edge_fn', file: 'supabase/food-backend/functions/restaurant-list/index.ts', description: 'Returns restaurants filtered by city_psgc + category' },
      { id: 'f3', label: 'RestaurantPage', layer: 'frontend', file: 'src/pages/food/RestaurantPage.tsx', description: 'View menu, add items to local cart (localStorage)' },
      { id: 'f4', label: 'CartPage', layer: 'frontend', file: 'src/pages/food/CartPage.tsx', description: 'Review items, select delivery address with AddressSelector (PSGC + GPS pin)' },
      { id: 'f5', label: 'order-create', layer: 'edge_fn', file: 'supabase/food-backend/functions/order-create/index.ts', description: 'Validates items, calculates total, creates order + order_items records' },
      { id: 'f6', label: 'orders + order_items INSERT', layer: 'database', description: 'Order persisted with full PSGC delivery address and GPS coordinates' },
      { id: 'f7', label: 'OrderTrackingPage', layer: 'frontend', file: 'src/pages/food/OrderTrackingPage.tsx', description: 'Polls order-detail every 15s for status updates' },
      { id: 'f8', label: 'Merchant accepts order', layer: 'user', description: 'Merchant uses merchant-order-status to update status' },
      { id: 'f9', label: 'Status: delivered', layer: 'database', description: 'Order status reaches "delivered", polling stops' },
    ],
  },
];

// ─── Execution Traces ─────────────────────────────────────────────────────────

export const TRACES: TraceScenario[] = [
  {
    id: 'place_order', name: 'Customer Places Food Order', description: 'Full request trace from Add to Cart → Delivered.', module: 'food',
    steps: [
      { id: 't1', label: 'Customer taps "Place Order"', layer: 'user', description: 'Button click in CartPage' },
      { id: 't2', label: 'CartPage.placeOrder()', layer: 'frontend', file: 'src/pages/food/CartPage.tsx', description: 'Validates delivery address PSGC fields, calls createOrder()' },
      { id: 't3', label: 'foodApi.createOrder()', layer: 'frontend', file: 'src/lib/foodApi.ts', description: 'POST request with Bearer JWT to order-create' },
      { id: 't4', label: 'order-create edge fn', layer: 'edge_fn', file: 'supabase/food-backend/functions/order-create/index.ts', description: 'Entry point — OPTIONS preflight handled, CORS headers added' },
      { id: 't5', label: 'verifyToken(req)', layer: 'edge_fn', file: 'supabase/food-backend/functions/order-create/index.ts', description: 'JWT verified: byahe_id and roles extracted from claims' },
      { id: 't6', label: 'Validate delivery_address', layer: 'edge_fn', description: 'Checks: barangay_psgc, city_psgc, province_psgc, region_psgc all present' },
      { id: 't7', label: 'SELECT from restaurants', layer: 'database', description: 'Verify restaurant active status' },
      { id: 't8', label: 'SELECT from menu_items', layer: 'database', description: 'Verify items available + capture price snapshot' },
      { id: 't9', label: 'INSERT into orders', layer: 'database', description: 'Order record with JSONB delivery_address including GPS coordinates' },
      { id: 't10', label: 'INSERT into order_items', layer: 'database', description: 'Normalized line items for analytics' },
      { id: 't11', label: 'JSON response → CartPage', layer: 'frontend', description: '{ order } with restaurant details returned' },
      { id: 't12', label: 'navigate("/food/order/:id/confirm")', layer: 'frontend', description: 'User redirected to OrderConfirmPage then OrderTrackingPage' },
    ],
  },
  {
    id: 'kyc_submit', name: 'User Submits KYC', description: 'Full trace from profile form → KYC pending review.', module: 'core_identity',
    steps: [
      { id: 'k1', label: 'User taps "Submit KYC"', layer: 'user', description: 'KYC modal submit button in ProfilePage' },
      { id: 'k2', label: 'ProfilePage KYC modal', layer: 'frontend', file: 'src/pages/ProfilePage.tsx', description: 'Collects full_name, birthdate, id_type, address + optional PSGC codes' },
      { id: 'k3', label: 'kyc-upload (if image)', layer: 'edge_fn', file: 'supabase/functions/kyc-upload/index.ts', description: 'ID image uploaded to Supabase Storage → returns path' },
      { id: 'k4', label: 'submitKyc() in api.ts', layer: 'frontend', file: 'src/lib/api.ts', description: 'POST to kyc-submit with all KYC fields' },
      { id: 'k5', label: 'kyc-submit edge fn', layer: 'edge_fn', file: 'supabase/functions/kyc-submit/index.ts', description: 'requireAuth() verifies JWT, extracts user ID' },
      { id: 'k6', label: 'UPDATE profiles', layer: 'database', description: 'Sets kyc_data JSONB, kyc_status = "pending", kyc_submitted_at = now()' },
      { id: 'k7', label: '{ kyc_status: "pending" } response', layer: 'frontend', description: 'ProfilePage updates UI to show "Pending Review" state' },
    ],
  },
];

// ─── Registry lookup helpers ──────────────────────────────────────────────────

export function getModule(id: string): ArchModule | undefined {
  return MODULES.find(m => m.id === id);
}
export function getScreen(id: string): ArchScreen | undefined {
  return SCREENS.find(s => s.id === id);
}
export function getFunction(id: string): ArchFunction | undefined {
  return FUNCTIONS.find(f => f.id === id);
}
export function getTable(id: string): ArchTable | undefined {
  return TABLES.find(t => t.id === id);
}
export function getPersona(id: string): ArchPersona | undefined {
  return PERSONAS.find(p => p.id === id);
}

export function searchRegistry(query: string): Array<{ type: string; item: ArchModule | ArchScreen | ArchFunction | ArchTable | ArchPersona }> {
  const q = query.toLowerCase();
  const results: Array<{ type: string; item: ArchModule | ArchScreen | ArchFunction | ArchTable | ArchPersona }> = [];
  MODULES.forEach(m => { if (m.name.toLowerCase().includes(q) || m.description.toLowerCase().includes(q)) results.push({ type: 'module', item: m }); });
  SCREENS.forEach(s => { if (s.name.toLowerCase().includes(q) || s.path.toLowerCase().includes(q) || s.description.toLowerCase().includes(q)) results.push({ type: 'screen', item: s }); });
  FUNCTIONS.forEach(f => { if (f.name.toLowerCase().includes(q) || f.slug.toLowerCase().includes(q) || f.description.toLowerCase().includes(q)) results.push({ type: 'function', item: f }); });
  TABLES.forEach(t => { if (t.name.toLowerCase().includes(q) || t.description.toLowerCase().includes(q)) results.push({ type: 'table', item: t }); });
  PERSONAS.forEach(p => { if (p.label.toLowerCase().includes(q) || p.description.toLowerCase().includes(q)) results.push({ type: 'persona', item: p }); });
  return results.slice(0, 30);
}
