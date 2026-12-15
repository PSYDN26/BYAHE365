export interface StorySlide {
  id: string;
  kind:
    | "intro"
    | "familiar"
    | "mvp_demo"
    | "opportunity"
    | "business"
    | "ecosystem"
    | "traction"
    | "team"
    | "invitation"
    | "finale";
  chapter: number;
  chapterLabel: string;
  title: string;
  subtitle?: string;
  notes: string;
}

export const STORY_SLIDES: StorySlide[] = [
  {
    id: "intro",
    kind: "intro",
    chapter: 0,
    chapterLabel: "Opening",
    title: "Convenience Should Not Depend on Where You Live",
    subtitle: "One App. One Account. One Platform.",
    notes:
      "Open with energy. This single sentence is the thesis of the entire pitch — geography should not decide whether you get modern convenience. Pause after saying it. Then introduce Byahe365 as the platform that fixes this for provincial Philippines.",
  },
  {
    id: "familiar",
    kind: "familiar",
    chapter: 1,
    chapterLabel: "The Familiar Problem",
    title: "A Tale of Two Philippines",
    subtitle: "The convenience gap between metro and province",
    notes:
      "Everyone in this room knows what it is like in Metro Manila — food arrives in minutes, rides are one tap away. Now imagine the same person visiting Oriental Mindoro. They message a restaurant on Facebook, wait hours, send GCash, and hope. This contrast is the problem we are solving.",
  },
  {
    id: "mvp_demo",
    kind: "mvp_demo",
    chapter: 2,
    chapterLabel: "The Solution",
    title: "Not a Concept — A Working Product",
    subtitle: "Live today in Calapan City",
    notes:
      "This is the moment that separates us from slide-ware startups. The app is built, deployed, and working right now. Real restaurants, real orders, real delivery tracking. Walk the audience through the four-step journey: browse, order, track, delivered.",
  },
  {
    id: "opportunity",
    kind: "opportunity",
    chapter: 3,
    chapterLabel: "The Opportunity",
    title: "A Market National Apps Ignore",
    subtitle: "Oriental Mindoro: 212,000+ households · 538,000+ annual visitors",
    notes:
      "Grab and Foodpanda do not serve MIMAROPA — it is not profitable enough for them. That leaves over 200,000 households and half a million tourists with no unified platform. We are targeting 10% household penetration in three years.",
  },
  {
    id: "business",
    kind: "business",
    chapter: 4,
    chapterLabel: "The Business",
    title: "Simple, Fair, Predictable Revenue",
    subtitle: "Three fees. ₱15 per order. No surprises.",
    notes:
      "We keep the model dead simple. A booking fee, a convenience fee, and a merchant fee — each ₱5 — combine into ₱15 of platform revenue per order. Merchants keep the rest. No hidden charges, no complex commission tiers.",
  },
  {
    id: "ecosystem",
    kind: "ecosystem",
    chapter: 5,
    chapterLabel: "The Vision",
    title: "More Than Food — An Ecosystem",
    subtitle: "Five modules. One platform. One account.",
    notes:
      "Food delivery is our beachhead. The same account, same wallet, same address book powers transport, events, stays, and tourism. Each new module compounds the value of every other one. This is how a super app is built — not all at once, but one connected piece at a time.",
  },
  {
    id: "traction",
    kind: "traction",
    chapter: 6,
    chapterLabel: "The Traction",
    title: "What We Have Already Proven",
    subtitle: "Built, not promised",
    notes:
      "We have a working MVP with real customer journeys, 15 merchant partners preparing to onboard, initial LGU discussions underway, and a full KYC system for consumers, merchants, and riders. These are not roadmap items — they exist today.",
  },
  {
    id: "team",
    kind: "team",
    chapter: 7,
    chapterLabel: "The Team",
    title: "Built From Within the Community",
    subtitle: "Local knowledge meets full-stack execution",
    notes:
      "We are not an outside team coming in to fix a problem we read about. We live here. We know the merchants, the LGUs, the tourists. And we have the technical capability to build and scale a platform-grade product.",
  },
  {
    id: "invitation",
    kind: "invitation",
    chapter: 8,
    chapterLabel: "The Roadmap",
    title: "From Food Delivery to Provincial Super App",
    subtitle: "A phased expansion, each step de-risked",
    notes:
      "Food delivery is live. Ticketing is next. Then TNVS ride-hailing, then stays, then the full tourism super app. Each phase is funded by the revenue of the previous one. We are not asking you to fund a dream — we are asking you to accelerate proven momentum.",
  },
  {
    id: "finale",
    kind: "finale",
    chapter: 9,
    chapterLabel: "Closing",
    title: "Convenience Should Not Depend on Where You Live",
    subtitle: "Food. Travel. Activities. Everyday convenience — for every province.",
    notes:
      "Close with the same line you opened with. It is the anchor of the entire narrative. Thank the audience, invite them to be part of bringing modern convenience to every province in the Philippines.",
  },
];
