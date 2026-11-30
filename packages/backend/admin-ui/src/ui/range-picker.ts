import type { Html } from "@effect/ui/html";
import type { DayRange } from "../routes.ts";
import { Segmented } from "./table.ts";

const RANGES: ReadonlyArray<DayRange> = ["7", "30", "90"];

/** The 7, 30 or 90 days a page compares with the same span before it. */
export const DayRangePicker = <M>(
  h: Html.H<M>,
  options: { readonly value: DayRange; readonly onPick: (value: DayRange) => M },
) =>
  Segmented(h, {
    name: "days",
    label: "Date range",
    value: options.value,
    segments: RANGES.map((value) => ({ value, label: `${value} days` })),
    onPick: options.onPick,
  });
