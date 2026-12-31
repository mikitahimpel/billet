// Other couples apps, as their own App Store page (US) and site described them on `checked`. Only what those pages
// said is here: a feature missing from `has` means we didn't find it listed, not that the app lacks it.

export type Checked = { iso: string; label: string };

export const checked: Checked = { iso: "2026-11-09", label: "November 9, 2026" };

export type Capability =
  | "questions"
  | "games"
  | "widgets"
  | "drawing"
  | "pet"
  | "calendar"
  | "dates"
  | "lists"
  | "chat";

export const capabilities: { key: Capability; label: string }[] = [
  { key: "questions", label: "Daily questions" },
  { key: "games", label: "Games or quizzes" },
  { key: "widgets", label: "Widgets" },
  { key: "drawing", label: "Drawings to your partner" },
  { key: "pet", label: "Shared virtual pet" },
  { key: "calendar", label: "Calendar, countdown or days counter" },
  { key: "dates", label: "Date ideas" },
  { key: "lists", label: "Shared lists or wishlists" },
  { key: "chat", label: "Chat" },
];

export type App = {
  name: string;
  // Its own one-line positioning, paraphrased.
  what: string;
  price: string;
  android: boolean;
  rating: string;
  has: Capability[];
  sources: string[];
  // When this app's pages were read, if not on `checked`.
  checked?: Checked;
};

const november13: Checked = { iso: "2026-11-13", label: "November 13, 2026" };
export const november19: Checked = { iso: "2026-11-19", label: "November 19, 2026" };
export const november22: Checked = { iso: "2026-11-22", label: "November 22, 2026" };
export const november28: Checked = { iso: "2026-11-28", label: "November 28, 2026" };
export const november30: Checked = { iso: "2026-11-30", label: "November 30, 2026" };
export const december1: Checked = { iso: "2026-12-01", label: "December 1, 2026" };
export const december8: Checked = { iso: "2026-12-08", label: "December 8, 2026" };
export const december9: Checked = { iso: "2026-12-09", label: "December 9, 2026" };
export const december13: Checked = { iso: "2026-12-13", label: "December 13, 2026" };
export const december30: Checked = { iso: "2026-12-30", label: "December 30, 2026" };

export const ourio: App = {
  name: "Ourio",
  what: "A shared room and cat for two, with drawings on your partner's Lock Screen, games and a planner",
  price: "Free. No subscription, no in-app purchases",
  android: false,
  rating: "New, no ratings yet",
  has: ["questions", "games", "widgets", "drawing", "pet", "calendar", "dates", "lists"],
  sources: [],
};

export const apps: App[] = [
  {
    name: "Paired",
    what: "Daily questions, quizzes and guided journeys for couples, about five minutes a day",
    price: "Free; Paired Premium from $39.99 a year or $14.99 a month",
    android: true,
    rating: "4.7 (213k ratings)",
    has: ["questions", "games", "calendar"],
    checked: december13,
    sources: [
      "https://apps.apple.com/us/app/paired-couples-relationship/id1469609343",
      "https://www.paired.com",
    ],
  },
  {
    name: "Between",
    what: "A private messenger for couples with a shared calendar and memories",
    price: "Free with ads; Between Plus from $13.99 a year",
    android: true,
    rating: "4.8 (21k ratings)",
    has: ["calendar", "chat"],
    sources: [
      "https://apps.apple.com/us/app/between-couples-love-tracker/id458035189",
      "https://between.us",
    ],
  },
  {
    name: "Couple Joy",
    what: "Couple widgets, mood, a distance tracker, games and daily questions",
    price:
      "Free; Couple Joy Premium $12.99 to $39.99 (the store page doesn't say per what period), streak repairs from $0.99",
    android: true,
    rating: "4.9 (40k ratings)",
    has: ["questions", "games", "widgets", "calendar", "chat"],
    sources: [
      "https://apps.apple.com/us/app/couple-joy-relationship-app/id1624758651",
      "https://couplejoyapp.com",
    ],
    checked: november13,
  },
  {
    name: "Candle",
    what: "One-minute daily rituals: questions, photo prompts, games, local date ideas and a shared pet, Ember",
    price:
      "Free; Premium $4.99 a week, $12.99 a month or $39.99 to $49.99 a year, plus Sparks and streak reignites",
    android: true,
    rating: "4.8 (12k ratings)",
    has: ["questions", "games", "dates", "widgets", "pet"],
    sources: [
      "https://apps.apple.com/us/app/candle-couples-relationship/id6743355635",
      "https://www.trycandle.app",
    ],
    checked: december13,
  },
  {
    name: "Locket Widget",
    what: "Live photos from your best friends on your Home Screen",
    price: "Free; Locket Gold from $1.99",
    android: true,
    rating: "4.8 (602k ratings)",
    has: ["widgets"],
    sources: ["https://apps.apple.com/us/app/locket-widget/id1600525061", "https://locket.camera"],
  },
  {
    name: "Widgetable",
    what: "Shared widgets for friends and couples, with doodles and pets you raise together",
    price:
      "Free; Widgetable Premium $19.99 a year or $4.99 a month, plus pets and food sold separately",
    android: true,
    rating: "4.9 (390k ratings)",
    has: ["widgets", "drawing", "pet"],
    sources: [
      "https://apps.apple.com/us/app/widgetable-besties-couples/id1641107226",
      "https://widgetable.net",
    ],
    checked: november28,
  },
  {
    name: "Agapé",
    what: "One personalized question a day for partners, friends and family",
    price: "Free; Premium from $19.99 a year",
    android: true,
    rating: "4.8 (26k ratings)",
    has: ["questions"],
    checked: december13,
    sources: [
      "https://apps.apple.com/us/app/agap%C3%A9-feel-close-when-apart/id1507907556",
      "https://www.getdailyagape.com",
    ],
  },
  {
    name: "Lovewick",
    what: "A relationship tracker with a question game, date ideas and a journal",
    price:
      "Free with a daily limit on questions; Lovewick Plus $29.99 a year, $14.99 a quarter or $9.99 a month",
    android: true,
    rating: "4.8 (1.9k ratings)",
    has: ["games", "calendar", "dates", "lists"],
    sources: [
      "https://apps.apple.com/us/app/lovewick-relationship-tracker/id1516199115",
      "https://www.lovewick.com",
      "https://play.google.com/store/apps/details?id=com.lovewick.app",
    ],
    checked: december13,
  },
  {
    name: "Cupla",
    what: "A shared calendar and planner for couples",
    price: "Free; paid plans from $34.99 a year or $4.99 a month",
    android: true,
    rating: "4.7 (2.4k ratings)",
    has: ["widgets", "calendar", "dates", "lists"],
    sources: [
      "https://apps.apple.com/us/app/cupla-couples-shared-calendar/id1557764033",
      "https://www.cupla.app",
      "https://www.cupla.app/help/en/articles/15051405-what-is-the-difference-between-the-free-and-paid-version",
      "https://www.cupla.app/help/en/articles/15051410-how-does-the-free-trial-work",
    ],
    checked: december13,
  },
  {
    name: "SumOne",
    what: "A daily question for partners and a pet you raise together",
    price: "Free; subscription $29.99 a year or $5.99 a month, SumOne Gold $14.99, plus gems",
    android: true,
    rating: "4.9 (19k ratings)",
    has: ["questions", "widgets", "pet", "calendar"],
    sources: [
      "https://apps.apple.com/us/app/sumone-for-relationships/id1469506430",
      "https://www.sumone.co/en",
      "https://play.google.com/store/apps/details?id=com.sumone",
    ],
    checked: december13,
  },
  {
    name: "Pengu",
    what: "A shared AI pet you raise with a partner or a close friend, inside the Friends app",
    price:
      "Free; Pengu Pass $4.99, $9.99 a month for one or $69.99 a year for partners, plus offers",
    android: false,
    rating: "4.8 (238k ratings)",
    has: ["pet"],
    sources: ["https://apps.apple.com/us/app/id6462927800", "https://penguapp.co"],
    checked: november19,
  },
  {
    name: "Evergreen",
    what: "Daily questions, quizzes and expert lessons to grow your relationship",
    price: "Free; Unlimited access $9.99 to $69.99 (the store page doesn't say per what period)",
    android: true,
    rating: "4.8 (55k ratings)",
    has: ["questions", "games"],
    sources: ["https://apps.apple.com/us/app/id1573360122", "https://evergreenapp.co"],
    checked: november19,
  },
  {
    name: "Flamme",
    what: "Daily questions, quizzes, widgets and an AI relationship coach for couples",
    price: "Free; Premium $6.99 a week, $12.99 a month or $44.49 to $44.99 a year",
    android: true,
    rating: "4.7 (424 ratings)",
    has: ["questions", "games", "widgets", "calendar", "lists"],
    sources: ["https://apps.apple.com/us/app/id1583601044", "https://flamme.app"],
    checked: december13,
  },
  {
    name: "Pokipet",
    what: "A virtual cat or dog you raise in a group with friends, family or a partner",
    price: "Free; Pet pass $9.99, coins and packs from $0.99",
    android: true,
    rating: "4.6 (13k ratings)",
    has: ["games", "pet", "chat"],
    sources: [
      "https://apps.apple.com/us/app/id6443760470",
      "https://play.google.com/store/apps/details?id=com.Moonbear.Pokipet",
    ],
    checked: december13,
  },
  {
    name: "noteit",
    what: "Live notes, pics and drawings from your partner or best friend on your Home Screen",
    price: "Free; Diamond subscription $1.99 to $7.99, streak repairs $2.99 to $6.99",
    android: true,
    rating: "4.8 (99k ratings)",
    has: ["widgets", "drawing"],
    sources: [
      "https://apps.apple.com/us/app/id1570369625",
      "https://play.google.com/store/apps/details?id=me.bukovitz.noteit",
    ],
    checked: december13,
  },
  {
    name: "Cozy Couples",
    what: "Mood sharing, love notes, daily questions, games and a virtual cat or dog in a home you decorate",
    price: "Free; Cozy Couples Plus $4.99 to $39.99, stars and streak repairs from $1.99",
    android: true,
    rating: "4.8 (48k ratings)",
    has: ["questions", "games", "pet", "calendar"],
    sources: [
      "https://apps.apple.com/us/app/id6463766369",
      "https://www.cozycouples.co",
      "https://play.google.com/store/apps/details?id=com.clarity.cozycouples",
    ],
    checked: december13,
  },
  {
    name: "Couply",
    what: "Couple quizzes, daily questions, date ideas, courses and an AI relationship coach",
    price:
      "Free; Couply Premium $69.99 a year for both partners, plus $9.49, $14.99 and $70.99 options",
    android: true,
    rating: "4.6 (267 ratings)",
    has: ["questions", "games", "calendar", "dates"],
    sources: [
      "https://apps.apple.com/us/app/couply/id1484241314",
      "https://couply.io",
      "https://couply.io/faqs",
    ],
    checked: december1,
  },
];

// Apps a compare page or a roundup names that the /compare/ table leaves out: not couples apps, or checked for one
// page only. Android is true only when we found the app on Google Play.
export const nearby: App[] = [
  {
    name: "FurTwo",
    what: "A couples pet where each partner has different care jobs, plus a shared live doodle, daily prompts and games",
    price:
      "Free to download with a free trial, then a subscription: $7.99 a week, $9.99 a month or $59.99 a year, one plan for both partners",
    android: false,
    rating: "4.4 (89 ratings)",
    has: ["questions", "games", "widgets", "drawing", "pet"],
    sources: [
      "https://apps.apple.com/us/app/furtwo-couples-virtual-pet/id6759111831",
      "https://furtwo.com",
    ],
    checked: december9,
  },
  {
    name: "PairCalm",
    what: "Logs who carries the household and emotional work, with gratitude notes and AI date ideas for two",
    price:
      "Free; the App Store page lists no in-app purchases and the site says no ads, no subscriptions",
    android: true,
    rating: "5.0 (2 ratings)",
    has: ["dates"],
    sources: ["https://apps.apple.com/us/app/paircalm/id6761573152", "https://www.paircalm.com"],
    checked: december9,
  },
  {
    name: "LoveGarden",
    what: "One daily question, guessing games, gratitude and a photo a day, with answers hidden until you both reply",
    price: "Free; the store page says no subscriptions and no in-app purchases",
    android: false,
    rating: "Not enough ratings yet",
    has: ["questions", "games"],
    sources: ["https://apps.apple.com/us/app/lovegarden-app-for-couples/id6830162972"],
    checked: december9,
  },
  {
    name: "Getwid",
    what: "Design a widget, a photo, words, a doodle or a countdown, and send it to a friend's Home Screen",
    price: "Free; the store page lists no in-app purchases",
    android: false,
    rating: "5.0 (2 ratings)",
    has: ["widgets", "drawing", "calendar"],
    sources: ["https://apps.apple.com/us/app/id6761107656", "https://getwid.app"],
    checked: november28,
  },
  {
    name: "PebWorld",
    what: "A tiny companion for one person that grows its own memories and habits",
    price: "Free",
    android: false,
    rating: "4.8 (5 ratings)",
    has: ["pet"],
    sources: ["https://apps.apple.com/us/app/id6770403164"],
    checked: november22,
  },
  {
    name: "Gottman Card Decks",
    what: "Questions, statements and ideas from The Gottman Institute's couples workshop card decks",
    price: "Free",
    android: true,
    rating: "4.8 (1.7k ratings)",
    has: ["questions"],
    sources: ["https://apps.apple.com/us/app/id1292398843", "https://www.gottman.com"],
    checked: december9,
  },
  {
    name: "Drawing Together on Lockscreen",
    what: "Draw in real time on each other's lock screens with friends, family or a partner",
    price: "Free; subscription $3.99 a week or $14.99 a year",
    android: false,
    rating: "4.5 (371 ratings)",
    has: ["widgets", "drawing"],
    sources: ["https://apps.apple.com/us/app/id6602887656", "https://cemsoftwareltd.com"],
    checked: november28,
  },
  {
    name: "UsTwo",
    what: "A couples app with a shared live canvas, home and lock screen widgets, daily questions, games and a pet",
    price: "Free; UsTwo Pro $2.99 to $4.99 a week or $19.99 to $39.99 a year, coins from $0.99",
    android: true,
    rating: "4.6 (861 ratings)",
    has: ["questions", "games", "widgets", "drawing", "pet"],
    sources: [
      "https://apps.apple.com/us/app/id6759428131",
      "https://us-two.app",
      "https://play.google.com/store/apps/details?id=com.rushilpatel.ustwo",
    ],
    checked: november28,
  },
  {
    name: "Lovly",
    what: "One shared canvas for a couple that turns up on your partner's Lock Screen",
    price: "Free; Lovly+ $4.99 a month, $20.99 to $29.99 a year or $49.99 to $89.99 lifetime",
    android: false,
    rating: "5.0 (1 rating)",
    has: ["widgets", "drawing"],
    sources: ["https://apps.apple.com/us/app/id6760272304", "https://getlovly.app"],
    checked: november28,
  },
  {
    name: "Skizz",
    what: "Drawings for friends and couples that show in a widget, plus drawing on photos and videos",
    price:
      "Free; Skizz Premium $2.99 to $3.99 a week, $5.49 to $8.99 a month, $24.99 a year or $35.99 lifetime",
    android: false,
    rating: "4.3 (2.5k ratings)",
    has: ["widgets", "drawing"],
    sources: ["https://apps.apple.com/us/app/id6505097805", "https://volio.store"],
    checked: november28,
  },
  {
    name: "Matched",
    what: "A movie app for couples: swipe movies and shows, match when you both swipe right",
    price: "Free; Matched Premium $2.99 a month or $19.99 a year",
    android: true,
    rating: "4.7 (286 ratings)",
    has: [],
    sources: [
      "https://apps.apple.com/us/app/id1623287922",
      "https://www.taste.io",
      "https://play.google.com/store/apps/details?id=io.taste.matched",
    ],
    checked: november28,
  },
  {
    name: "ReelMatch",
    what: "Trailers one at a time to like or skip, then compare Liked lists with friends or family",
    price: "Free; Basic $1.99, Pro $2.99, Pro version $14.99, Pro lifetime $44.99",
    android: true,
    rating: "2.7 (3 ratings)",
    has: [],
    sources: [
      "https://apps.apple.com/us/app/id6457263386",
      "https://reelmatch.app",
      "https://play.google.com/store/apps/details?id=team.dsa.reelmatch",
    ],
    checked: november28,
  },
  {
    name: "Movie Night",
    what: "Swipe movies in private rooms with friends or a partner until everyone matches, plus a movie roulette",
    price: "Free; Weekly Plus $4.99 a week",
    android: false,
    rating: "New, no ratings yet",
    has: [],
    sources: ["https://apps.apple.com/us/app/id6769997701"],
    checked: november28,
  },
  {
    name: "CineDuo",
    what: "A movie and series matcher for couples: swipe, get notified on a match, keep a joint watchlist",
    price: "Free; CineDuo Premium lifetime $4.99",
    android: false,
    rating: "New, no ratings yet",
    has: [],
    sources: [
      "https://apps.apple.com/us/app/id6758887873",
      "https://sites.google.com/view/cineduo/ana-sayfa",
    ],
    checked: november28,
  },
  {
    name: "Giftful",
    what: "A wishlist and registry with gifts from any store, for family and friends",
    price: "Free; the store page lists no in-app purchases",
    android: true,
    rating: "4.8 (139k ratings)",
    has: ["lists"],
    sources: [
      "https://apps.apple.com/us/app/id1450175505",
      "https://giftful.com",
      "https://play.google.com/store/apps/details?id=com.giftful.Giftful",
    ],
    checked: november30,
  },
  {
    name: "Elfster",
    what: "Secret Santa gift exchanges with wishlists, for groups of 3 to 300 and more",
    price: "Free, with no subscriptions",
    android: true,
    rating: "4.9 (336k ratings)",
    has: ["lists"],
    sources: [
      "https://apps.apple.com/us/app/id751594890",
      "https://www.elfster.com/content/ultimate-wish-list-app",
      "https://play.google.com/store/apps/details?id=com.elfster.elfdroid",
    ],
    checked: november30,
  },
  {
    name: "Giftster",
    what: "The family wish list: a group, lists for kids and Secret Santa",
    price: "Free; the store page lists no in-app purchases",
    android: true,
    rating: "4.8 (23k ratings)",
    has: ["lists"],
    sources: [
      "https://apps.apple.com/us/app/id478126039",
      "https://www.giftster.com/android/",
      "https://www.globenewswire.com/news-release/2024/08/07/2926263/0/en/Giftster-Announces-the-All-New-Android-Phone-Tablet-App-for-Sharing-Gift-Wish-Lists-Among-Family.html",
    ],
    checked: november30,
  },
  {
    name: "Moonsift",
    what: "A wishlist from any store, with price drop alerts and registries",
    price: "Free; the site sells Moonsift Pro",
    android: true,
    rating: "4.8 (2.4k ratings)",
    has: ["lists"],
    sources: [
      "https://apps.apple.com/us/app/id1609475671",
      "https://moonsift.com",
      "https://play.google.com/store/apps/details?id=com.moonsift.wish.list.maker.christmas.birthday.baby.shopping.gift.list",
    ],
    checked: november30,
  },
  {
    name: "LiveIn",
    what: "A camera that sends photos straight to your friends' Home Screens",
    price: "Free; the store page lists no in-app purchases",
    android: false,
    rating: "4.7 (30k ratings)",
    has: ["widgets"],
    sources: ["https://apps.apple.com/us/app/id1606780589"],
    checked: november30,
  },
  {
    name: "Paint Love",
    what: "Draw together in real time on a couple's Lock Screen widget, over a photo",
    price: "Free; Premium $1.99 or $19.00, Remove Ads $2.99",
    android: false,
    rating: "4.5 (1.1k ratings)",
    has: ["widgets", "drawing"],
    sources: ["https://apps.apple.com/us/app/paint-love-widget-for-couple/id6463862890"],
    checked: november30,
  },
  {
    name: "GamePigeon",
    what: "24 turn-based games inside iMessage: 8-Ball, Mini Golf, Word Hunt, Anagrams and more",
    price: "Free; GamePigeon+ $4.99, game packs $1.99 to $4.99",
    android: false,
    rating: "4.0 (235k ratings)",
    has: ["games"],
    sources: ["https://apps.apple.com/us/app/id1124197642"],
    checked: december30,
  },
  {
    name: "Couple Game",
    what: "Couple quizzes where you both answer, then guess each other's answers, plus conversation cards",
    price: "Free; $39.99 a year, $4.99 to $10.99 a month, packs from $1.99",
    android: false,
    rating: "4.5 (5.7k ratings)",
    has: ["games", "chat"],
    sources: ["https://apps.apple.com/us/app/id1391022038"],
    checked: december30,
  },
  {
    name: "Plato",
    what: "About 50 multiplayer games in a chat app: cards, pool, darts, Werewolf and more",
    price: "Free; coins and extras $0.99 to $99.99",
    android: true,
    rating: "4.7 (290k ratings)",
    has: ["games", "chat"],
    sources: [
      "https://apps.apple.com/us/app/id1054747306",
      "https://platoapp.com",
      "https://play.google.com/store/apps/details?id=com.plato.android",
    ],
    checked: december30,
  },
  {
    name: "My Love",
    what: "A relationship counter that marks anniversaries like the 333rd day or the 50th month",
    price: "Free; My Love Pro $0.99 adds the Home Screen widget",
    android: false,
    rating: "4.8 (1.1M ratings)",
    has: ["widgets", "calendar"],
    sources: ["https://apps.apple.com/us/app/my-love-relationship-counter/id409609608"],
    checked: december1,
  },
  {
    name: "Love Days",
    what: "A relationship counter with photo widgets, anniversaries and reminders",
    price: "Free with ads; Remove advertisements $6.99",
    android: false,
    rating: "4.7 (1.1k ratings)",
    has: ["widgets", "calendar"],
    sources: ["https://apps.apple.com/us/app/love-days-counter-for-couples/id1467362455"],
    checked: december1,
  },
  {
    name: "Been Together",
    what: "A couple D-day counter with reminders for your 100th day and anniversaries",
    price: "Free with ads; Premium $1.99, themes $1.99 to $3.99",
    android: false,
    rating: "4.2 (926 ratings)",
    has: ["calendar"],
    sources: ["https://apps.apple.com/us/app/been-together-ad/id539392422"],
    checked: december1,
  },
  {
    name: "Memories",
    what: "A love days counter with milestones, Home Screen and Lock Screen widgets",
    price: "Free; VIP $2.99 a month or $14.99 for life, coins and extras $0.49 to $6.99",
    android: false,
    rating: "4.6 (856 ratings)",
    has: ["widgets", "calendar"],
    sources: ["https://apps.apple.com/us/app/memories-my-love-days-counter/id1542797267"],
    checked: december1,
  },
  {
    name: "Love Widget",
    what: "A Home Screen widget that counts your days together, with anniversary reminders",
    price: "Free; the store page lists no in-app purchases",
    android: false,
    rating: "4.7 (39 ratings)",
    has: ["widgets", "calendar"],
    sources: ["https://apps.apple.com/us/app/love-widget-couple-countdown/id6673889893"],
    checked: december1,
  },
  {
    name: "CoupleLink",
    what: "A love counter with a shared journal, mood tracker and pet for two",
    price: "Free; Premium $2.99 a month, $9.99 for 6 months or $14.99 a year",
    android: false,
    rating: "4.3 (21 ratings)",
    has: ["widgets", "calendar", "pet"],
    sources: ["https://apps.apple.com/us/app/couple-love-counter-widget/id1606367028"],
    checked: december1,
  },
  {
    name: "Twosies",
    what: "A nightly card where you answer for yourself, guess your partner's answer and reveal together, plus date idea swipes",
    price:
      "Free; Premium $29.99 a year, $4.99 a month or $79.99 lifetime, one purchase covers both",
    android: true,
    rating: "5.0 (1 rating)",
    has: ["questions", "games", "dates", "lists", "chat"],
    sources: [
      "https://apps.apple.com/us/app/id6812375371",
      "https://twosies.app",
      "https://play.google.com/store/apps/details?id=app.twosies.mobile",
    ],
    checked: december13,
  },
  {
    name: "Lovio",
    what: "A couples app with widgets, doodles, games, a daily question and date ideas you swipe separately",
    price: "Free; Premium $39.99 a year for two or $11.99 a month, plus streak restores",
    android: true,
    rating: "4.6 (510 ratings)",
    has: ["questions", "games", "widgets", "drawing", "calendar", "dates", "lists", "chat"],
    sources: [
      "https://apps.apple.com/us/app/id6743631737",
      "https://getlovio.app",
      "https://play.google.com/store/apps/details?id=com.fourplex.lovio",
    ],
    checked: december13,
  },
  {
    name: "Tink",
    what: "You both swipe food and activity decks, then get three plans at real places with booking links",
    price: "Free; no in-app purchases listed",
    android: true,
    rating: "New, no ratings yet",
    has: ["dates", "chat"],
    sources: [
      "https://apps.apple.com/us/app/id6813415518",
      "https://tinkdate.com",
      "https://play.google.com/store/apps/details?id=com.tinkdate.tink",
    ],
    checked: december13,
  },
  {
    name: "Note Widget - Love Drawing",
    what: "Text, picture, video and drawing widgets for a partner or several friends",
    price: "Free; $2.99 a week, $4.99 a month, $14.99 a year or $4.99 for life",
    android: false,
    rating: "4.6 (12k ratings)",
    has: ["widgets", "drawing"],
    sources: ["https://apps.apple.com/us/app/id1608348687"],
    checked: december30,
  },
  {
    name: "lovelee",
    what: "Letters, doodles and photos on your partner's Home Screen, with a daily question and games",
    price: "Free; pro $4.99 a week, $7.99 a month, $24.99 a year or $39.99 for life",
    android: true,
    rating: "4.6 (964 ratings)",
    has: ["questions", "games", "widgets", "drawing", "pet"],
    sources: [
      "https://apps.apple.com/us/app/id6754182711",
      "https://www.lovelee-app.com",
      "https://play.google.com/store/apps/details?id=com.lovelee_app",
    ],
    checked: december30,
  },
  {
    name: "Loveya",
    what: "Handwritten notes that replay stroke by stroke, with mood, distance and countdown widgets",
    price: "Free; Premium $9.99 a month or $29.99 a year",
    android: false,
    rating: "4.9 (25 ratings)",
    has: ["widgets", "drawing", "calendar"],
    sources: ["https://apps.apple.com/us/app/id6758742897"],
    checked: december30,
  },
  {
    name: "Love Notes Widget by PumPum",
    what: "Short typed notes in a widget on your partner's Home Screen or Lock Screen",
    price: "Free; the store page lists no in-app purchases",
    android: false,
    rating: "5.0 (1 rating)",
    has: ["widgets"],
    sources: ["https://apps.apple.com/us/app/id6741867482"],
    checked: december30,
  },
  {
    name: "LoveSketch",
    what: "Drawn notes sent to a Home Screen widget in three sizes",
    price: "Free for 1 canvas and 2 sends a day; Premium $2.99 to $6.99 a week or $24.99 a year",
    android: false,
    rating: "No ratings yet",
    has: ["widgets", "drawing"],
    sources: ["https://apps.apple.com/us/app/id6754363538"],
    checked: december30,
  },
  {
    name: "Words With Friends",
    what: "A turn-based crossword-style word game, with a friend or a matched opponent",
    price:
      "Free with ads; Ad Free Bundle $9.99, coins $0.99 to $49.99, season pass $9.99 to $12.99",
    android: true,
    rating: "4.6 (755k ratings)",
    has: ["games"],
    sources: [
      "https://apps.apple.com/us/app/id1196764367",
      "https://play.google.com/store/apps/details?id=com.zynga.words3",
    ],
    checked: december30,
  },
  {
    name: "Couppy",
    what: "More than 50 two-player games on one phone, or live on two phones with a room code",
    price: "Free; $4.99 a week or a month, $14.99 to $59.99 a year, $19.99 to $39.99 for life",
    android: false,
    rating: "2.8 (13 ratings)",
    has: ["games"],
    sources: ["https://apps.apple.com/us/app/id6756029328"],
    checked: december30,
  },
];

export type Alternative = {
  slug: string;
  app: string;
  title: string;
  description: string;
  // One sentence for llms.txt and the footer.
  summary: string;
  h1: string;
  lead: string;
  // Where the other app is the better pick: said plainly, so the page is useful either way.
  theyFit: string[];
  oursFit: string[];
  questions: { question: string; answer: string }[];
  // More apps for the side-by-side table, by name from `apps` or `nearby`.
  others?: string[];
};

export const alternatives: Alternative[] = [
  {
    slug: "paired-alternative",
    app: "Paired",
    others: ["Agapé", "Lovewick", "Flamme", "Gottman Card Decks"],
    title: "Free Paired alternatives: 5 apps like Paired compared",
    description:
      "Free alternatives to Paired: Ourio and Gottman Card Decks have nothing to buy; Agapé, Lovewick and Flamme have free tiers. Prices side by side.",
    summary:
      "Free Paired alternatives compared: Ourio, Gottman Card Decks, Agapé, Lovewick and Flamme.",
    h1: "Free Paired alternatives, side by side.",
    lead: "Two Paired alternatives are free with nothing to buy: Gottman Card Decks for conversation prompts and Ourio for daily questions as a game. The best one depends on what you used Paired for. For one question a day, Agapé (Premium from $19.99 a year) or Lovewick (Plus $29.99 a year). For free research-based prompts, Gottman Card Decks. For quizzes with an AI coach, Flamme. For games, a shared cat and Lock Screen drawings with no subscription, Ourio.",
    theyFit: [
      "You want relationship coaching: Paired has guided journeys and topics to work through.",
      "One of you uses Android. Paired, Agapé, Lovewick, Flamme and Gottman Card Decks run on both; Ourio is iPhone-only for now.",
      "You want deep conversation prompts every day rather than a playful quiz.",
    ],
    oursFit: [
      "You don't want a subscription. Everything in Ourio is free for both of you.",
      "You want small things to do for each other: a doodle on their Lock Screen, a cat to look after, a streak to keep lit.",
      "You want planning too: date night ideas you swipe together, wishlists, shared lists and countdowns.",
    ],
    questions: [
      {
        question: "What are the best Paired alternatives?",
        answer:
          "Agapé and Lovewick for one question a day, Gottman Card Decks for free prompts from The Gottman Institute, Flamme for quizzes with an AI coach, and Ourio for free games, a shared cat and Lock Screen drawings.",
      },
      {
        question: "Is there a free app like Paired?",
        answer:
          "Yes. Gottman Card Decks is free, and Ourio has daily questions (Who knows who, five a day) and games for couples, free with no subscription. Agapé, Lovewick and Flamme are free to download with a paid tier.",
      },
      {
        question: "How much do Paired alternatives cost?",
        answer:
          "Paired Premium is from $39.99 a year. Agapé Premium is from $19.99 a year, Lovewick Plus $29.99 a year, Flamme Premium $44.49 to $44.99 a year. Gottman Card Decks and Ourio are free.",
      },
      {
        question: "Does Ourio have daily questions like Paired?",
        answer:
          "Yes, as a game: each day five multiple-choice questions about one of you, from 150; the other guesses, and the answers open together.",
      },
      {
        question: "Can I use Ourio and Paired together?",
        answer:
          "Yes. They don't overlap much: Paired for conversations, Ourio for the small daily things.",
      },
    ],
  },
  {
    slug: "locket-widget-alternative",
    app: "Locket Widget",
    others: ["noteit", "LiveIn", "Widgetable", "Couple Joy", "Cozy Couples"],
    title: "Locket Widget alternatives for couples: 6 apps compared",
    description:
      "Locket Widget alternatives for couples: LiveIn for photos; noteit, Widgetable and Ourio for drawings and notes; Couple Joy and Cozy Couples for mood.",
    summary:
      "Locket Widget alternatives for couples compared: Ourio, noteit, LiveIn, Widgetable, Couple Joy and Cozy Couples.",
    h1: "Locket Widget alternatives for couples.",
    lead: "The best Locket Widget alternative for couples depends on what you want on each other's screen. For photos, LiveIn works like Locket. For drawings and notes, noteit, Widgetable and Ourio; in Ourio they arrive on your partner's Lock Screen, free with no subscription. Couple Joy adds mood and the distance between you; Cozy Couples has mood sharing, love notes and a virtual pet.",
    theyFit: [
      "You want to share photos with a group of close friends, not one partner.",
      "You want a quick camera-first app; Locket is built around snapping a photo.",
      "One of you uses Android.",
    ],
    oursFit: [
      "It's for the two of you: a pair is exactly two people, with nothing public.",
      "You'd rather draw or write than snap: drawings and notes land in Lock Screen widgets.",
      "You want more than photos: mood, a shared cat, countdowns, games and lists.",
    ],
    questions: [
      {
        question: "Is there a Locket-style widget app for couples?",
        answer:
          "Yes. Ourio's Drawing and Note widgets show your partner's latest drawing or note on your Lock Screen or Home Screen, and Moments keeps your photos as polaroids.",
      },
      {
        question: "What are the alternatives to Locket for couples?",
        answer:
          "Ourio for drawings and notes on your partner's Lock Screen and a shared cat, noteit for live notes, pictures and drawings on their Home Screen, LiveIn for photos straight to their Home Screen, Couple Joy for widgets with mood and distance, Widgetable for widgets and pets with friends and a partner, and Cozy Couples for mood, love notes and a virtual pet. Prices are in the table above.",
      },
      {
        question: "Can I send photos to my partner's widget with Ourio?",
        answer:
          "Use a photo as the background of a Lock Screen drawing, or show one of your Moments in the Block widget on the Home Screen.",
      },
      {
        question: "Is Ourio free?",
        answer: "Yes. No subscription, no in-app purchases and no ads.",
      },
    ],
  },
  {
    slug: "widgetable-alternative",
    app: "Widgetable",
    others: ["Getwid", "PebWorld"],
    title: "Widgetable alternative for couples: shared pet · Ourio",
    description:
      "A Widgetable alternative for couples: raise one shared cat, send Lock Screen drawings, add mood and countdown widgets. No subscription, no paid pets or food.",
    summary: "Ourio vs Widgetable: a shared pet and widgets with nothing for sale.",
    h1: "A Widgetable alternative without the paywall.",
    lead: "Widgetable has shared widgets, doodles and pets for friends and couples; Widgetable Premium costs $19.99 a year, and pet eggs and food are sold too. Ourio is a free alternative for couples: one shared cat, Lock Screen drawings, mood, notes and countdown widgets, with no subscription and nothing for sale. Getwid sends a widget you design to a friend's Home Screen; PebWorld is a tiny companion for one person.",
    theyFit: [
      "You want widgets with friends as well as a partner.",
      "You want many widget styles and pets to collect.",
      "One of you uses Android.",
    ],
    oursFit: [
      "Nothing to buy: Mochi's food, treats and furniture come from coins you earn together.",
      "One cat and one cozy room you share, not a collection.",
      "Games, date night ideas, wishlists and a shared calendar in the same app.",
    ],
    questions: [
      {
        question: "Is there a free couples pet app like Widgetable?",
        answer:
          "Yes. In Ourio you raise one cat, Mochi, together on two iPhones, with no subscription and no paid food or pets.",
      },
      {
        question: "What are other apps like Widgetable?",
        answer:
          "Getwid lets you design a widget and send it to a friend's Home Screen, free. PebWorld is a pet that grows its own memories, for one person. Ourio is for two: one shared cat, Lock Screen drawings and countdowns, free.",
      },
      {
        question: "Does Ourio have a distance widget?",
        answer:
          "No. Ourio never uses your location. Its widgets show drawings, notes, mood, days together and countdowns.",
      },
      {
        question: "Does Ourio work with friends?",
        answer: "No. Ourio pairs exactly two people and is made for couples.",
      },
    ],
  },
  {
    slug: "couple-joy-alternative",
    app: "Couple Joy",
    title: "Couple Joy alternative: a free couples app, no premium · Ourio",
    description:
      "A free Couple Joy alternative: Ourio is an iPhone couples app with widgets, daily questions, games, a shared cat and Lock Screen drawings. No subscription.",
    summary:
      "Ourio vs Couple Joy: widgets, questions and games for two, free with no premium tier.",
    h1: "A Couple Joy alternative with nothing to unlock.",
    lead: "Couple Joy has couple widgets, mood, a distance tracker, daily questions and games, with Couple Joy Premium from $12.99 to $39.99 and paid streak repairs. Ourio is a free alternative for iPhone: widgets, five daily questions, four games, a love streak you can restore for free, a shared cat and drawings on your partner's Lock Screen, with no premium tier.",
    theyFit: [
      "You want to see how far apart you are: Couple Joy has a distance tracker. Ourio never uses your location.",
      "You want to chat about your answers inside the app; Ourio has no chat.",
      "One of you uses Android. Couple Joy runs on both; Ourio is iPhone-only for now.",
    ],
    oursFit: [
      "You don't want to pay to unlock anything: every Ourio feature is free for both of you.",
      "You'd rather draw than type: drawings and notes land on your partner's Lock Screen.",
      "You want a planner too: date night ideas you swipe together, wishlists, shared lists and countdowns.",
    ],
    questions: [
      {
        question: "Is there a free alternative to Couple Joy?",
        answer:
          "Yes. Ourio has couple widgets, daily questions, games, a love streak and countdowns, free for both partners with no subscription and no in-app purchases.",
      },
      {
        question: "Does Ourio have a streak like Couple Joy?",
        answer:
          "Yes. The love streak grows each day either of you does something together, and a broken streak of 3 days or more can be restored once every 30 days, at no cost.",
      },
      {
        question: "Does Ourio track the distance between us?",
        answer:
          "No. Ourio never asks for your location. For long distance it has drawings, notes, a shared cat and a countdown to your next visit.",
      },
    ],
  },
  {
    slug: "candle-alternative",
    app: "Candle",
    title: "Candle app alternative: a free couples app for iPhone · Ourio",
    description:
      "Looking for a free alternative to the Candle couples app? Ourio has daily questions, games, date ideas, a shared cat and Lock Screen drawings. No subscription.",
    summary: "Ourio vs Candle: daily questions, games and date ideas without a subscription.",
    h1: "A Candle alternative that stays free.",
    lead: "Candle is a couples app of one-minute daily rituals: questions, photo prompts, games, local date ideas and a shared pet, Ember, with photo and streak widgets. A year of Candle Premium costs $39.99 to $49.99. Ourio is a free alternative for iPhone: five daily questions in Who knows who, Draw & guess, 150 date ideas you swipe together, a shared cat and drawings on your partner's Lock Screen. The same year costs nothing.",
    theyFit: [
      "You want a daily photo prompt, BeReal-style, for the two of you.",
      "You want date ideas near you: Candle suggests local ones each week. Ourio's ideas don't use your location.",
      "One of you uses Android. Candle runs on both; Ourio is iPhone-only for now.",
    ],
    oursFit: [
      "You don't want a subscription. Everything in Ourio is free for both of you.",
      "You want to draw on your partner's Lock Screen: your drawings and notes land in their widgets.",
      "You want to plan, not only talk: wishlists, shared lists, a shared calendar and countdowns.",
    ],
    questions: [
      {
        question: "Is there a free app like Candle?",
        answer:
          "Yes. Ourio has daily questions, couples games and date ideas, free with no subscription and no in-app purchases.",
      },
      {
        question: "Does Ourio have daily questions like Candle?",
        answer:
          "Yes, as a game: each day five multiple-choice questions about one of you, from 150; the other guesses, and the answers open together. All 150 are on our list of questions to ask your partner.",
      },
      {
        question: "Does Ourio have date ideas?",
        answer:
          "Yes. Date night has 150 ideas for home, going out, outdoors and long distance. You each swipe on your own phone, and when you both love one, it's a match.",
      },
    ],
  },
  {
    slug: "between-alternative",
    app: "Between",
    title: "Between app alternative: a free couples app for iPhone · Ourio",
    description:
      "A Between alternative for iPhone: Ourio has a shared calendar, countdowns, Lock Screen drawings, games and a shared cat. Free, no ads, no subscription.",
    summary:
      "Ourio vs Between: a shared calendar and countdowns plus games and a cat, with no ads.",
    h1: "A Between alternative that plays, not chats.",
    lead: "Between is a private messenger for couples with a shared calendar and memories; it is free with ads, and Between Plus costs from $13.99 a year. Ourio is a free alternative for iPhone without ads: a shared calendar, days together and countdowns, plus drawings on your partner's Lock Screen, daily games and a cat you raise together. It has no chat: you keep talking where you already do.",
    theyFit: [
      "You want a separate, private chat just for the two of you; Ourio has no chat.",
      "You want to keep years of photos and messages in one couples app.",
      "One of you uses Android. Between runs on both; Ourio is iPhone-only for now.",
    ],
    oursFit: [
      "You already text all day and want something to do together instead: games, a shared cat, date ideas.",
      "You don't want ads or a subscription. Everything in Ourio is free for both of you.",
      "You want your partner on your Lock Screen: their drawings, notes, mood and your days together.",
    ],
    questions: [
      {
        question: "Is there a free app like Between with no ads?",
        answer:
          "Yes. Ourio has a shared calendar, days together and countdowns, free for both partners with no ads, no subscription and no in-app purchases. It has no chat.",
      },
      {
        question: "Does Ourio have a shared calendar like Between?",
        answer:
          "Yes. Ourio's calendar holds both your plans, anniversaries and countdowns, and the Lock Screen widget shows days together or the days to your next date.",
      },
      {
        question: "Can I message my partner in Ourio?",
        answer:
          "Not as a chat. You can pin a note or a drawing to their Lock Screen, share your mood and send Moments, photos that arrive as polaroids.",
      },
    ],
  },
  {
    slug: "agape-alternative",
    app: "Agapé",
    title: "Agapé alternative: daily couples questions as a free game · Ourio",
    description:
      "An Agapé alternative: Ourio turns daily couples questions into a guessing game, with a shared cat and Lock Screen drawings. Free, no subscription.",
    summary: "Ourio vs Agapé: daily questions as a guessing game, free with no premium.",
    h1: "An Agapé alternative where questions are a game.",
    lead: "Agapé sends one personalized question a day to partners, friends and family; Premium costs from $19.99 a year. Ourio is a free alternative for couples on iPhone: each day one of you answers five questions about yourself, the other guesses, and the answers open together. Around it there is a shared cat, drawings on your partner's Lock Screen and a planner for two.",
    theyFit: [
      "You want open, written answers and longer reflections; Ourio's questions have four answers to pick from.",
      "You want daily questions with friends or family too; Ourio pairs exactly two people.",
      "One of you uses Android. Agapé runs on both; Ourio is iPhone-only for now.",
    ],
    oursFit: [
      "You'd like daily questions to feel like a game: guess, score, see who knows who.",
      "You don't want a subscription. Everything in Ourio is free for both of you.",
      "You want more than one question: a cat to look after, Draw & guess, date ideas and shared lists.",
    ],
    questions: [
      {
        question: "Is there a free app like Agapé?",
        answer:
          "Yes. Ourio's Who knows who asks five questions a day from 150 and is free with no subscription. All 150 are on our list of questions to ask your partner.",
      },
      {
        question: "How do Ourio's daily questions work?",
        answer:
          "Each day one of you answers five multiple-choice questions about yourself; the other guesses, and the answers open together once you have both played.",
      },
      {
        question: "Does Ourio work for long distance?",
        answer:
          "Yes. Everything works across two iPhones anywhere: the daily game, drawings on each other's Lock Screens, the shared cat and a countdown to your next visit.",
      },
    ],
  },
  {
    slug: "evergreen-alternative",
    app: "Evergreen",
    title: "Evergreen app alternative: a free, playful couples app · Ourio",
    description:
      "An Evergreen alternative: Ourio has daily questions, couples games, date ideas, a shared cat and Lock Screen drawings. Free, no subscription.",
    summary: "Ourio vs Evergreen: daily questions and games for fun, free with no subscription.",
    h1: "An Evergreen alternative that keeps it light.",
    lead: "Evergreen is a relationship growth app: daily questions, quizzes and lessons from relationship experts, with unlimited access sold from $9.99 to $69.99. Ourio is a free alternative for iPhone that is about fun more than growth: a daily guessing game, Draw & guess, 150 date ideas you swipe together, a shared cat and drawings on your partner's Lock Screen.",
    theyFit: [
      "You want to work on your relationship: lessons on communication, conflict, trust and money.",
      "You want to track your progress as a couple with check-ins.",
      "One of you uses Android. Evergreen runs on both; Ourio is iPhone-only for now.",
    ],
    oursFit: [
      "You want a few minutes of play a day rather than homework.",
      "You don't want a subscription. Everything in Ourio is free for both of you.",
      "You want to plan, too: date ideas, wishlists, shared lists, a calendar and countdowns.",
    ],
    questions: [
      {
        question: "Is there a free alternative to Evergreen?",
        answer:
          "Yes. Ourio has daily questions and couples games, free for both partners with no subscription. It has no expert lessons.",
      },
      {
        question: "Does Ourio have a streak?",
        answer:
          "Yes. The love streak grows each day either of you does something together, and a broken streak of 3 days or more can be restored once every 30 days, at no cost.",
      },
      {
        question: "Can we use Ourio and Evergreen together?",
        answer:
          "Yes. Evergreen for working on the relationship, Ourio for the small daily things: a doodle, the cat, tonight's date.",
      },
    ],
  },
  {
    slug: "pengu-alternative",
    app: "Pengu",
    title: "Pengu alternative: a shared pet app for couples, free · Ourio",
    description:
      "A Pengu alternative for couples: raise one shared cat on two iPhones, send Lock Screen drawings and play daily games. Free, no subscription, no Pengu Pass.",
    summary: "Ourio vs Pengu: a shared cat for two with nothing to buy.",
    h1: "A Pengu alternative with a cat you share.",
    lead: "Pengu, in the Friends app, is a shared AI pet you raise with a partner or a close friend; Pengu Pass costs from $4.99, or $69.99 a year for partners. Ourio is a free alternative made for couples: one cat, Mochi, that you both pet, feed and play with in a shared room, plus drawings on your partner's Lock Screen, games and a planner. Nothing is for sale.",
    theyFit: [
      "You want an AI pet that talks back and learns your routines.",
      "You want to raise a pet with a friend or sibling, not a partner.",
      "You want companions for focus and self-care too, as Friends has Bao and Mellow.",
    ],
    oursFit: [
      "It's made for couples: a pair is exactly two people.",
      "Nothing to buy: food, treats and furniture come from coins you earn together.",
      "The pet is one part: Lock Screen drawings, games, date ideas, wishlists and countdowns are in the same app.",
    ],
    questions: [
      {
        question: "Is there a free couples pet app like Pengu?",
        answer:
          "Yes. In Ourio you raise one cat, Mochi, together on two iPhones, with no subscription, no pass and no in-app purchases.",
      },
      {
        question: "Is Ourio's cat an AI?",
        answer:
          "No. Mochi doesn't chat. She lives in your shared room, reacts when either of you pets, feeds or plays with her, and shows up in your widgets.",
      },
      {
        question: "Does the cat die if we forget her?",
        answer:
          "No. Mochi never gets sick, runs away or dies. Her needs go down slowly, and nothing is lost if you miss a day.",
      },
    ],
  },
  {
    slug: "noteit-alternative",
    app: "noteit",
    others: ["Locket Widget", "Widgetable"],
    title: "noteit alternative for couples: drawing widgets with no subscription · Ourio",
    description:
      "A free noteit alternative for couples on iPhone: draw on your partner's Lock Screen, send notes to their widget and share a cat. No subscription.",
    summary: "Ourio vs noteit: drawings and notes on your partner's widgets, with nothing to buy.",
    h1: "A noteit alternative made for couples.",
    lead: "noteit puts notes, photos and drawings from your partner or best friend on your Home Screen; it's free, with a Diamond subscription from $1.99 to $7.99 and streak repairs from $2.99 to $6.99 on the US App Store. Ourio is a free alternative for couples on iPhone: you draw on a canvas that shows your partner's Lock Screen, and the drawing lands in their Drawing widget on the Lock Screen or Home Screen. There's no subscription, and a broken love streak can be restored once a month for free.",
    theyFit: [
      "You want to send notes to best friends too, not only a partner.",
      "One of you uses Android: noteit is on Google Play, Ourio is iPhone-only.",
      "You want to send a photo as well as a drawing.",
    ],
    oursFit: [
      "It's made for two: drawings, notes and your mood go to one partner.",
      "Nothing to buy: no Diamond subscription, and a broken streak comes back once a month for free.",
      "The widget is one part: a shared cat, two daily games, 150 date ideas, lists and countdowns are in the same app.",
    ],
    questions: [
      {
        question: "Is there a free app like noteit for couples?",
        answer:
          "Yes. Ourio is free, with no subscription and no in-app purchases. You draw on a canvas that shows your partner's Lock Screen, and the drawing appears in their Drawing widget; notes go to a widget too.",
      },
      {
        question: "Does noteit cost money?",
        answer:
          "noteit is free to download. On December 13, 2026 the US App Store listed a Diamond subscription at $1.99 to $7.99, a gift Diamond subscription at $4.99 and Streak Repair at $2.99 to $6.99.",
      },
      {
        question: "Can Ourio draw on my partner's Lock Screen?",
        answer:
          "Yes. Your drawing shows in Ourio's Drawing widget, which your partner adds to their Lock Screen or Home Screen once. When you send one, they get a notification.",
      },
      {
        question: "Is Ourio on Android?",
        answer: "Not yet. Ourio is iPhone-only for now; noteit runs on iPhone and Android.",
      },
    ],
  },
  {
    slug: "cozy-couples-alternative",
    app: "Cozy Couples",
    others: ["SumOne", "Pengu"],
    title: "Cozy Couples alternative: a free couples app with a shared pet · Ourio",
    description:
      "A free Cozy Couples alternative for iPhone: a shared cat in a room you decorate, mood and notes on widgets, daily games and date ideas. No paywall.",
    summary:
      "Ourio vs Cozy Couples: a shared pet, mood and daily games for two, with no Plus tier.",
    h1: "A Cozy Couples alternative with nothing to buy.",
    lead: "Cozy Couples is a couples app with mood sharing, love notes, daily questions, games and a virtual cat or dog in a home you decorate; Cozy Couples Plus lists at $4.99 to $39.99 on the US App Store, with stars and streak repairs sold separately. Ourio is a free alternative for iPhone: one cat, Mochi, in a room you decorate together, your mood and notes on each other's widgets, two daily games and 150 date ideas, with no subscription and no in-app purchases.",
    theyFit: [
      "You want daily questions to talk about; Ourio's daily round is a guessing game, not open questions.",
      "You'd rather have a dog, or a bonsai you grow together, than a cat.",
      "One of you uses Android.",
    ],
    oursFit: [
      "Nothing is behind a paywall: no Plus tier, no stars to buy, and your notes and photos stay open.",
      "Furniture and treats come from coins you earn together, not a store.",
      "Drawings on your partner's Lock Screen, shared lists, wishlists and countdowns are in the same app.",
    ],
    questions: [
      {
        question: "Is Cozy Couples free?",
        answer:
          "Cozy Couples is free to download. On December 13, 2026 the US App Store listed Cozy Couples Plus at $4.99 to $39.99, stars from $2.99 to $9.99 and a streak repair at $1.99.",
      },
      {
        question: "Is there a free app like Cozy Couples?",
        answer:
          "Ourio is free, with no subscription and no in-app purchases. You raise one cat together in a shared room, set your mood from a widget, send notes and drawings, and play Who knows who and Draw & guess.",
      },
      {
        question: "Does Ourio have a pet like Cozy Couples?",
        answer:
          "Yes, a cat named Mochi who lives on both your iPhones. Either of you can feed, play with, brush or pet her, and she never gets sick when you're busy.",
      },
      {
        question: "Is Ourio on Android?",
        answer: "Not yet. Ourio is iPhone-only for now; Cozy Couples runs on iPhone and Android.",
      },
    ],
  },
  {
    slug: "pokipet-alternative",
    app: "Pokipet",
    others: ["SumOne", "Cozy Couples", "Pengu"],
    title: "Pokipet alternative for couples: a shared pet with no ads · Ourio",
    description:
      "A Pokipet alternative for couples: one shared cat for exactly two people, no ads, no Pet pass, no coins to buy. Ourio, SumOne, Cozy Couples and Pengu compared.",
    summary: "Ourio vs Pokipet: a shared pet for two with no ads and nothing to buy.",
    h1: "A Pokipet alternative made for two.",
    lead: "Pokipet lets a group of friends, family or a partner raise one cat or dog, with match puzzles and a chat; it's free to play, with a Pet pass at $9.99 and coin bags and packs from $0.99 on the US App Store, and Google Play lists ads. Ourio is a free alternative for couples on iPhone: one cat, Mochi, shared by exactly two people, with no ads, no pass and no in-app purchases. Mochi never gets sick, so there's nothing to cure.",
    theyFit: [
      "You want to raise a pet with a group: friends, family or co-workers.",
      "You want a dog, or match puzzles and leaderboards.",
      "One of you uses Android.",
    ],
    oursFit: [
      "It's made for couples: a pair is exactly two people.",
      "No ads and nothing to buy: food, treats and furniture come from coins you earn together.",
      "The pet is one part: Lock Screen drawings, widgets, two daily games, date ideas, lists and countdowns are in the same app.",
    ],
    questions: [
      {
        question: "Is Pokipet good for couples?",
        answer:
          "Pokipet works for a couple, but it's made for groups too: friends, family or co-workers raise one pet together. For a pet shared by exactly two people, Ourio, SumOne, Cozy Couples and Pengu are built for a couple.",
      },
      {
        question: "Does Pokipet have ads?",
        answer: "Google Play lists ads for Pokipet. Ourio has no ads.",
      },
      {
        question: "Does the pet get sick in Ourio?",
        answer:
          "No. Mochi never gets sick when you're busy. Her needs go down slowly, and either of you can feed, play with or pet her.",
      },
      {
        question: "Is Ourio on Android?",
        answer: "Not yet. Ourio is iPhone-only for now; Pokipet runs on iPhone and Android.",
      },
    ],
  },
  {
    slug: "lovewick-alternative",
    app: "Lovewick",
    others: ["Paired", "Agapé", "Candle"],
    title: "Lovewick alternatives: Ourio, Paired, Agapé and Candle compared",
    description:
      "Lovewick alternatives for couples: Ourio (free), Paired, Agapé and Candle. Lovewick Plus is $29.99 a year; compare questions, date ideas and widgets.",
    summary: "Lovewick alternatives compared: Ourio, Paired, Agapé and Candle.",
    h1: "Lovewick alternatives, side by side.",
    lead: "Lovewick is a relationship tracker with 1,000+ free couples questions, 750+ date ideas, wishlists and a memory timeline; Lovewick Plus, for premium question sets and no daily question limit, is $29.99 a year, $14.99 a quarter or $9.99 a month on the US App Store. Ourio is a free alternative for iPhone with no subscription: 150 date ideas you both swipe and match on, a daily guessing game, shared wishlists and countdowns, plus a cat you raise together and drawings on your partner's Lock Screen.",
    theyFit: [
      "You want a big deck of conversation questions: Lovewick has 1,000+ free, in card decks rather than one question a day.",
      "You want notes on your partner's likes and a timeline of memories with photos.",
      "One of you uses Android.",
    ],
    oursFit: [
      "No subscription and no daily limit: everything in Ourio is free.",
      "You both swipe date ideas, and only the ones you both love show up as matches.",
      "Something to do every day: a shared cat, four games, widgets and a love streak.",
    ],
    questions: [
      {
        question: "Is Lovewick free?",
        answer:
          "Lovewick is free with a daily question limit. On December 13, 2026 Lovewick Plus was $29.99 a year, $14.99 a quarter or $9.99 a month on the US App Store, for premium question sets and no daily limit.",
      },
      {
        question: "What is a free alternative to Lovewick?",
        answer:
          "Ourio is free, with no subscription and no in-app purchases: 150 date ideas you swipe together, a daily guessing game, shared wishlists and countdowns. For conversation questions, Paired and Agapé keep a daily question on their free plans.",
      },
      {
        question: "Does Ourio have date ideas like Lovewick?",
        answer:
          "Yes, 150, for home, going out and long distance. You each swipe on your own iPhone, and ideas you both love land in \u201cYou both loved these\u201d. Lovewick has more ideas, 750+, but no matching.",
      },
      {
        question: "Is Ourio on Android?",
        answer: "Not yet. Ourio is iPhone-only for now; Lovewick runs on iPhone and Android.",
      },
    ],
  },
  {
    slug: "cupla-alternative",
    app: "Cupla",
    title: "Is Cupla free? Cupla pricing and a free Cupla alternative · Ourio",
    description:
      "Cupla Premium costs $34.99 to $59.99 a year. Ourio is a free couples planner for iPhone with a shared calendar, lists and wishlists.",
    summary:
      "Ourio vs Cupla: a shared calendar, lists and wishlists for two, free with no premium tier.",
    h1: "Cupla pricing, and a free Cupla alternative.",
    lead: "Cupla is free to download, but the free plan shows your partner's events and to-dos only for a 30-day window around today; Premium, one subscription per couple, lists at $4.99 to $7.99 a month or $34.99 to $59.99 a year on the US App Store. Ourio is a free alternative for iPhone: a shared calendar with countdowns, shared lists, wishlists with secret gifting and 150 date ideas, plus a shared cat and drawings on your partner's Lock Screen. It has no paid tier.",
    theyFit: [
      "You want your Apple, Google or Outlook calendars in one shared view. Cupla syncs them; Ourio's calendar holds only the dates you add.",
      "You plan a busy week together: appointments, chores and to-dos with dates.",
      "You want an AI assistant, Cupla AI, built into the calendar.",
      "One of you uses Android.",
    ],
    oursFit: [
      "You want the planner free with no limits: no time window, no premium tier.",
      "You plan the fun dates more than the chores: birthdays, trips, anniversaries and date nights, each with a countdown.",
      "You'd like a little play in the same app: a shared cat, Lock Screen drawings and two daily games.",
    ],
    questions: [
      {
        question: "Is Cupla free?",
        answer:
          "Cupla is free to download, with unlimited plans, dates and wishlists on the free plan, but your partner's events and to-dos show only for a 30-day window around today and Cupla AI has usage limits. Premium removes the window, raises the AI limits and covers both partners.",
      },
      {
        question: "How much is Cupla Premium?",
        answer:
          "The US App Store listed Cupla's in-app purchases at $4.99, $5.99 and $7.99 a month, $34.99, $44.99 and $59.99 a year, and $39.99 for Cupla Plus on December 13, 2026. The store page doesn't say which price belongs to which plan, and Cupla's help center says prices vary by region. The annual plan starts with a 14-day free trial.",
      },
      {
        question: "Is there a free app like Cupla?",
        answer:
          "Yes. Ourio has a shared calendar with yearly repeats and countdowns, shared lists, wishlists and a date night planner, free for both partners with no subscription. It doesn't sync with Apple or Google Calendar.",
      },
      {
        question: "Does Ourio have widgets like Cupla?",
        answer:
          "Yes. The Us widget shows your days together or the next date on the Lock Screen, and the Block widget can show a countdown on the Home Screen.",
      },
    ],
  },
  {
    slug: "sumone-alternative",
    app: "SumOne",
    others: ["Pengu", "Cozy Couples"],
    title: "SumOne alternative: a free couples app with a shared pet · Ourio",
    description:
      "A SumOne alternative: Ourio has daily couple questions, a shared cat you raise together, Lock Screen drawings and games. Free, no subscription, no gems.",
    summary: "Ourio vs SumOne: daily questions and a shared pet, with nothing to buy.",
    h1: "A SumOne alternative with nothing to buy.",
    lead: "SumOne sends you and your partner one question a day, and answering it helps your EggMon pet grow and hatch; a subscription costs $5.99 a month or $29.99 a year, with gems and SumOne Gold sold on top. Ourio is a free alternative for iPhone: a daily game of five questions about one of you, a cat named Mochi you both look after in a shared room, and drawings on your partner's Lock Screen. Everything is free, with no gems.",
    theyFit: [
      "You want one open question a day to answer in your own words.",
      "You want an egg that hatches into a surprise; SumOne's pet grows from your answers.",
      "One of you uses Android.",
    ],
    oursFit: [
      "You want nothing to buy: no subscription, no gems, no pass. Coins come from playing together.",
      "You want to look after the pet yourselves: pet, feed and play with Mochi, and decorate her room.",
      "You want more than a question: Lock Screen drawings, Draw & guess, date ideas, wishlists and countdowns.",
    ],
    questions: [
      {
        question: "Is SumOne free?",
        answer:
          "SumOne is free to download. On the US App Store on November 30, 2026, it sold a subscription at $5.99 a month or $29.99 a year, SumOne Gold at $14.99 and gem packs from $1.99 to $11.99.",
      },
      {
        question: "What is a free app like SumOne?",
        answer:
          "Ourio has daily couple questions and a shared pet too, free for both partners. Its daily game Who knows who asks five multiple-choice questions about one of you, and the other guesses.",
      },
      {
        question: "What pet do you raise in Ourio?",
        answer:
          "A cat, Mochi, who lives in a room you decorate together. She never gets sick or dies if you miss a day.",
      },
      {
        question: "Is Ourio on Android?",
        answer: "Not yet. Ourio is iPhone-only for now; SumOne runs on iPhone and Android.",
      },
    ],
  },
  {
    slug: "couply-alternative",
    app: "Couply",
    others: ["Paired", "Lovewick", "Flamme"],
    title: "Couply alternatives and pricing: Ourio, Paired, Lovewick, Flamme",
    description:
      "Is Couply free? Couply Premium is $69.99 a year for two. Couply alternatives side by side: Ourio (free), Paired, Lovewick and Flamme, with prices and ratings.",
    summary: "Couply pricing and Couply alternatives compared: Ourio, Paired, Lovewick and Flamme.",
    h1: "Couply alternatives, and what Couply costs.",
    lead: "Couply is free to download, and its FAQ prices Couply Premium at $69.99 a year for you and your partner; the US App Store also lists $9.49, $14.99 and $70.99 options. The best Couply alternative depends on what you used it for: Paired (Premium from $39.99 a year) for daily questions and guided journeys, Lovewick (Plus $29.99 a year) for a question game and a relationship tracker, Flamme for quizzes with an AI coach. Ourio is free with nothing to buy: a daily question game, a shared cat and drawings on your partner's Lock Screen.",
    theyFit: [
      "You want personality quizzes: Couply has Love Language, Attachment Style, Myers-Briggs and Enneagram quizzes.",
      "You want courses on sex, intimacy and communication, and an AI coach for advice.",
      "You want date plans that sync to both of your calendars.",
      "One of you uses Android. Couply, Paired, Lovewick and Flamme run on both; Ourio is iPhone-only for now.",
    ],
    oursFit: [
      "You don't want a subscription. Everything in Ourio is free for both of you.",
      "You want something small to do together every day: a cat to look after, a doodle on their Lock Screen, a streak to keep lit.",
      "You want widgets: Ourio puts your partner's drawings, your days together and countdowns on the Lock Screen.",
    ],
    questions: [
      {
        question: "Is Couply free?",
        answer:
          "Couply is free to download and has a free tier. Couply Premium unlocks the rest; its FAQ gives $69.99 a year, covering both partners.",
      },
      {
        question: "How much is Couply Premium?",
        answer:
          "Couply's FAQ says $69.99 USD a year plus taxes for you and your partner, about $2.91 a month per person. On December 1, 2026 the US App Store listed Couply Premium at $9.49, $14.99, $69.99 and $70.99 without saying which plan each price is.",
      },
      {
        question: "What are the best Couply alternatives?",
        answer:
          "Paired for daily questions and guided journeys, Lovewick for a question game and a relationship tracker, Flamme for quizzes with an AI coach, and Ourio for free games, a shared cat and Lock Screen drawings.",
      },
      {
        question: "Is there a free app like Couply?",
        answer:
          "Ourio is free with no subscription: a daily game of five questions about one of you, couple games, date ideas and a shared calendar. It has no personality quizzes or courses.",
      },
      {
        question: "Does Couply have a widget?",
        answer:
          "Couply's App Store page and website don't mention one. Ourio has Lock Screen and Home Screen widgets for your partner's drawings, your days together and countdowns.",
      },
    ],
  },
];
