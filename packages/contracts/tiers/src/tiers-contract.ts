/**
 * Tier lists as a feature module (docs/modules.md): its routes and events, registered once in
 * `contracts-domain/feature-modules.ts`. Plain data, so this package needs nothing but `effect`.
 */
export const tiersContract = {
  key: "tier-lists",
  label: "Tier lists",
  routes: {
    getTiers: { method: "GET", path: "/v1/tiers" },
    startTierGame: { method: "POST", path: "/v1/tiers/games" },
    /** `/v1/tiers/games/<id>`: one game. */
    getTierGame: { method: "GET", path: "/v1/tiers/games/*" },
    saveTierList: { method: "POST", path: "/v1/tiers/lists" },
    dropTierGame: { method: "POST", path: "/v1/tiers/drop" },
    getTierLibrary: { method: "GET", path: "/v1/tiers/library" },
    saveOwnTheme: { method: "POST", path: "/v1/tiers/themes" },
    deleteOwnTheme: { method: "POST", path: "/v1/tiers/themes/delete" },
    saveTogether: { method: "POST", path: "/v1/tiers/together" },
  },
  /** Never a card's word, a row or a guess. */
  events: {
    TiersOpened: { rule: { detail: "none" }, label: "Opened tier lists" },
    /** detail: the theme's slug. */
    TiersGameStarted: {
      rule: { detail: "id", required: true },
      label: "Started a tier list",
    },
    /** detail: the theme's slug; sent once the server kept the list. */
    TiersRanked: { rule: { detail: "id", required: true }, label: "Finished a tier list" },
    TiersGuessed: { rule: { detail: "none" }, label: "Guessed the partner's list" },
    TiersSideBySideOpened: {
      rule: { detail: "none" },
      label: "Saw both tier lists side by side",
    },
    /** The first save of a shared list. */
    TiersTogetherMade: { rule: { detail: "none" }, label: "Made one tier list together" },
    /** detail: `template` or `library`. */
    TiersThemeMade: { rule: { detail: "id", required: true }, label: "Made an own tier theme" },
  },
} as const;
