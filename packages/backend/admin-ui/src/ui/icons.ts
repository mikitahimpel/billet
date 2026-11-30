import type { Html } from "@effect/ui/html";

/** 16-pixel line icons on a 16 grid, drawn in the text colour. All are decorative: the control
 * they sit in carries the words. */
const PATHS = {
  search: "M7 12.5a5.5 5.5 0 1 0 0-11 5.5 5.5 0 0 0 0 11Zm3.9-1.6 3.6 3.6",
  reload: "M13.5 8a5.5 5.5 0 1 1-1.6-3.9M13.5 2v3.5H10",
  external: "M6 3h7v7M13 3 4 12",
  chevronUp: "m4.5 10 3.5-3.5 3.5 3.5",
  chevronDown: "m4.5 6 3.5 3.5 3.5-3.5",
  chevronRight: "m6.5 4 4 4-4 4",
  menu: "M2.5 4.5h11M2.5 8h11M2.5 11.5h11",
  close: "m4 4 8 8M12 4l-8 8",
  check: "m3.5 8.5 3 3 6-7",
  alert:
    "M8 5.5v3M8 11h.01M7.1 2.2 1.6 12a1 1 0 0 0 .9 1.5h11a1 1 0 0 0 .9-1.5L8.9 2.2a1 1 0 0 0-1.8 0Z",
  info: "M8 14.5a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13ZM8 7.5V11M8 5h.01",
  flag: "M3.5 14V2.5M3.5 2.5h8l-1.5 3 1.5 3h-8",
  inbox: "M1.5 9h3.5l1 2h4l1-2h3.5M3 3.5h10l1.5 5.5v4H1.5V9L3 3.5Z",
  chart: "M2 13.5h12M4 11V7M7 11V4M10 11V8.5M13 11V5.5",
  plus: "M8 3v10M3 8h10",
} as const;

export type IconName = keyof typeof PATHS;

export const Icon = <M>(h: Html.H<M>, name: IconName) =>
  h.svg
    .class("icon")
    .attrs({
      viewBox: "0 0 16 16",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.5",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(h.path.attr("d", PATHS[name]));
