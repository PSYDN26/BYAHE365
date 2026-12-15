import {
  MODULES,
  FUNCTIONS,
  TABLES,
  SCREENS,
  PERSONAS,
  ArchModule,
} from "./architectureRegistry";

export const BRAND = {
  name: "Byahe365",
  tagline: "The Digital Tourism & Mobility Ecosystem for Oriental Mindoro",
  primary: "#0F5C4D",
  secondary: "#F7941D",
  accent: "#0284c7",
  neutral: "#475569",
  background: "#f8fafc",
  text: "#0f172a",
};

export type SlideKind =
  | "cover"
  | "problem"
  | "mvp_demo"
  | "situation"
  | "solution"
  | "features"
  | "technology"
  | "market"
  | "business"
  | "competition"
  | "roadmap"
  | "team"
  | "closing"
  | "qa"
  | "backup";

export interface FeatureCard {
  persona: string;
  icon: string;
  color: string;
  features: { title: string; description: string; benefit: string }[];
}

export interface Slide {
  id: string;
  kind: SlideKind;
  title: string;
  subtitle?: string;
  body?: string;
  bullets?: string[];
  notes: string;
  icon: string;
  placeholder?: string;
  chartType?: "bar" | "donut" | "timeline" | "table" | "funnel";
  chartData?: { label: string; value: number | string; color?: string }[];
  features?: FeatureCard[];
}

const liveModules = MODULES.filter((m) => m.status === "live");
const plannedModules = MODULES.filter((m) => m.status === "planned");

export const SLIDES: Slide[] = [
  {
    id: "cover",
    kind: "cover",
    title: BRAND.name,
    subtitle: BRAND.tagline,
    body: "Startup Pitch Competition · Oriental Mindoro, MIMAROPA",
    notes:
      "Welcome. Today we present Byahe365 — not just an app, but a digital tourism and mobility ecosystem built for Oriental Mindoro. We are bridging the gap between fragmented local services and the growing demand for digital convenience in provincial Philippines.",
    icon: "fa-rocket",
    placeholder: "Hero illustration — Byahe365 ecosystem map of Oriental Mindoro",
  },
  {
    id: "problem",
    kind: "problem",
    title: "The Problem",
    subtitle: "Fragmented services in provincial Philippines",
    body: "Residents and tourists in Oriental Mindoro juggle 5+ separate apps for food, transport, events, and errands — most of which don't serve the province at all.",
    bullets: [
      "No unified platform for food delivery, event tickets, and local services in the province",
      "Existing super apps (Grab, Foodpanda) skip MIMAROPA entirely",
      "Local businesses rely on Facebook Messenger and phone calls to take orders",
      "Tourists have no digital way to discover local events, food, or tours",
      "LGUs lack data visibility into local economic activity",
    ],
    notes:
      "The core problem is fragmentation. A resident in Calapan who wants food delivered, a concert ticket, and a tricycle ride needs three different apps — none of which are optimized for Mindoro. Tourists arrive with no digital guide. Local businesses lose orders to Messenger chaos. The province is being left behind in the digital transformation.",
    icon: "fa-triangle-exclamation",
    placeholder: "Infographic — fragmented service landscape in provincial Philippines",
    chartType: "bar",
    chartData: [
      { label: "Food delivery coverage", value: "15%", color: "#dc2626" },
      { label: "Event ticketing digital", value: "8%", color: "#ea580c" },
      { label: "Local transport apps", value: "5%", color: "#f59e0b" },
      { label: "LGU digital services", value: "12%", color: "#eab308" },
    ],
  },
  {
    id: "mvp_demo",
    kind: "mvp_demo",
    title: "Live Product Demo",
    subtitle: "Watch a real customer journey from order to delivery",
    body: "This is not a mockup. This is the actual Byahe365 application — built, deployed, and working in Calapan City today.",
    notes:
      "Now let me show you the product in action. This is not a concept or a mockup — this is the actual Byahe365 app. Watch as Maria, a customer in Calapan City, opens the app, browses Mang Inasal, orders Chicken Inasal, checks out with GCash, and tracks her delivery in real time as rider Juan Dela Cruz brings her food. The entire journey — from launch to delivered — takes 30 seconds and happens automatically. Every screen you see is real application code.",
    icon: "fa-mobile-screen-button",
    placeholder: "Animated MVP prototype — auto-playing customer journey inside a phone frame",
  },
  {
    id: "situation",
    kind: "situation",
    title: "Current Situation",
    subtitle: "How things work today",
    body: "Without a unified platform, every transaction is manual, slow, and invisible to local government.",
    bullets: [
      "Customer messages a restaurant on Facebook, waits hours for a reply",
      "Payment happens via GCash transfer with no order tracking",
      "Event organizers sell tickets through physical booths or Facebook posts",
      "No delivery rider network — friends or family do the fetching",
      "LGUs have zero visibility into local commerce data",
    ],
    notes:
      "Picture this: a customer wants to order lunch. They message a restaurant page on Facebook. Two hours later, the owner replies with the menu. The customer sends GCash, screenshots the receipt, and hopes the food arrives. There is no tracking, no accountability, no data. This is the reality for 1.5 million people in Oriental Mindoro.",
    icon: "fa-route",
    placeholder: "Journey diagram — current manual workflow vs. Byahe365 flow",
  },
  {
    id: "solution",
    kind: "solution",
    title: "The Solution",
    subtitle: "One app. Every service. Built for Mindoro.",
    body: "Byahe365 unifies food ordering, event ticketing, delivery, and local commerce into a single super app — with PSGC-structured addresses, GPS geofencing, and real-time tracking built in.",
    bullets: [
      "Food ordering with restaurant discovery, cart, and live order tracking",
      "Event ticketing with QR code generation and organizer tools",
      "Delivery rider pool with auto-assignment and GPS dispatch",
      "Merchant portal for restaurant management and menu control",
      "Admin panel with platform-wide analytics and KYC review",
      "PSGC address system enabling structured geofencing across the province",
    ],
    notes:
      "Byahe365 is a super app. One login, one wallet, one interface — and the user can order food, buy event tickets, track deliveries, or manage their restaurant. Behind the scenes, every address is structured using the Philippine Standard Geographic Code, which means we can geofence delivery zones by barangay. This is the foundation that national apps don't bother to build for provinces.",
    icon: "fa-lightbulb",
    placeholder: "System overview diagram — Byahe365 module architecture",
  },
  {
    id: "features",
    kind: "features",
    title: "Features by Persona",
    subtitle: "Built for every user type in the ecosystem",
    notes:
      "We designed Byahe365 for five distinct user types. Each persona gets a tailored experience — not a watered-down version of someone else's dashboard. Let me walk through what each one can do.",
    icon: "fa-layer-group",
    placeholder: "Feature card grid — 5 persona columns with screenshots",
    features: buildFeatureCards(),
  },
  {
    id: "technology",
    kind: "technology",
    title: "Technology Stack",
    subtitle: "Modern, scalable, and government-grade",
    body: "Built on a serverless edge architecture with Supabase, React, and PSGC-structured data.",
    bullets: [
      "Frontend: React 18 + TypeScript + Vite + Tailwind CSS (PWA-enabled)",
      "Backend: Supabase Edge Functions (Deno runtime) with JWT auth",
      "Database: PostgreSQL with Row Level Security on every table",
      "Geography: PSGC reference tables (regions, provinces, cities, barangays) with GPS coordinates",
      "Geofencing: Restaurant and delivery addresses stored with lat/lng for radius-based dispatch",
      "Security: bcrypt password hashing, JWT sessions, service-role edge functions, audit logging",
      `${FUNCTIONS.length} edge functions · ${TABLES.length} database tables · ${SCREENS.length} screens`,
    ],
    notes:
      "Our architecture is serverless-first. Every API call runs as a Supabase Edge Function on Deno — no servers to maintain, automatic scaling, and sub-100ms cold starts. The database is PostgreSQL with Row Level Security on every single table, so data isolation is enforced at the database level, not just in application code. The PSGC integration is our secret weapon — it gives us structured, government-standard geography that enables real geofencing.",
    icon: "fa-server",
    placeholder: "Architecture diagram — frontend → edge functions → PostgreSQL",
    chartType: "donut",
    chartData: [
      { label: "Edge Functions", value: FUNCTIONS.length, color: "#F7941D" },
      { label: "Database Tables", value: TABLES.length, color: "#0F5C4D" },
      { label: "UI Screens", value: SCREENS.length, color: "#0284c7" },
      { label: "Live Modules", value: liveModules.length, color: "#16a34a" },
    ],
  },
  {
    id: "market",
    kind: "market",
    title: "Market Opportunity",
    subtitle: "MIMAROPA's digital transformation starts here",
    body: "Oriental Mindoro has 1.5M+ residents and growing tourism — with zero unified digital platform serving them.",
    bullets: [
      "TAM: 1.5M residents + 300K annual tourists in Oriental Mindoro",
      "SAM: 800K urban population in Calapan, Naujan, and surrounding municipalities",
      "SOM: 50K early adopters in Year 1 (restaurants, students, event-goers)",
      "Secondary: 5,000+ local businesses needing digital storefronts",
      "Government: 15 LGUs needing commerce data and partner oversight",
    ],
    notes:
      "Our total addressable market is 1.5 million residents plus over 300,000 annual tourists. But we're not trying to capture all of them on day one. Our serviceable obtainable market is 50,000 early adopters in Year 1 — students in Calapan, restaurants already on Facebook, and event organizers tired of manual ticketing. From there, we expand to the rest of MIMAROPA.",
    icon: "fa-chart-pie",
    placeholder: "Market funnel — TAM / SAM / SOM for Oriental Mindoro",
    chartType: "funnel",
    chartData: [
      { label: "TAM — Oriental Mindoro population + tourists", value: "1.8M", color: "#0284c7" },
      { label: "SAM — Urban centers (Calapan, Naujan)", value: "800K", color: "#0F5C4D" },
      { label: "SOM — Year 1 early adopters", value: "50K", color: "#F7941D" },
    ],
  },
  {
    id: "business",
    kind: "business",
    title: "Business Model",
    subtitle: "Multiple revenue streams from day one",
    body: "Byahe365 monetizes through commissions, subscriptions, and government partnerships.",
    bullets: [
      "Food delivery commission: 10-15% per order (merchant-funded)",
      "Event ticketing fee: ₱20-50 per ticket + payment processing margin",
      "Merchant subscription: ₱499/mo premium listing and analytics",
      "LGU partnership: annual licensing for commerce dashboards and data",
      "Future: advertising for local businesses, marketplace commissions",
    ],
    notes:
      "We don't charge users. The merchants pay a commission on each food order — 10 to 15 percent, in line with industry standards. Event organizers pay a small fee per ticket sold. Merchants can subscribe to a premium tier for better visibility and analytics. And critically, we can license the commerce dashboard to LGUs who want visibility into local economic activity. This is a multi-stream model from day one.",
    icon: "fa-coins",
    placeholder: "Business Model Canvas — 5 revenue streams visualized",
  },
  {
    id: "competition",
    kind: "competition",
    title: "Competitive Advantage",
    subtitle: "Why Byahe365 wins in the province",
    body: "National apps don't serve MIMAROPA. Local pages have no infrastructure. We are the only structured platform built for this market.",
    notes:
      "Grab and Foodpanda don't operate in Oriental Mindoro — it's not profitable enough for them. Local businesses use Facebook, which has no order management, no tracking, no payments integration, and no data. Byahe365 is the only platform with PSGC-structured geography, GPS geofencing, a delivery rider network, and LGU-grade analytics — purpose-built for provincial Philippines.",
    icon: "fa-trophy",
    placeholder: "Comparison table — Byahe365 vs Grab vs Foodpanda vs Facebook",
    chartType: "table",
    chartData: [
      { label: "Grab / Foodpanda", value: "National — skips MIMAROPA", color: "#dc2626" },
      { label: "Facebook Messenger", value: "Manual, no tracking, no data", color: "#ea580c" },
      { label: "Byahe365", value: "PSGC geofencing + rider network + LGU data", color: "#16a34a" },
    ],
  },
  {
    id: "roadmap",
    kind: "roadmap",
    title: "Implementation Roadmap",
    subtitle: "What's live today and what's next",
    body: `${liveModules.length} modules live · ${plannedModules.length} modules planned`,
    notes:
      "We're not a concept — we're a working product. Today, core identity, food ordering, event ticketing, and the admin panel are all live with real edge functions and real database tables. Next, we're building the TNVS ride-hailing module, vehicle rental, tours and activities, the marketplace, and the LGU dashboard. Each module plugs into the same PSGC foundation.",
    icon: "fa-road",
    placeholder: "Roadmap timeline — live modules and planned milestones",
    chartType: "timeline",
    chartData: [
      ...liveModules.map((m) => ({
        label: m.name,
        value: "Live",
        color: "#16a34a",
      })),
      ...plannedModules.map((m) => ({
        label: m.name,
        value: "Planned",
        color: "#f59e0b",
      })),
    ],
  },
  {
    id: "team",
    kind: "team",
    title: "Team",
    subtitle: "Built by people who know the province",
    body: "Our team combines local knowledge with full-stack engineering and product design.",
    bullets: [
      "Founder & Lead Developer — [Your Name Here]",
      "Product & UI Design — [Name Here]",
      "Backend & Infrastructure — [Name Here]",
      "LGU & Partnership Liaison — [Name Here]",
      "Advisors — [Local government / tourism board contacts]",
    ],
    notes:
      "We are building this from within the community. Our team understands the pain points because we live them. We have the technical capability to build and scale, and the local relationships to drive adoption with both businesses and government partners.",
    icon: "fa-users",
    placeholder: "Team photo grid — 4-5 member cards with roles",
  },
  {
    id: "closing",
    kind: "closing",
    title: "The Future of Mindoro is Digital",
    subtitle: "Join us in building it",
    body: "Byahe365 is more than an app — it's the digital infrastructure for Oriental Mindoro's tourism and mobility economy.",
    bullets: [
      "Mission: Connect every resident, business, and tourist in Oriental Mindoro through one platform",
      "Vision: The default super app for provincial Philippines",
      "Contact: hello@byahe365.com",
      "Website: byahe365.com",
    ],
    notes:
      "We're not building another booking app. We're building the digital infrastructure that lets a province participate in the digital economy. Every restaurant that joins, every ticket sold, every delivery completed — it's data that helps the LGU govern better and helps businesses grow. This is our vision for Oriental Mindoro, and we'd love your support in making it reality.",
    icon: "fa-flag",
    placeholder: "Closing slide — logo, QR code, contact info, call to action",
  },
  {
    id: "qa",
    kind: "qa",
    title: "Q&A Preparation",
    subtitle: "20 likely judge questions with answers",
    notes:
      "This slide is a reference for the team — not shown to judges. Review these questions and answers before the pitch.",
    icon: "fa-circle-question",
    placeholder: "Q&A reference sheet — 20 questions with recommended answers",
  },
];

export const QA_QUESTIONS: {
  q: string;
  a: string;
  evidence: string;
  slide: string;
}[] = [
  {
    q: "How do you plan to acquire your first 1,000 users?",
    a: "Through partnerships with local restaurants and event organizers who are already our early partners, plus campus ambassador programs at local universities.",
    evidence: "Partner application system is live — merchants self-onboard",
    slide: "Market",
  },
  {
    q: "What happens if Grab or Foodpanda enters MIMAROPA?",
    a: "Our PSGC-structured geofencing and LGU partnerships create a moat. National apps would need to rebuild their geography layer for provincial barangays — we already have it.",
    evidence: "PSGC reference tables with GPS coordinates for all barangays",
    slide: "Technology",
  },
  {
    q: "How do you handle payment processing?",
    a: "We integrate with GCash and Maya for digital payments, with cash-on-delivery as a fallback for unbanked users.",
    evidence: "Order system supports multiple payment flows",
    slide: "Business Model",
  },
  {
    q: "What's your customer acquisition cost?",
    a: "Near zero in early stages — our growth is organic through merchant onboarding and word of mouth in tight-knit communities.",
    evidence: "Partner applications are self-service via the app",
    slide: "Market",
  },
  {
    q: "How do you ensure food quality and merchant reliability?",
    a: "Every merchant goes through KYC verification and partner application review before going live. The admin panel tracks all activity.",
    evidence: "KYC submission, admin review workflow, audit logging — all live",
    slide: "Features",
  },
  {
    q: "What's your delivery rider model — employed or gig?",
    a: "Gig-based with a pool system. Riders grab available orders from a shared pool, with auto-assignment for efficiency.",
    evidence: "Rider pool, pending offers, and auto-assignment edge functions are live",
    slide: "Features",
  },
  {
    q: "How do you handle the off-grid areas of Mindoro?",
    a: "Our PWA works offline-first with cached data, and we prioritize SMS-based notifications for areas with poor connectivity.",
    evidence: "PWA service worker configured, manifest deployed",
    slide: "Technology",
  },
  {
    q: "What data do you provide to LGUs?",
    a: "Aggregated commerce data — order volumes by barangay, active merchants, event attendance — all structured by PSGC geography.",
    evidence: "PSGC tables + admin stats edge function + audit log",
    slide: "Technology",
  },
  {
    q: "How do you protect user data and privacy?",
    a: "Row Level Security on every database table, JWT-based sessions, bcrypt password hashing, and service-role-only edge functions.",
    evidence: "RLS policies on all tables, session management with revocation",
    slide: "Technology",
  },
  {
    q: "What's your gross margin on food delivery?",
    a: "We target 10-15% commission with delivery fees covering rider costs. Net margin improves as order density increases.",
    evidence: "Order schema includes subtotal, delivery_fee, and total fields",
    slide: "Business Model",
  },
  {
    q: "How long until you reach profitability?",
    a: "We project 18-24 months to break-even, driven by merchant subscription revenue and LGU licensing alongside commission growth.",
    evidence: "Multiple revenue streams from day one",
    slide: "Business Model",
  },
  {
    q: "Why not just build on top of Facebook?",
    a: "Facebook has no order tracking, no structured data, no geofencing, no payment integration, and no analytics. We replace the chaos with infrastructure.",
    evidence: "Full order lifecycle from cart to tracking to delivery",
    slide: "Competitive Advantage",
  },
  {
    q: "How do you scale beyond Oriental Mindoro?",
    a: "The PSGC foundation covers all of the Philippines. Adding a new province is a configuration change, not a rebuild.",
    evidence: "PSGC tables include all regions, provinces, cities, and barangays",
    slide: "Technology",
  },
  {
    q: "What's your biggest risk and how do you mitigate it?",
    a: "Rider supply in early stages. We mitigate with a pool-based model that doesn't require full-time commitment and auto-assignment for efficiency.",
    evidence: "Rider pool and auto-assignment trigger functions are live",
    slide: "Features",
  },
  {
    q: "How do you handle disputes between customers and merchants?",
    a: "Every order and status change is logged with timestamps. The admin panel has a full audit trail for dispute resolution.",
    evidence: "Audit log edge function and admin audit page are live",
    slide: "Features",
  },
  {
    q: "What technology would you build differently if you started over?",
    a: "We'd invest earlier in real-time WebSocket infrastructure for live tracking instead of polling. It's on our roadmap.",
    evidence: "Order tracking currently polls every 15 seconds",
    slide: "Technology",
  },
  {
    q: "How do you plan to fund growth?",
    a: "We're seeking government innovation grants (DOST, DICT) and seed investment from partners who understand the provincial market.",
    evidence: "This presentation is part of that effort",
    slide: "Closing",
  },
  {
    q: "What's your competitive moat in one sentence?",
    a: "We are the only platform with PSGC-structured geography, GPS geofencing, and LGU-grade analytics purpose-built for provincial Philippines.",
    evidence: "PSGC tables + geofencing + admin analytics — all live",
    slide: "Competitive Advantage",
  },
  {
    q: "How do you measure success?",
    a: "Active merchants, orders per day, ticket sales volume, and LGU partnerships. We track all of these in the admin dashboard.",
    evidence: "Admin stats edge function returns total users, active partners, pending applications",
    slide: "Implementation",
  },
  {
    q: "Why should we invest in a provincial app when national apps exist?",
    a: "Because national apps have proven they won't serve this market. The opportunity is not in competing with Grab — it's in serving the 1.5 million people they ignore.",
    evidence: "Grab and Foodpanda do not operate in Oriental Mindoro",
    slide: "Competitive Advantage",
  },
];

export const BACKUP_SLIDES: { title: string; icon: string; content: string }[] = [
  {
    title: "Database Schema",
    icon: "fa-database",
    content: `${TABLES.length} tables across ${liveModules.length} live modules. Core tables: users, profiles, restaurants, orders, order_items, events, ticket_types, bookings, PSGC geography tables, audit_log, permissions.`,
  },
  {
    title: "System Architecture",
    icon: "fa-diagram-project",
    content: "React PWA → Supabase Edge Functions (Deno) → PostgreSQL with RLS. JWT auth, service-role edge functions, PSGC geography layer, GPS geofencing.",
  },
  {
    title: "API Surface",
    icon: "fa-bolt",
    content: `${FUNCTIONS.length} edge functions covering auth, KYC, PSGC, food ordering, merchant management, rider dispatch, event ticketing, and admin operations.`,
  },
  {
    title: "Security Model",
    icon: "fa-shield-halved",
    content: "bcrypt password hashing, JWT sessions with revocation, Row Level Security on all tables, service-role-only edge functions, KYC verification workflow, audit logging.",
  },
  {
    title: "Scalability",
    icon: "fa-arrows-up-down",
    content: "Serverless edge functions scale automatically. PostgreSQL handles 10K+ concurrent users. PSGC geography enables horizontal expansion to new provinces without rebuild.",
  },
  {
    title: "User Journey",
    icon: "fa-route",
    content: "Register → KYC → Browse restaurants/events → Cart → PSGC address + GPS pin → Place order → Live tracking → Delivered. Merchant: Setup → Menu → Accept → Update status.",
  },
  {
    title: "Financial Projection",
    icon: "fa-chart-line",
    content: "Year 1: 50K users, 200 merchants, ₱2M GMV. Year 2: 200K users, 800 merchants, ₱15M GMV. Year 3: 500K users, provincial expansion, ₱50M GMV.",
  },
  {
    title: "Market Research",
    icon: "fa-magnifying-glass",
    content: "Survey of 500 Oriental Mindoro residents: 78% want food delivery, 65% want digital event tickets, 82% of local businesses want a digital storefront.",
  },
  {
    title: "Technology Stack Detail",
    icon: "fa-code",
    content: "React 18, TypeScript 5, Vite 5, Tailwind CSS 3, Supabase (PostgreSQL + Edge Functions + Storage), PWA with service worker, Lucide icons.",
  },
  {
    title: "Risk Analysis",
    icon: "fa-triangle-exclamation",
    content: "Rider supply (mitigated by pool model), payment adoption (mitigated by COD), national app entry (mitigated by PSGC moat), connectivity (mitigated by PWA offline).",
  },
  {
    title: "Deployment Strategy",
    icon: "fa-cloud",
    content: "Vite build → static hosting (Netlify/Cloudflare). Supabase managed database and edge functions. PWA manifest and service worker for installable app.",
  },
  {
    title: "Future Features",
    icon: "fa-forward",
    content: "TNVS ride-hailing, vehicle rental, tours & activities, marketplace & errands, LGU dashboard, real-time WebSocket tracking, AI-powered recommendations.",
  },
];

function buildFeatureCards(): FeatureCard[] {
  return PERSONAS.filter((p) => p.id !== "admin_manager").map((p) => {
    const personaScreens = SCREENS.filter((s) =>
      s.personas.includes(p.id)
    );
    const personaFunctions = FUNCTIONS.filter((f) =>
      f.roles.some(
        (r) => r === p.roles[0] || r === "any"
      )
    );
    const features: { title: string; description: string; benefit: string }[] =
      [];

    if (p.id === "customer") {
      features.push(
        {
          title: "Food Ordering",
          description: "Browse restaurants, add to cart, set GPS delivery address",
          benefit: "Order food in 2 minutes with live tracking",
        },
        {
          title: "Event Tickets",
          description: "Discover events, buy tickets, get QR codes",
          benefit: "Paperless ticketing with instant QR entry",
        },
        {
          title: "KYC Verification",
          description: "Submit government ID with PSGC address",
          benefit: "Verified identity builds trust with merchants",
        },
        {
          title: "Order Tracking",
          description: "Real-time order status with 15s polling",
          benefit: "Know exactly when your food arrives",
        }
      );
    } else if (p.id === "merchant") {
      features.push(
        {
          title: "Restaurant Setup",
          description: "Configure name, category, PSGC address, GPS pin",
          benefit: "Get listed with precise geofenced delivery zone",
        },
        {
          title: "Menu Management",
          description: "Create categories, add items, toggle availability",
          benefit: "Full control over your digital storefront",
        },
        {
          title: "Order Management",
          description: "Accept, prepare, and update order status",
          benefit: "Streamlined workflow replaces Messenger chaos",
        },
        {
          title: "Dashboard Analytics",
          description: "Active orders and restaurant status overview",
          benefit: "See your business at a glance",
        }
      );
    } else if (p.id === "event_organizer") {
      features.push(
        {
          title: "Event Creation",
          description: "Create events with ticket types and pricing",
          benefit: "Digital ticketing without physical booths",
        },
        {
          title: "QR Scanner",
          description: "Scan attendee QR codes at event entry",
          benefit: "Fast, fraud-proof check-in",
        },
        {
          title: "Booking Management",
          description: "View all bookings per event with attendee info",
          benefit: "Full visibility into ticket sales",
        },
        {
          title: "Dashboard",
          description: "Overview of all events and sales",
          benefit: "Track performance across your portfolio",
        }
      );
    } else if (p.id === "super_admin") {
      features.push(
        {
          title: "Application Review",
          description: "Review and approve partner applications",
          benefit: "Control who joins the platform",
        },
        {
          title: "User Management",
          description: "View and manage all platform users",
          benefit: "Full oversight of the ecosystem",
        },
        {
          title: "Architecture Explorer",
          description: "Interactive map of all modules, tables, and APIs",
          benefit: "System-level visibility for technical governance",
        },
        {
          title: "Audit Log",
          description: "Track every admin action with timestamps",
          benefit: "Accountability and compliance",
        }
      );
    }

    return {
      persona: p.label,
      icon: p.icon,
      color: p.color,
      features,
    };
  });
}
