import { alternatives } from "./compare";
import { roundups } from "./roundups";

// Every page of the site, once: the header, the footer, sitemap.xml and llms.txt all read this list.
export type SitePage = {
  path: string;
  // The name in navigation and in llms.txt.
  label: string;
  // One sentence for llms.txt and the footer's hub cards.
  summary: string;
  group: "product" | "features" | "compare" | "help" | "legal";
};

export const features: SitePage[] = [
  {
    path: "/features/room-and-mochi/",
    label: "Virtual pet",
    summary:
      "A shared cozy room and a cat you both look after: pet, feed and play with her, pick her coat.",
    group: "features",
  },
  {
    path: "/features/lock-screen-drawings/",
    label: "Lock Screen drawings",
    summary:
      "Draw on a canvas that looks like your partner's Lock Screen, or pin a note; it lands in their widget.",
    group: "features",
  },
  {
    path: "/features/moments/",
    label: "Moments",
    summary:
      "Photos that arrive as instant-film polaroids with your caption, kept as your shared album.",
    group: "features",
  },
  {
    path: "/features/us/",
    label: "The Us tab",
    summary:
      "Everything that is yours as a couple in one tab: dates, wishlists, lists, calendar and streak.",
    group: "features",
  },
  {
    path: "/features/date-night/",
    label: "Date night ideas",
    summary: "150 date ideas you each swipe; the ones you both love become plans, with reminders.",
    group: "features",
  },
  {
    path: "/features/wishlists/",
    label: "Shared wishlists",
    summary:
      "Wishlists for each other with secret “I'll get this” gifting and a “What I love” cheat sheet.",
    group: "features",
  },
  {
    path: "/features/shared-lists/",
    label: "Shared lists",
    summary:
      "Groceries sorted by aisle, a bucket list, places to go and lists of your own, in sync.",
    group: "features",
  },
  {
    path: "/features/movie-night/",
    label: "Movie night",
    summary: "Swipe movies and shows together until you both want the same one.",
    group: "features",
  },
  {
    path: "/features/calendar-and-countdown/",
    label: "Calendar and countdown",
    summary: "Days together, a shared calendar and countdowns on both Lock Screens.",
    group: "features",
  },
  {
    path: "/features/love-streak/",
    label: "Couples streak",
    summary:
      "A shared flame you light by doing something together each day; a broken streak can be restored once a month.",
    group: "features",
  },
  {
    path: "/features/games/",
    label: "Couples games",
    summary:
      "Who knows who, a daily quiz about each other; Draw & guess, a drawing game; tier lists for two; and a couple quiz.",
    group: "features",
  },
  {
    path: "/features/shop-and-coins/",
    label: "Shop and coins",
    summary:
      "Furniture, decor, inks and toys for Mochi's room, bought with coins you earn together. No in-app purchases.",
    group: "features",
  },
  {
    path: "/features/widgets-and-notifications/",
    label: "Couple widgets",
    summary:
      "Six Home and Lock Screen widgets, Control Center buttons, quiet notifications and a Safari share extension.",
    group: "features",
  },
];

export const pages: SitePage[] = [
  {
    path: "/",
    label: "Home",
    summary: "What Ourio is: a free iPhone app for couples with a shared room and a cat.",
    group: "product",
  },
  {
    path: "/features/",
    label: "All features",
    summary: "Every feature of Ourio on one page.",
    group: "product",
  },
  ...features,
  {
    path: "/long-distance-relationship-app/",
    label: "Long distance",
    summary:
      "How Ourio keeps two people close apart: Lock Screen drawings, a shared cat, daily games and countdowns.",
    group: "product",
  },
  {
    path: "/free-couples-app/",
    label: "Free, no subscription",
    summary:
      "Every Ourio feature is free for both partners: no subscription, no in-app purchases, no ads.",
    group: "product",
  },
  {
    path: "/questions-to-ask-your-partner/",
    label: "Questions for couples",
    summary:
      "150 questions to ask your partner in 8 topics, from fun ones to questions to ask before marriage.",
    group: "product",
  },
  {
    path: "/date-night-ideas-at-home/",
    label: "Date ideas at home",
    summary:
      "Date night ideas at home from Ourio's Date night, free and cheap, with time and cost for each.",
    group: "product",
  },
  {
    path: "/long-distance-date-ideas/",
    label: "Long distance date ideas",
    summary:
      "Date ideas for two homes: synced movie nights, the same recipe in two kitchens and video call dates.",
    group: "product",
  },
  {
    path: "/lock-screen-drawing-ideas/",
    label: "Lock Screen drawing ideas",
    summary:
      "Ideas for what to draw on your partner's Lock Screen: good morning, inside jokes, anniversaries and games.",
    group: "product",
  },
  {
    path: "/compare/",
    label: "Compare apps",
    summary:
      "Ourio, Paired, Between, Couple Joy, Evergreen, Candle, Widgetable, SumOne, Pengu and more side by side: prices and features.",
    group: "compare",
  },
  ...roundups.map((page): SitePage => ({
    path: `/${page.slug}/`,
    label: page.label,
    summary: page.summary,
    group: "compare",
  })),
  ...alternatives.map((page): SitePage => ({
    path: `/compare/${page.slug}/`,
    label: `${page.app} alternative`,
    summary: page.summary,
    group: "compare",
  })),
  {
    path: "/how-it-works/",
    label: "How pairing works",
    summary: "Install, share a 10-character code, and your two phones share one room.",
    group: "help",
  },
  {
    path: "/faq/",
    label: "FAQ",
    summary:
      "Price, devices, pairing, privacy, long distance and what happens when you miss a day.",
    group: "help",
  },
  {
    path: "/help/",
    label: "Help",
    summary: "Getting started, widgets, notifications, unpairing and deleting your account.",
    group: "help",
  },
  {
    path: "/support/",
    label: "Support",
    summary: "How to reach us, and fixes for the most common problems.",
    group: "help",
  },
  {
    path: "/privacy/",
    label: "Privacy policy",
    summary: "What Ourio stores, why, for how long, and how to delete it.",
    group: "legal",
  },
  {
    path: "/terms/",
    label: "Terms of use",
    summary: "The rules for using Ourio.",
    group: "legal",
  },
];

export const supportEmail = "support@ourio.app";
