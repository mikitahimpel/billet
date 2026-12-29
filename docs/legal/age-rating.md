# Age rating answers (App Store Connect)

Suggested answers for App Store Connect > App Information > Age Rating, read from the code and the
terms (13+, under-13 stop in onboarding). The declaration in App Store Connect matches this table
(read 2026-12-29); the owner confirms a row before it changes. Apple's questionnaire changes by year: if a question below is missing or new,
answer by the same facts.

| Question | Answer | Why |
| --- | --- | --- |
| Cartoon or fantasy violence | None | The cat and room are cosy; no violence. |
| Realistic violence | None | |
| Prolonged graphic or sadistic realistic violence | None | |
| Profanity or crude humor | None | The app ships none; what users write is covered by user-generated content below. |
| Mature or suggestive themes | None | |
| Horror or fear themes | None | |
| Sexual content or nudity (cartoon, realistic, graphic) | None | The app ships none. |
| Alcohol, tobacco or drug use or references | None | |
| Medical or treatment information | None | |
| Simulated gambling | None | Coins are earned, there are no random paid rewards. |
| Real gambling | None | |
| Contests | None | |
| Unrestricted web access | No | Links open only when the user shares one to their own wishlist; there is no browser in the app. |
| User-generated content | Yes | Notes, drawings and photos between two paired people; report partner, block partner and delete account are in Settings. |
| Messaging or chat between users | Yes | Notes between exactly two paired accounts; no public feed, no search for strangers. |
| Advertising | No | No ads, no third-party SDK. |
| In-app purchases or loot boxes | None in this version | `payments` flag is off; coins are earned (`docs/release-flags.md`). |
| Health or wellness topics | No | |
| Parental controls, age assurance | No | The app asks an age range on first launch and stops for under 13. |
| Dating and relationships | No (entered 2026-12-29 on the 1.1.1 declaration, owner's call) | Ourio forms no new connections: two people who already know each other pair with an invite code. There is no search, matching, profile browsing or AI companion. Apple's descriptor covers forming dating or relationship connections with real people and romantic virtual companions, with a minimum of 18+. |
| Shared location | No (entered 2026-12-29) | No user sees another's location. Crash reports keep a coarse location for the developer only ([privacy.md](../privacy.md)). |

Expected result: 12+ or 13+ (user-generated content). Terms say 13 or older; if Apple shows 12+,
that is fine. If it shows 17+, re-read the user-generated content and messaging answers rather
than lowering others.
