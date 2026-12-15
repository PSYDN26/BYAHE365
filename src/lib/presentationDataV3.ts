// ─── V3 Theme ───────────────────────────────────────────────────────────────

export const V3_THEME = {
  navy: "#1e3a5f",
  navyDeep: "#0f1f35",
  emerald: "#0F5C4D",
  emeraldLight: "#16a34a",
  gold: "#eab308",
  goldLight: "#fbbf24",
  white: "#ffffff",
  surface: "rgba(255,255,255,0.08)",
  surfaceBorder: "rgba(255,255,255,0.12)",
  textPrimary: "#ffffff",
  textSecondary: "rgba(255,255,255,0.6)",
  textMuted: "rgba(255,255,255,0.35)",
  headingFont: "'Poppins', sans-serif",
  bodyFont: "'Inter', sans-serif",
  gradient: "linear-gradient(135deg, #1e3a5f 0%, #0f1f35 50%, #0a1a12 100%)",
};

// ─── Types ──────────────────────────────────────────────────────────────────

export type TourismSlideKind =
  | "opportunity"
  | "challenge"
  | "explore"
  | "ticketing"
  | "explorer_pass"
  | "ecosystem"
  | "community"
  | "analytics"
  | "economic_impact"
  | "closing";

export interface TourismSlide {
  id: string;
  kind: TourismSlideKind;
  chapter: number;
  chapterLabel: string;
  title: string;
  subtitle?: string;
  keywords?: string[];
  /** Description of the visual element each slide should render */
  visual: string;
  /** Lucide icon name for the slide thumbnail / outline */
  icon: string;
  notes: string;
}

// ─── Slides ──────────────────────────────────────────────────────────────────

export const TOURISM_SLIDES: TourismSlide[] = [
  {
    id: "opportunity",
    kind: "opportunity",
    chapter: 1,
    chapterLabel: "The Opportunity",
    title: "Calapan — The Golden Gateway",
    subtitle: "Oriental Mindoro's tourism capital",
    keywords: ["Thousands Pass Through", "Few Stay"],
    visual:
      "Hero aerial photo of Calapan City coastline with ferry route overlays and an animated visitor flow line traveling from Batangas Port into Calapan. Soft navy-to-emerald gradient overlay.",
    icon: "MapPinned",
    notes:
      "Open with the big picture. Calapan is the first stop for every ferry arriving from Batangas — hundreds of thousands of visitors pass through every year. But most of them pass straight through on their way to Puerto Galera or other destinations. Our opportunity is to make them stay, explore, and spend in Calapan. Pause on the two key words: Thousands Pass Through. Few Stay. That gap is our market.",
  },
  {
    id: "challenge",
    kind: "challenge",
    chapter: 2,
    chapterLabel: "The Challenge",
    title: "What We're Missing Out",
    subtitle: "What we lose when convenience is missing",
    keywords: ["Paper Tickets", "Long Queues", "Manual Validation", "Lost Spending"],
    visual:
      "Split-screen comparison. Left side (muted tones): paper tickets, long queues, manual validation, tourists looking confused. Right side (bright tones): smartphone with QR scan, instant entry, happy tourists. A vertical divider with a subtle gold accent line.",
    icon: "GitCompareArrows",
    notes:
      "The problem is simple. Today, a tourist arriving in Calapan has no digital way to buy event tickets, book a tour, or even find a restaurant. Everything is paper-based, phone-call based, or Facebook-based. Queues are long. Validation is manual. And most importantly — visitors who would happily spend money on local experiences simply leave because there is no easy way to discover and book them. That is lost revenue for every business in this room.",
  },
  {
    id: "explore",
    kind: "explore",
    chapter: 3,
    chapterLabel: "The Solution",
    title: "Explore Calapan in One App",
    subtitle: "Everything a visitor needs, in their pocket",
    keywords: ["Food", "Hotels", "Events", "Transport", "Attractions"],
    visual:
      "Centered phone mockup showing the Byahe365 app home screen. Five icons orbit around the phone in a gentle circular arrangement — Food, Hotels, Events, Transport, Attractions — each in a frosted glass circle. Navy gradient background with soft gold glow behind the phone.",
    icon: "Smartphone",
    notes:
      "This is the answer. One app — Byahe365 — that puts everything a visitor needs right in their pocket. Food from local restaurants. Hotel bookings. Event tickets. Transport arrangements. Tourist attractions. No more juggling five apps or asking at the front desk. It is all here, organized, and in their language. Walk the audience through each orbiting icon briefly — just enough to show the breadth of what is covered.",
  },
  {
    id: "ticketing",
    kind: "ticketing",
    chapter: 4,
    chapterLabel: "Smart Ticketing",
    title: "Scan. Enter. Enjoy.",
    subtitle: "Fast — Secure — Paperless",
    keywords: ["Fast", "Secure", "Paperless"],
    visual:
      "Large stylized QR ticket card in the center with a subtle scanning animation (a horizontal gold line sweeping across). Three benefit badges below: Fast (lightning icon), Secure (shield icon), Paperless (leaf icon). Glassmorphism card on a navy gradient.",
    icon: "QrCode",
    notes:
      "Smart ticketing is the foundation. A tourist buys a ticket in the app — for a festival, a museum, a boat tour — and instantly receives a QR code. At the venue, the organizer scans it with their phone. That is it. No paper, no physical booth, no manual validation. The entire flow takes seconds. And every scan is logged, so organizers and LGUs get real-time attendance data. Emphasize the three words: Fast, Secure, Paperless.",
  },
  {
    id: "explorer_pass",
    kind: "explorer_pass",
    chapter: 5,
    chapterLabel: "Explorer Pass",
    title: "The Calapan Explorer Pass",
    subtitle: "One pass. Every attraction. One price.",
    keywords: ["All-Access", "Discounted", "Digital"],
    visual:
      "Premium digital pass card design — rounded, gold-bordered, with a gradient sheen. Voucher icons arranged in a row below the pass (museum, restaurant, boat tour, tricycle). A price badge in the corner showing a special rate. Frosted glass background.",
    icon: "Ticket",
    notes:
      "The Explorer Pass is our flagship tourism product. One digital pass that gives visitors discounted access to multiple attractions, restaurants, and transport options across Calapan. They buy it once in the app, show the QR code at each venue, and get in. It encourages visitors to stay longer and spend more because they have already paid for the experiences. For businesses, it drives foot traffic. For the LGU, it creates a measurable tourism revenue stream.",
  },
  {
    id: "ecosystem",
    kind: "ecosystem",
    chapter: 6,
    chapterLabel: "Digital Tourism Ecosystem",
    title: "One Platform. Every Partner.",
    subtitle: "Built for Calapan's tourism economy",
    keywords: ["Hotels", "Restaurants", "Transport", "Museums", "Guides", "Resorts"],
    visual:
      "Radial ecosystem diagram. Center: Byahe365 logo in a glowing circle. Six nodes orbit around it — Hotels, Restaurants, Transport, Museums, Guides, Resorts — each connected by a thin gold line to the center. Navy gradient background with ambient emerald glow.",
    icon: "Network",
    notes:
      "Byahe365 is not just an app — it is a digital ecosystem that connects every participant in Calapan's tourism economy. Hotels list their rooms. Restaurants showcase their menus. Transport operators offer rides. Museums sell tickets. Tour guides promote their routes. Resorts take bookings. Every partner benefits from the shared platform — more visibility, more customers, more data. And the visitor gets one seamless experience across all of them.",
  },
  {
    id: "community",
    kind: "community",
    chapter: 7,
    chapterLabel: "Community Tourism",
    title: "Tourism That Gives Back",
    subtitle: "Discover — Experience — Support Local",
    keywords: ["Discover", "Experience", "Support Local"],
    visual:
      "Photo collage layout with three overlapping rounded images — a local restaurant, a cultural festival, a tricycle driver. Each image has a keyword overlay in a glassmorphism label. Warm gold accents on a navy gradient. Soft shadow depth between images.",
    icon: "HeartHandshake",
    notes:
      "Tourism in Calapan should not mean big outside companies extracting revenue. It should mean local businesses growing, local jobs created, local culture celebrated. When a tourist books through Byahe365, that money stays in the community. The restaurant gets the order. The tricycle driver gets the fare. The tour guide gets the booking. This is tourism that gives back. Three words: Discover, Experience, Support Local.",
  },
  {
    id: "analytics",
    kind: "analytics",
    chapter: 8,
    chapterLabel: "Tourism Analytics",
    title: "Data-Driven Tourism Governance",
    subtitle: "Real-time insights for LGUs and partners",
    keywords: ["Visitor Flow", "Revenue Tracking", "Heatmaps"],
    visual:
      "Dark dashboard UI mockup with a sidebar, a bar chart showing monthly visitors, a heatmap overlay of Calapan with hotspots, and a revenue tracking card. Glassmorphism panels. Navy deep background. Gold and emerald data accents.",
    icon: "BarChart3",
    notes:
      "This is what makes Byahe365 valuable to government. Every transaction — every ticket sold, every restaurant order, every hotel booking — generates data. We aggregate that into a real-time dashboard for the LGU. How many visitors this month? Where are they spending? Which barangays get the most tourist traffic? Which events drive the most revenue? This is the kind of data that has never been available to provincial tourism offices before. It turns tourism management from guesswork into governance.",
  },
  {
    id: "economic_impact",
    kind: "economic_impact",
    chapter: 9,
    chapterLabel: "Economic Impact",
    title: "The Visitor Journey",
    subtitle: "Every step circulates money locally",
    keywords: ["Visit", "Explore", "Eat", "Ride", "Shop", "Stay", "Spend"],
    visual:
      "Circular journey diagram with seven connected nodes forming a ring: Visit → Explore → Eat → Ride → Shop → Stay → Spend. Each node has an icon and label. Gold connecting arrows showing the flow. Navy gradient background with a subtle emerald glow at the center.",
    icon: "Repeat",
    notes:
      "This is the economic argument. A visitor arrives in Calapan. They explore attractions. They eat at local restaurants. They ride tricycles. They shop at local stores. They stay at local hotels. And at every step, money circulates within the local economy. Byahe365 connects and amplifies every step of that journey. The longer a visitor stays, the more steps they complete, the more money stays in Calapan. That is the economic impact we are building.",
  },
  {
    id: "closing",
    kind: "closing",
    chapter: 10,
    chapterLabel: "Closing Vision",
    title: "Explore Calapan",
    subtitle: "Eat Local — Ride Local — Shop Local — Stay Local",
    keywords: ["Explore Calapan", "Eat Local", "Ride Local", "Shop Local", "Stay Local"],
    visual:
      "Full-bleed sunset image of Calapan coastline with warm golden tones blending into the navy gradient. Campaign text centered in large Poppins Bold typography. Gold accent underline beneath the title. Frosted glass card containing the campaign slogans.",
    icon: "Sunset",
    notes:
      "Close with the campaign. Explore Calapan is not just a tagline — it is an invitation. Eat Local. Ride Local. Shop Local. Stay Local. Every word reinforces the same message: when you choose Byahe365, you choose Calapan. Thank the audience. Invite them to partner with us in making Calapan the model for smart tourism in provincial Philippines. Leave the slide up as you take questions.",
  },
];
