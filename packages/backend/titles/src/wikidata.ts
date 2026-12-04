import { Context, type Effect } from "effect";
import type { TitlesBusy, TitlesUnavailable } from "./titles-error.ts";

/**
 * One GET of the Wikidata action API (`www.wikidata.org/w/api.php`), answering the JSON body as
 * sent, an API error in a 200 body included. `params` are the API's own, without `format`. A 429
 * is `TitlesBusy` with `Retry-After`.
 */
export class Wikidata extends Context.Service<
  Wikidata,
  {
    readonly get: (
      params: Readonly<Record<string, string>>,
    ) => Effect.Effect<string, TitlesBusy | TitlesUnavailable>;
  }
>()("@billet/backend-titles/Wikidata") {}
