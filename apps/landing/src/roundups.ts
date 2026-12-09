import {
  apps,
  december1,
  december8,
  december9,
  nearby,
  november19,
  november28,
  november30,
  ourio,
  type Capability,
  type Checked,
} from "./compare";

// Ranked lists of apps for one need, each a page at the site's root. Facts about the apps come from `apps` in
// compare.ts; only the verdict ("best for") is written here.

export type RoundupSection = {
  id: string;
  heading: string;
  // The first paragraph answers the heading's question outright.
  body: string[];
  bullets?: string[];
  table?: { caption: string; head: string[]; rows: string[][] };
  // Pages to read next, as one closing sentence.
  see?: { href: string; label: string }[];
};

const known = [ourio, ...apps, ...nearby];
const price = (name: string) => known.find((app) => app.name === name)!.price;

export type Roundup = {
  slug: string;
  title: string;
  description: string;
  // One sentence for llms.txt and the footer.
  summary: string;
  label: string;
  h1: string;
  lead: string;
  // How the list was made and who wrote it, said before the list.
  method: string;
  picks: { app: string; bestFor: string }[];
  // Extra h2 sections after the side-by-side table, for a question the list also answers.
  sections?: RoundupSection[];
  questions: { question: string; answer: string }[];
  updated: Checked;
  // Feature rows of the table, all by default.
  rows?: Capability[];
  // The Ourio feature page the list is about.
  feature?: { slug: string; label: string };
};

export const roundups: Roundup[] = [
  {
    slug: "best-couples-apps",
    title: "Best couples apps for iPhone in 2026: 13 picks by what they do",
    description:
      "The best couples apps for iPhone in 2026: Ourio, Paired, Between, Couple Joy, Evergreen, Candle, SumOne and more, with prices and what each is best for.",
    summary:
      "The best couples apps for iPhone in 2026, ranked by what each is best for, with prices.",
    label: "Best couples apps",
    h1: "The best couples apps for iPhone in 2026",
    lead: "The best couples apps for iPhone in 2026 are Paired for guided conversations, Couple Joy for widgets and mood, SumOne and Widgetable for a shared pet, Agapé for one thoughtful question a day, Between for a private chat and Ourio for a free shared cat with drawings on each other's Lock Screens. The best one depends on what you want to do together. Here are 13, with prices and Android support.",
    method:
      "We make Ourio, so it's first and you should read this as our view. Everything else comes from each app's US App Store page and website. The rest is ordered by what most couples look for first: daily questions and games, then a private space, then widgets, pets and planning.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "Couples who want a free app that's fun every day: a shared cat, drawings on each other's Lock Screens, games and a planner.",
      },
      {
        app: "Paired",
        bestFor: "Daily conversation prompts and guided journeys, if you'll pay for Premium.",
      },
      {
        app: "Between",
        bestFor: "A private chat for the two of you, with a shared calendar and memories.",
      },
      {
        app: "Couple Joy",
        bestFor: "Widgets with mood and the distance between you, plus daily questions.",
      },
      {
        app: "Evergreen",
        bestFor: "Working on your relationship with lessons from experts.",
      },
      {
        app: "Candle",
        bestFor: "One-minute daily rituals with a photo prompt and local date ideas.",
      },
      { app: "Agapé", bestFor: "One thoughtful written question a day." },
      {
        app: "SumOne",
        bestFor: "A daily question for the two of you and a pet you raise together.",
      },
      {
        app: "Widgetable",
        bestFor: "Shared widgets and pets with friends as well as a partner.",
      },
      { app: "Lovewick", bestFor: "A question game, date ideas and a relationship journal." },
      { app: "Cupla", bestFor: "Planning life together: a shared calendar, to-dos and key dates." },
      { app: "Flamme", bestFor: "Quizzes and an AI relationship coach." },
      {
        app: "Locket Widget",
        bestFor: "Live photos on the Home Screen, with a partner or friends.",
      },
    ],
    questions: [
      {
        question: "What is the best free couples app for iPhone?",
        answer:
          "Ourio is free for both partners with no subscription, no in-app purchases and no ads. Most other couples apps are free to download with a paid tier: Paired Premium from $39.99 a year, Candle Premium $39.99 to $49.99 a year.",
      },
      {
        question: "What is the best couples app for long distance?",
        answer:
          "One that gives you something to do between calls. Ourio puts your partner's drawings on your Lock Screen and has a shared cat, a daily game and a countdown to your next visit. Couple Joy shows the distance between you; Between is a private chat.",
      },
      {
        question: "Which couples apps work on iPhone and Android together?",
        answer:
          "Paired, Between, Couple Joy, Evergreen, Candle, Agapé, SumOne, Widgetable, Lovewick, Cupla, Flamme and Locket Widget run on both. Ourio is iPhone-only for now.",
      },
      {
        question: "What is the best couple widget app for iPhone?",
        answer:
          "Couple Joy for mood, days together and the distance between you; Widgetable for pets and doodles; noteit for handwritten notes and drawings; Locket Widget for live photos. Ourio puts your partner's drawings on your Lock Screen next to a shared cat, mood, days together and countdowns, free. It has no distance widget.",
      },
      {
        question: "What is a cute app to stay connected with my girlfriend?",
        answer:
          "Ourio is a cute pick for two iPhones: one shared cat, Mochi, in a room you decorate, and drawings and notes on each other's Lock Screens. Cozy Couples (a pet and a home), Widgetable (shared pets), noteit (handwritten notes) and SumOne (a pet next to a daily question) are cute in their own ways.",
      },
    ],
    sections: [
      {
        id: "widgets",
        heading: "Best couple widget app for iPhone",
        body: [
          "For couple widgets, try Couple Joy for mood, days together and the distance between you, Widgetable for pets and doodles, noteit for handwritten notes and drawings, Locket Widget for live photos, or Ourio for your partner's drawings on your Lock Screen next to a shared cat, mood, days together and countdowns, free. Pick by what you want to see on your partner's screen.",
          "Ourio has no distance widget: it never asks for your location. Locket Widget and Widgetable are made for friends as well as partners.",
        ],
        table: {
          caption: "Couple widget apps for iPhone: what each puts on your screen.",
          head: ["App", "What it puts on your screen", "Made for", "Price"],
          rows: [
            [
              "Ourio",
              "Your partner's latest drawing and note on the Lock Screen, plus your shared cat, mood, days together, a list and countdowns",
              "Two partners",
              price("Ourio"),
            ],
            [
              "Couple Joy",
              "Couple widgets with mood and a distance tracker",
              "Couples",
              price("Couple Joy"),
            ],
            [
              "Widgetable",
              "Shared widgets with doodles and pets you raise together",
              "Friends and couples",
              price("Widgetable"),
            ],
            [
              "noteit",
              "Live notes, pics and drawings from your partner or best friend on your Home Screen",
              "A partner or best friend",
              price("noteit"),
            ],
            [
              "Locket Widget",
              "Live photos on your Home Screen",
              "Friends and partners",
              price("Locket Widget"),
            ],
            [
              "FurTwo",
              "Your partner's live doodle on your Home Screen",
              "Couples",
              price("FurTwo"),
            ],
            [
              "Cozy Couples",
              "It has widgets (its release notes mention them), but its description doesn't say what they show",
              "Couples",
              price("Cozy Couples"),
            ],
          ],
        },
        see: [
          { href: "/best-couple-widget-apps/", label: "the full couple widget list" },
          { href: "/features/widgets-and-notifications/", label: "Ourio's six widgets" },
        ],
      },
      {
        id: "cute-app-for-girlfriend",
        heading: "A cute app to stay connected with your girlfriend",
        body: [
          "Ourio is a cute way to stay close to your girlfriend: you share one cat, Mochi, in a cozy room on both iPhones, and you can draw a note that lands on her Lock Screen. It's free, with no subscription. These apps are cute in other ways:",
        ],
        bullets: [
          "Ourio: a shared cat in a room you decorate, plus drawings and notes on each other's Lock Screens. iPhone only.",
          "Cozy Couples: a cat or dog in a home you decorate, with love notes and mood sharing.",
          "Widgetable: pets you raise together and doodles on the Home Screen, for couples and friends.",
          "noteit: handwritten notes and drawings sent to your partner's Home Screen.",
          "SumOne: a pet you raise by answering a daily question together.",
          "Locket Widget: live photos from each other on your Home Screens.",
        ],
        see: [{ href: "/long-distance-couples-apps/", label: "the long distance list" }],
      },
    ],
    updated: december9,
  },
  {
    slug: "virtual-pet-app-for-couples",
    title: "Virtual pet apps for couples: 7 you can raise together",
    description:
      "Yes: Ourio, Widgetable, SumOne, FurTwo, Cozy Couples, Pengu and Pokipet let two people raise one virtual pet. Prices, Android and what each pet does.",
    summary: "Seven apps where two people raise one virtual pet, compared.",
    label: "Pet apps for couples",
    h1: "Virtual pet apps for couples",
    lead: "Yes. Ourio, Widgetable, SumOne and FurTwo all let two people raise one virtual pet on two phones. Ourio's Mochi is a cat in a room you share, with nothing to buy; Widgetable keeps pets in Home Screen widgets and adds friends; SumOne pairs its pet with a daily question; FurTwo gives each partner different care jobs.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages and websites.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "One cat, Mochi, in a cozy room you share, with nothing to buy. Lock Screen drawings, games and a planner come with it.",
      },
      {
        app: "Widgetable",
        bestFor: "Pets that live in your Home Screen widgets, with friends or a partner.",
      },
      {
        app: "SumOne",
        bestFor: "A pet you raise together next to a daily question for the two of you.",
      },
      {
        app: "FurTwo",
        bestFor: "A pet where each partner has different care jobs, so neither can do it alone.",
      },
      {
        app: "Cozy Couples",
        bestFor: "A cat or dog in a home you decorate, with love notes, mood sharing and games.",
      },
      {
        app: "Pengu",
        bestFor: "An AI pet that learns from your conversations, with a partner or a friend.",
      },
      { app: "Pokipet", bestFor: "A cat or dog raised by a group, with match puzzles and chat." },
    ],
    questions: [
      {
        question: "What is the best virtual pet app for couples?",
        answer:
          "For a pet made for exactly two people with nothing to buy, Ourio. For a pet in widgets with friends too, Widgetable. For a pet next to a daily question, SumOne. For split care jobs, FurTwo. For a pet in a decorated home, Cozy Couples. For an AI pet that talks, Pengu.",
      },
      {
        question: "Is there a couples app where we raise a virtual pet together?",
        answer:
          "Yes: Ourio, Widgetable, SumOne, FurTwo, Cozy Couples, Pengu and Pokipet. In Ourio the two of you look after one cat, Mochi, on two iPhones; when one of you feeds her, the other sees it.",
      },
      {
        question: "Is there a free shared pet app for couples?",
        answer:
          "Yes. In Ourio the cat, her food, treats and the room's furniture are free; you buy them with coins you earn by doing things together. The others sell passes, subscriptions, coins or food: FurTwo is a subscription after a free trial, Cozy Couples sells Plus and stars.",
      },
      {
        question: "What happens to the pet if we forget it?",
        answer:
          "It depends on the app. In Ourio the cat never gets sick, runs away or dies; her needs go down slowly and nothing is lost if you miss a day.",
      },
    ],
    updated: december9,
  },
  {
    slug: "best-couple-widget-apps",
    title: "Best couple widget apps for iPhone: 7 compared",
    description:
      "The best couple widget apps for iPhone: Ourio, Locket Widget, Widgetable, Couple Joy, noteit, Flamme and SumOne. Drawings, photos, mood, countdowns.",
    summary: "Seven apps that put your partner on your Home Screen or Lock Screen, compared.",
    label: "Couple widget apps",
    h1: "The best couple widget apps for iPhone",
    lead: "A couple widget puts your partner on your Home Screen or Lock Screen: their photo, a note, a drawing, their mood or the days to your next date. These seven apps do it in different ways, and some are made for friends as much as couples.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages and websites.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "Drawings and notes on your partner's Lock Screen, plus widgets for your shared cat, mood, days together and countdowns. Free.",
      },
      {
        app: "Locket Widget",
        bestFor: "Live photos from a partner or friends on the Home Screen.",
      },
      { app: "noteit", bestFor: "Quick notes, pics and drawings to a partner's Home Screen." },
      {
        app: "Widgetable",
        bestFor: "Many widget styles and pets, shared with friends or a partner.",
      },
      { app: "Couple Joy", bestFor: "Mood and the distance between you on a widget." },
      { app: "Flamme", bestFor: "Countdowns and milestone widgets with quizzes." },
      { app: "SumOne", bestFor: "Widgets next to a daily question and a pet you raise together." },
    ],
    questions: [
      {
        question: "What is the best widget app for couples?",
        answer:
          "For drawings and notes on the Lock Screen plus a shared pet, Ourio. For photos, Locket Widget. For quick notes to the Home Screen, noteit. For many styles shared with friends too, Widgetable.",
      },
      {
        question: "Can my partner draw on my Lock Screen?",
        answer:
          "Yes, with Ourio: your partner draws on a canvas shaped like your Lock Screen, and the drawing appears in your Lock Screen widget. It's free.",
      },
      {
        question: "Is there a free couple widget app with no subscription?",
        answer:
          "Ourio's six widgets are free for both partners, with no subscription and no in-app purchases. The other apps on this list are free to download with a paid tier.",
      },
    ],
    updated: november19,
  },
  {
    slug: "draw-on-each-others-lock-screen",
    title: "What app lets you draw on your friend's Lock Screen? 8 compared",
    description:
      "Widgetable, noteit and UsTwo let you draw on a friend's Lock Screen on iPhone and Android; Ourio does it free for couples. 8 apps, prices and which draw live.",
    summary:
      "Eight apps that put your drawing on a partner's or a friend's Lock Screen, and which ones work for a group.",
    label: "Draw on each other's Lock Screen",
    h1: "Apps to draw on each other's Lock Screen, for friends and couples",
    lead: "We compared 8 iPhone apps that let you draw something that shows up on another person's Lock Screen or Home Screen: three are made for a couple and five work with friends. Ourio, which we make, pairs with exactly one partner, so for a group of friends Widgetable or Drawing Together on Lockscreen fit better. No app can change someone's wallpaper, so every one of them delivers the drawing through a widget.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages, websites and Google Play. The rest is ordered by how directly each puts a drawing on the other person's Lock Screen, then by App Store ratings. We left out Locket Widget (photos, no drawing), Artmate (drawing lessons inside the app, nothing on the other phone), and LoveBliss and DuoArt (ratings under 3 and no update in over a year).",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "A couple: drawings and notes on your partner's Lock Screen, live drawing together and a shared cat, free. It pairs with one person only, so it isn't for a group.",
      },
      {
        app: "Widgetable",
        bestFor:
          "A group of friends: shared Home Screen and Lock Screen widgets with doodles and pets, on iPhone and Android.",
      },
      {
        app: "UsTwo",
        bestFor:
          "A couple on iPhone and Android: a shared live canvas on home and lock screen widgets, with questions, games and a pet.",
      },
      {
        app: "Drawing Together on Lockscreen",
        bestFor:
          "Friends or family drawing live on each other's lock screens. Its last update was in August 2024.",
      },
      {
        app: "Lovly",
        bestFor:
          "A couple who want one shared canvas on the Lock Screen and nothing else, with no ads or streaks.",
      },
      {
        app: "noteit",
        bestFor:
          "Quick notes, pics and drawings to a partner's or best friends' Home Screen, on iPhone and Android.",
      },
      {
        app: "Skizz",
        bestFor:
          "Friends or a couple sending drawings to a widget, and drawing over photos and videos.",
      },
      {
        app: "Getwid",
        bestFor: "Sending a free doodle, photo or countdown widget to a friend's Home Screen.",
      },
    ],
    questions: [
      {
        question: "Can friends draw on each other's Lock Screen?",
        answer:
          "Yes. Widgetable, Drawing Together on Lockscreen, noteit, Skizz and Getwid work with friends, not only a partner. Ourio, UsTwo and Lovly are made for a couple.",
      },
      {
        question: "Can I use Ourio with a group of friends?",
        answer:
          "No. Ourio pairs your iPhone with one partner's, and drawings only go to the person you paired with. For a group of friends, Widgetable or Drawing Together on Lockscreen fit better.",
      },
      {
        question: "Does the drawing change the other person's wallpaper?",
        answer:
          "No. iOS doesn't let an app change the wallpaper, so the drawing appears in the app's widget on the Lock Screen or Home Screen. The other person adds that widget once.",
      },
      {
        question: "Which of these apps is free with no subscription?",
        answer:
          "Ourio and Getwid list no subscription on the App Store. The others are free to download with a paid tier, for example Widgetable Premium at $4.99 a month or $19.99 a year and Drawing Together on Lockscreen at $3.99 a week or $14.99 a year.",
      },
      {
        question: "Which work on Android?",
        answer:
          "Widgetable, UsTwo and noteit are on Google Play as well as the App Store. We didn't find Ourio, Drawing Together on Lockscreen, Lovly, Skizz or Getwid on Google Play.",
      },
      {
        question: "Can you draw on each other's screen in real time?",
        answer:
          "Drawing Together on Lockscreen and UsTwo share a live canvas. In Ourio, if your partner is drawing at the same time, you see their strokes live, and the finished drawing goes to their Lock Screen widget.",
      },
      {
        question: "What app lets you write on each other's Lock Screen?",
        answer:
          "Ourio sends notes as well as drawings: type or draw a note, and your partner's Note widget shows it on their Lock Screen. noteit sends notes, pictures and drawings to a partner's or friend's Home Screen.",
      },
    ],
    updated: november28,
    rows: ["drawing", "widgets", "pet", "games"],
    feature: { slug: "lock-screen-drawings", label: "how Lock Screen drawings work" },
  },
  {
    slug: "movie-picker-app-for-couples",
    title: "Movie picker apps for couples: swipe and match a film to watch tonight",
    description:
      "5 movie picker apps for couples compared: Ourio's Pick tonight, Matched, ReelMatch, CineDuo and Movie Night. How the swipe and match works, prices and Android.",
    summary: "Five apps where two people swipe movies and match on one to watch tonight, compared.",
    label: "Movie picker apps for couples",
    h1: "Movie picker apps for couples: swipe and match a film to watch tonight",
    lead: "We compared 5 iPhone apps that let two people swipe through movies on their own phones and match on one they both want to watch: Ourio's Pick tonight, Matched, ReelMatch, CineDuo and Movie Night. Only Matched and ReelMatch are on Android too, and only Ourio has no paid tier.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages, websites and Google Play. The rest is ordered by App Store ratings. Newer apps that do the same swipe and match with one rating or none, MoviePicker, WatchPick, Shared Watchlist and What's NxtUp, are left out; CineDuo and Movie Night stay as the newest for couples and for groups. Swatched no longer shows on the US App Store.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "A movie picker free inside a couples app: you each swipe on your own iPhone, two Want to on one title within 24 hours is a match, and each title shows where it streams in the US.",
      },
      {
        app: "Matched",
        bestFor:
          "The most-rated movie picker for couples, on iPhone and Android, with matches filtered by mood or streaming service.",
      },
      {
        app: "ReelMatch",
        bestFor:
          "Deciding from trailers, then comparing Liked lists with friends or family, on iPhone and Android.",
      },
      {
        app: "CineDuo",
        bestFor:
          "A couples-only matcher with a joint watchlist and stats on where your tastes clash, with a one-time upgrade.",
      },
      {
        app: "Movie Night",
        bestFor:
          "A group: private rooms where friends or a partner swipe in real time until everyone matches.",
      },
    ],
    questions: [
      {
        question: "What is the best movie picker app for couples?",
        answer:
          "For a free one inside a couples app, Ourio's Pick tonight. For the most-rated standalone app, on Android too, Matched. For picking from trailers, ReelMatch. For more than two people, Movie Night.",
      },
      {
        question: "How do movie matching apps for couples work?",
        answer:
          "Each of you swipes through movies and shows on your own phone, and when you both say yes to the same title, the app calls it a match. In Ourio a match is two Want to swipes on one title within 24 hours, and your partner gets a notification naming it.",
      },
      {
        question: "Is there a free movie picker app for couples?",
        answer:
          "Ourio's Pick tonight is free, with no subscription and no in-app purchases. Matched, ReelMatch, CineDuo and Movie Night are free to download with a paid tier, for example Matched Premium at $2.99 a month or $19.99 a year and CineDuo Premium at $4.99 once.",
      },
      {
        question: "Can we pick a movie together when we're long distance?",
        answer:
          "Yes. In Ourio you swipe on your own phones, even hours apart, and the match lands when the second Want to does. Then start the film at the same time on a call.",
      },
      {
        question: "Which movie picker apps work on Android?",
        answer:
          "Matched and ReelMatch are on Google Play as well as the App Store. We didn't find Ourio, CineDuo or Movie Night on Google Play.",
      },
    ],
    updated: november28,
    rows: [],
    feature: { slug: "movie-night", label: "how Pick tonight works" },
  },
  {
    slug: "shared-wishlist-app-for-couples",
    title: "Shared wishlist apps for couples: 5 gift list apps compared",
    description:
      "5 shared wishlist apps compared for couples: Ourio, Giftful, Elfster, Giftster and Moonsift. Which keep a gift a secret, prices and Android.",
    summary: "Five wishlist apps where a partner can claim a gift in secret, compared for couples.",
    label: "Shared wishlist apps for couples",
    h1: "Shared wishlist apps for couples",
    lead: "A shared wishlist app lets each of you keep a list of things you'd love, and lets the other claim one without spoiling the surprise. We compared 5 for iPhone: Ourio, Giftful, Elfster, Giftster and Moonsift. All 5 are free to download; Ourio is the only one made for two people, and the other 4 are built for family, friends and registries.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages, websites and Google Play. The rest is ordered by how well a couple can use it: hidden claims first, then group features.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "Couples: a wishlist each, a “What I love” card with sizes and allergies, and “I'll get this” that hides what your partner is buying.",
      },
      {
        app: "Giftful",
        bestFor:
          "A wishlist you share with family and friends too, who claim gifts privately, with a Gift Exchange for the holidays.",
      },
      {
        app: "Giftster",
        bestFor:
          "A family group with lists for kids, where the list's owner never sees what was claimed.",
      },
      {
        app: "Elfster",
        bestFor:
          "A Secret Santa for a group of friends or family, with a wishlist for each person.",
      },
      {
        app: "Moonsift",
        bestFor:
          "Saving things from any store and getting an alert when the price drops, or a wedding or baby registry.",
      },
    ],
    questions: [
      {
        question: "What is the best shared wishlist app for couples?",
        answer:
          "For two people, Ourio: you each keep a wishlist, and claiming a gift with “I'll get this” keeps it a surprise. For a list you share with family as well, Giftful or Giftster.",
      },
      {
        question: "Can my partner see that I bought something from their wishlist?",
        answer:
          "Not in Ourio: they see only that someone is planning a surprise, never what. Giftful and Giftster also hide claims from the list's owner.",
      },
      {
        question: "Can I add things to a wishlist from any website?",
        answer:
          "Yes, in all 5. In Ourio, tap Share in Safari or any app and choose Ourio; the link and its picture fill in.",
      },
      {
        question: "Are wishlist apps free?",
        answer:
          "Ourio, Giftful, Giftster and Elfster listed no paid plan on their US App Store pages on November 30, 2026. Moonsift's site sells Moonsift Pro.",
      },
      {
        question: "Which wishlist apps work on Android?",
        answer: "Giftful, Elfster, Giftster and Moonsift. Ourio is iPhone-only for now.",
      },
    ],
    updated: november30,
    rows: [],
    feature: { slug: "wishlists", label: "how Ourio's wishlists work" },
  },
  {
    slug: "apps-like-locket",
    title: "Apps like Locket: 6 widget apps for friends and couples",
    description:
      "6 apps like Locket Widget compared: Ourio, Widgetable, noteit, LiveIn, Paint Love and UsTwo. Photos, drawings and notes on a friend's or partner's screen.",
    summary:
      "Six apps like Locket that put photos, drawings or notes on a friend's or partner's screen, compared.",
    label: "Apps like Locket",
    h1: "Apps like Locket for friends and couples",
    lead: "Locket Widget puts live photos from up to 20 friends on your Home Screen. We compared 6 apps like it for iPhone: LiveIn sends photos the same way, noteit and Widgetable add drawings and notes, and Ourio, Paint Love and UsTwo are made for couples. Ourio is the only one with no paid tier.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages, websites and Google Play; Android says Yes only where we found the app on Google Play. The rest is ordered by App Store ratings.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "Couples: drawings and notes on your partner's Lock Screen, with a shared cat, games and a planner, all free.",
      },
      {
        app: "Widgetable",
        bestFor:
          "Friends: a widget for a group of four, pinned photos, doodles and pets you raise together.",
      },
      {
        app: "noteit",
        bestFor: "Notes, pictures and drawings on a partner's or best friend's Home Screen.",
      },
      {
        app: "LiveIn",
        bestFor:
          "The closest to Locket: a camera that sends photos straight to friends' Home Screens.",
      },
      {
        app: "Paint Love",
        bestFor: "Two people drawing at the same time on one Lock Screen canvas over a photo.",
      },
      {
        app: "UsTwo",
        bestFor:
          "A couples canvas with widgets, daily questions, games and a pet, for up to 5 people.",
      },
    ],
    questions: [
      {
        question: "What app is like Locket but for couples?",
        answer:
          "Ourio, Paint Love and UsTwo are made for couples. In Ourio your partner's drawings and notes arrive on your Lock Screen, free with no subscription.",
      },
      {
        question: "Is there an app like Locket for drawings?",
        answer:
          "Yes. Ourio, noteit, Widgetable, Paint Love and UsTwo all send drawings to a widget. Our list of apps to draw on each other's Lock Screens compares 8 of them.",
      },
      {
        question: "Which apps like Locket show on the Lock Screen?",
        answer:
          "Locket and LiveIn live on the Home Screen. Ourio and Paint Love put drawings on the Lock Screen; Widgetable and UsTwo have Lock Screen widgets too.",
      },
      {
        question: "Is there a free app like Locket?",
        answer:
          "All 6 are free to download. Ourio is the only one with nothing to buy; the others sell a premium tier, coins or extras, like Locket's Locket Gold.",
      },
      {
        question: "Which apps like Locket work on Android?",
        answer: "Widgetable, noteit and UsTwo are on Google Play. Ourio is iPhone-only for now.",
      },
    ],
    updated: november30,
    rows: ["widgets", "drawing", "pet", "games"],
    feature: { slug: "widgets-and-notifications", label: "Ourio's widgets" },
  },
  {
    slug: "couples-games-app",
    title: "Best couple games apps for iPhone: 7 to play together",
    description:
      "7 apps with games for couples on iPhone: Ourio, Paired, GamePigeon, Couple Game, Plato, Lovewick and Evergreen. Quizzes, drawing games and classics, compared.",
    summary:
      "Seven iPhone apps with games for couples, from daily quizzes to iMessage classics, compared.",
    label: "Couple games on your phone",
    h1: "The best couple games apps for iPhone: 7 to play together",
    lead: "The best couple games app depends on the game you want. Couple games on a phone come in three kinds: quizzes about each other, like Ourio's Who knows who and Couple Game; classic games you play against each other, like GamePigeon in iMessage and Plato; and conversation cards, like Paired and Lovewick. We compared 7 apps for iPhone. Ourio is the only one with no paid tier.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages, websites and Google Play; Android says Yes only where we found the app on Google Play. The rest is ordered by kind of game: quizzes about each other first, then classic games, then conversation cards.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "Two free games across two iPhones: a daily quiz about each other and Draw & guess, both turn-based.",
      },
      {
        app: "Couple Game",
        bestFor: "Couple quizzes where you both answer, then guess each other's answers.",
      },
      {
        app: "Paired",
        bestFor: "Daily questions and quizzes with expert guides, built for long distance too.",
      },
      {
        app: "GamePigeon",
        bestFor:
          "Quick classics in iMessage, like 8-Ball, Mini Golf and Word Hunt, if you both have an iPhone.",
      },
      {
        app: "Plato",
        bestFor: "About 50 multiplayer games in a chat, on iPhone and Android.",
      },
      {
        app: "Lovewick",
        bestFor: "Question cards and date ideas to play in person or over a call, with no score.",
      },
      {
        app: "Evergreen",
        bestFor: "Quizzes next to lessons from relationship experts.",
      },
    ],
    questions: [
      {
        question: "What is the best couple games app?",
        answer:
          "For guessing how well you know each other, Ourio (free) or Couple Game; for classic two-player games, GamePigeon in iMessage or Plato; for talking rather than scoring, Paired or Lovewick. Ourio is the only one of the 7 with no paid tier.",
      },
      {
        question: "Are there two-player games for couples on iPhone?",
        answer:
          "Yes. Ourio's Who knows who and Draw & guess are made for two, one turn each. GamePigeon's 8-Ball, Mini Golf and Word Hunt are two-player in iMessage, and Plato has about 50 multiplayer games in a chat.",
      },
      {
        question: "What are good games for couples to play on the phone?",
        answer:
          "A quiz about each other, like Ourio's Who knows who; a drawing game, like Draw & guess; and quick classics, like GamePigeon's 8-Ball and Word Hunt in iMessage.",
      },
      {
        question: "What couple games can we play long distance?",
        answer:
          "Ourio's two games are turn-based, so you play your part when you have a minute and a notification tells your partner it's their turn. GamePigeon and Plato work apart too, and Paired is built for long distance.",
      },
      {
        question: "Is there a free couples game app?",
        answer:
          "Ourio's games are free, with no subscription and no in-app purchases. The other 6 are free to download and sell a subscription, packs or coins.",
      },
      {
        question: "Which couple game apps work on Android?",
        answer:
          "Paired, Plato, Lovewick and Evergreen are on Google Play. GamePigeon runs only in iMessage, and Ourio is iPhone-only for now.",
      },
    ],
    updated: november30,
    rows: ["games", "questions", "chat"],
    feature: { slug: "games", label: "Ourio's couples games" },
  },
  {
    slug: "days-together-counter-app",
    title: "Days together counter apps: 7 love counters for iPhone",
    description:
      "7 apps that count how long you've been together: Ourio, My Love, Love Days, Been Together, Memories, Love Widget and CoupleLink. Widgets, milestones and prices.",
    summary:
      "Seven iPhone apps that count your days together, with widgets, milestones and prices, compared.",
    label: "Days together counters",
    h1: "Apps that count your days together",
    lead: "A days together counter shows how long you've been a couple, like “Day 412”, and marks milestones such as 100 days or a year. We compared 7 for iPhone. My Love has the most ratings (4.8 from 1.1 million), with its Home Screen widget in My Love Pro for $0.99. Love Days and Memories put the count on the Lock Screen, and so does Ourio, inside a free couples app you both use.",
    method:
      "We make Ourio, so it's first and you should read this as our view. The other apps' facts come from their US App Store pages; Android says Yes only where we found the app on Google Play. The rest is ordered by number of App Store ratings.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "Couples: days together and your next date on the Lock Screen, a shared calendar with countdowns, a cat and games, all free.",
      },
      {
        app: "My Love",
        bestFor:
          "The classic counter: anniversaries like the 333rd day or the 50th month, and a Home Screen widget for $0.99.",
      },
      {
        app: "Love Days",
        bestFor:
          "Photo widgets with your names and the count, on the Home Screen and the Lock Screen.",
      },
      {
        app: "Been Together",
        bestFor:
          "Reminders for your 100th day and first anniversary, and a shared Lounge you invite your partner to.",
      },
      {
        app: "Memories",
        bestFor:
          "Milestones like 100 days and 1 year, Home Screen and Lock Screen widgets, and a $14.99 lifetime VIP.",
      },
      {
        app: "Love Widget",
        bestFor:
          "A plain counter widget for 100 days, 1,000 days and anniversaries, with nothing to buy.",
      },
      {
        app: "CoupleLink",
        bestFor: "A counter with a shared journal, mood tracker and pet, made for two.",
      },
    ],
    questions: [
      {
        question: "What app counts the days you've been together?",
        answer:
          "My Love, Love Days, Been Together, Memories, Love Widget and CoupleLink are day counters, and Ourio has one in its Us tab. All 7 are free to download.",
      },
      {
        question: "Is there a days together widget for the Lock Screen?",
        answer:
          "Yes. Love Days and Memories list Lock Screen widgets, and Ourio's Us widget shows your days together on the Lock Screen. My Love's widget is for the Home Screen and comes with My Love Pro.",
      },
      {
        question: "Which days together counter is free?",
        answer:
          "Love Widget lists no in-app purchases, and Ourio is free with nothing to buy. My Love Pro is $0.99, Love Days sells ad removal for $6.99, and Memories VIP is $2.99 a month or $14.99 for life.",
      },
      {
        question: "Do these apps remind you of anniversaries?",
        answer:
          "Most do. Been Together reminds you of your 100th day and first anniversary, Memories and Love Widget track 100 days and 1 year, and My Love marks dates like the 333rd day. Ourio counts down to anniversaries in a shared calendar.",
      },
      {
        question: "Is Ourio on Android?",
        answer: "Not yet. Ourio is iPhone-only for now.",
      },
    ],
    updated: december1,
    rows: ["widgets", "calendar", "pet", "games"],
    feature: { slug: "calendar-and-countdown", label: "how Ourio counts your days together" },
  },
  {
    slug: "long-distance-couples-apps",
    title: "Best apps for long distance couples: 8 picks for iPhone",
    description:
      "The best apps for long distance couples: Ourio, Agapé, Paired, Couple Joy, Between, Locket Widget, Widgetable and SumOne, with prices and what each does between calls.",
    summary:
      "The best apps for long distance couples on iPhone, by what each does between calls, with prices.",
    label: "Long distance couples apps",
    h1: "The best apps for long distance couples",
    lead: "The best app for long distance couples depends on what you miss most: talking, seeing each other's day or doing things together. We compared 8 apps for iPhone: Agapé and Paired for a daily question, Between for a private chat, Locket Widget and Couple Joy for photos and widgets, and Ourio, Widgetable and SumOne for things to do together, like a shared pet. Ourio is the only one with no paid tier.",
    method:
      "We make Ourio, so it's first and you should read this as our view. Everything else comes from each app's US App Store page and website, on the dates in the table. The rest is ordered by what long-distance couples ask for most: a daily question, then a chat, then photos and widgets, then things to do together.",
    picks: [
      {
        app: "Ourio",
        bestFor:
          "Something to do between calls, free: drawings on each other's Lock Screen, a shared cat, a daily quiz and a countdown to your next visit.",
      },
      {
        app: "Agapé",
        bestFor: "One thoughtful question a day; its App Store name is Feel Close When Apart.",
      },
      {
        app: "Paired",
        bestFor: "Daily conversation prompts and guided journeys, if you'll pay for Premium.",
      },
      {
        app: "Between",
        bestFor: "A private chat for the two of you, with a shared calendar and memories.",
      },
      {
        app: "Locket Widget",
        bestFor: "Live photos from your partner on your Home Screen through the day.",
      },
      {
        app: "Couple Joy",
        bestFor:
          "Widgets with each other's mood and the distance between you, plus daily questions.",
      },
      {
        app: "Widgetable",
        bestFor: "Shared widgets, doodles and a pet you raise together, with friends too.",
      },
      { app: "SumOne", bestFor: "A daily question and a pet you raise together." },
    ],
    questions: [
      {
        question: "What is the best app for long distance couples?",
        answer:
          "For something to do together every day, Ourio (free): drawings on each other's Lock Screen, a shared cat and a countdown to your next visit. For one deep question a day, Agapé or Paired. For a private chat, Between. For seeing each other's day in photos, Locket Widget.",
      },
      {
        question: "Is there a free long distance relationship app?",
        answer:
          "Ourio is free for both of you with no subscription, no in-app purchases and no ads. The other 7 are free to download with a paid tier: Between Plus from $13.99 a year, Agapé Premium from $19.99 a year, Paired Premium from $39.99 a year.",
      },
      {
        question: "Which long distance apps work on iPhone and Android together?",
        answer:
          "Agapé, Paired, Between, Locket Widget, Couple Joy, Widgetable and SumOne run on both. Ourio is iPhone-only for now, so both of you need an iPhone.",
      },
      {
        question: "Which app shows the distance between you?",
        answer:
          "Couple Joy has a distance tracker in its widgets. Ourio doesn't show distance; it counts down the days to your next visit.",
      },
    ],
    updated: december8,
  },
];
