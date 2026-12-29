import { addDays } from "@billet/backend-metrics/funnel";
import { type AdminEventName, installEventName } from "./admin-event-labels.ts";

/** Events per name, detail and day, as the panel reads them. */
export interface DetailRow {
  readonly name: string;
  readonly detail: string;
  readonly day: string;
  readonly count: number;
  readonly total: number;
}

export interface TopDetail {
  readonly detail: string;
  readonly count: number;
  /** The sum of the values, a price in coins. Only for names that carry one. */
  readonly total?: number;
}

/** Installs by App Store country, beside `AppFirstLaunched` by where they came from. */
export const installStorefronts = "AppFirstLaunchedStorefront";

/** One `app_installs` group, as the panel reads it: never the install id. */
export interface InstallRow {
  readonly day: string;
  readonly referrer: string;
  readonly campaign: string | null;
  readonly storefront: string | null;
  readonly count: number;
}

/** Installs as detail rows: where from (the link's campaign, else how it began), and country. */
export const installDetails = (installs: ReadonlyArray<InstallRow>): ReadonlyArray<DetailRow> =>
  installs.flatMap(({ day, referrer, campaign, storefront, count }) => [
    { name: installEventName, detail: campaign ?? referrer, day, count, total: 0 },
    { name: installStorefronts, detail: storefront ?? "unknown", day, count, total: 0 },
  ]);

export interface TopDetails {
  readonly name: AdminEventName | typeof installStorefronts;
  readonly items: ReadonlyArray<TopDetail>;
}

/** The names whose top details the panel shows, in this order. */
export const topNames: ReadonlyArray<TopDetails["name"]> = [
  "CatChosen",
  "ShopItemBought",
  "ShopBundleBought",
  "ShopItemViewed",
  "ShopOfferViewed",
  "ShopGiftSent",
  "RoomItemPlaced",
  "CatPlayed",
  "TrickDone",
  "TemperamentShown",
  "WidgetAdded",
  "WidgetRemoved",
  "WidgetKindAdded",
  "WidgetKindRemoved",
  installEventName,
  installStorefronts,
  "InviteShared",
  "InviteLinkOpened",
  "PushReceived",
  "PushOpened",
  "PaywallShown",
  "PurchaseCompleted",
  "PurchaseFailed",
  "NoteReacted",
  "PairDissolved",
  "PartnerLeft",
];

const topCount = 5;

/** At most `topCount` per name over the `days` ending `today`. Rows hold no person or pair. */
export const buildTopDetails = (
  details: ReadonlyArray<DetailRow>,
  today: string,
  days = 30,
): ReadonlyArray<TopDetails> => {
  const from = addDays(today, 1 - days);
  const tallies = new Map<string, Map<string, { count: number; total: number }>>();
  for (const row of details) {
    if (row.day < from || row.day > today) continue;
    const byDetail = tallies.get(row.name) ?? new Map<string, { count: number; total: number }>();
    const tally = byDetail.get(row.detail) ?? { count: 0, total: 0 };
    byDetail.set(row.detail, { count: tally.count + row.count, total: tally.total + row.total });
    tallies.set(row.name, byDetail);
  }
  return topNames.map((name) => ({
    name,
    items: [...(tallies.get(name) ?? new Map<string, { count: number; total: number }>())]
      .map(([detail, { count, total }]) =>
        name === "ShopItemBought" ? { detail, count, total } : { detail, count },
      )
      .toSorted((a, b) => b.count - a.count || a.detail.localeCompare(b.detail))
      .slice(0, topCount),
  }));
};
