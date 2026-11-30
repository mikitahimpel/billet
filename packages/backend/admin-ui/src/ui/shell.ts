import type { View } from "@effect/ui";
import { Html } from "@effect/ui/html";
import { oldPanel } from "../routes.ts";
import { StageBadge, stageOf } from "./badge.ts";
import { Icon } from "./icons.ts";

/** The page's main region: the skip link focuses it, since the Router keeps focus on an
 * in-page `#hash` jump. */
export const ContentRef = Html.ref("Content", "main");

export type PageId =
  | "overview"
  | "events"
  | "retention"
  | "funnels"
  | "trends"
  | "features"
  | "experiments"
  | "flags"
  | "pairs"
  | "maintenance"
  | "shop"
  | "purchases"
  | "reports"
  | "review"
  | "onboarding"
  | "audit";

interface NavItem {
  readonly id: PageId;
  readonly label: string;
}

/** The old panel's pages in its order, grouped. Pages in `ported` open here; the rest open the
 * old panel, which keeps its hash routes, and say so with an arrow. */
const NAV: ReadonlyArray<{ readonly title: string; readonly items: ReadonlyArray<NavItem> }> = [
  {
    title: "Product",
    items: [
      { id: "overview", label: "Overview" },
      { id: "events", label: "In the app" },
      { id: "retention", label: "Retention" },
      { id: "funnels", label: "Funnels" },
      { id: "trends", label: "Trends" },
      { id: "features", label: "Feature usage" },
    ],
  },
  {
    title: "Experiments",
    items: [
      { id: "experiments", label: "Experiments" },
      { id: "flags", label: "Flags" },
    ],
  },
  {
    title: "Operations",
    items: [
      { id: "pairs", label: "Pairs" },
      { id: "maintenance", label: "Maintenance" },
      { id: "purchases", label: "Purchases" },
      { id: "reports", label: "Reports" },
      { id: "review", label: "App Review" },
      { id: "shop", label: "Shop" },
      { id: "onboarding", label: "Onboarding" },
      { id: "audit", label: "Audit log" },
    ],
  },
];

export interface Crumb {
  readonly label: string;
  readonly href?: string;
}

export interface ShellOptions<M> {
  readonly current: PageId | null;
  /** Hrefs of the pages this panel draws; every other page links to the old panel. */
  readonly ported: Readonly<Partial<Record<PageId, string>>>;
  /** `null` until `/admin/api/me` answers. */
  readonly environment: string | null;
  readonly email: string | null;
  readonly loadedAt: string;
  readonly crumbs: ReadonlyArray<Crumb>;
  readonly navOpen: boolean;
  readonly reloading: boolean;
  readonly onOpenNav: M;
  readonly onCloseNav: M;
  readonly onReload: M;
  readonly onSkipToContent: M;
}

const Brand = <M>(h: Html.H<M>, environment: string | null) =>
  h.div
    .class("brand")
    .children(
      h.span.class("brand-mark").attr("aria-hidden", "true").children("O"),
      h.span.children("Ourio admin"),
      environment !== null && StageBadge(h, environment),
    );

const Sidebar = <M>(h: Html.H<M>, options: ShellOptions<M>) =>
  h.nav
    .class("sidebar")
    .attr("aria-label", "Pages")
    .children(
      Brand(h, options.environment),
      NAV.map((group) =>
        h.div
          .key(group.title)
          .class("nav-group")
          .children(
            h.span.class("nav-title").children(group.title),
            group.items.map((item) => {
              const here = options.ported[item.id];
              return h.a
                .key(item.id)
                .class("nav-link")
                .attr("href", here ?? oldPanel(item.id))
                .attr("aria-current", options.current === item.id ? "page" : "false")
                .attr("title", here === undefined ? `${item.label} (old panel)` : item.label)
                .children(item.label, here === undefined && Icon(h, "external"));
            }),
          ),
      ),
      h.div
        .class("sidebar-foot")
        .children(
          options.email !== null && h.span.class("who").children(options.email),
          h.a.attr("href", oldPanel()).children("Open the old panel"),
        ),
    );

/** The frame of every page: stage strip, sidebar (a drawer on a phone), top bar, content. */
export const Shell = <M, C extends View.Children<M>>(
  h: Html.H<M>,
  options: ShellOptions<M> & { readonly children: C },
) =>
  h.div
    .class("shell", options.environment !== null && `stage-${stageOf(options.environment)}`)
    .children(
      h.button
        .attr("type", "button")
        .class("skip-link")
        .on("click", options.onSkipToContent)
        .children("Skip to content"),
      h.p
        .class("visually-hidden")
        .attr("aria-live", "polite")
        .attr("aria-atomic", "true")
        .children(options.crumbs.at(-1)?.label ?? ""),
      Sidebar(h, options),
      h.dialog
        .class("nav-drawer")
        .attr("aria-label", "Pages")
        .modal(options.navOpen)
        .on("cancel", () => options.onCloseNav)
        .on("click", () => options.onCloseNav)
        .children(Sidebar(h, options)),
      h.div.class("frame").children(
        h.header.class("topbar").children(
          h.button
            .attr("type", "button")
            .class("button", "ghost", "icon-only", "menu-button")
            .attr("aria-label", "Pages")
            .attr("aria-expanded", options.navOpen ? "true" : "false")
            .on("click", options.onOpenNav)
            .children(Icon(h, "menu")),
          Brand(h, options.environment),
          h.nav
            .class("crumbs")
            .attr("aria-label", "Breadcrumbs")
            .children(
              options.crumbs.map((crumb, index) =>
                h.span
                  .key(String(index))
                  .class("crumb")
                  .children(
                    index > 0 && h.span.class("sep").attr("aria-hidden", "true").children("/"),
                    crumb.href === undefined
                      ? h.span.attr("aria-current", "page").children(crumb.label)
                      : h.a.attr("href", crumb.href).children(crumb.label),
                  ),
              ),
            ),
          h.div
            .class("topbar-end")
            .children(
              h.span.class("loaded").attr("aria-live", "polite").children(options.loadedAt),
              h.button
                .attr("type", "button")
                .class("button", "small")
                .attr("aria-label", "Reload the page's data")
                .disabled(options.reloading)
                .on("click", options.onReload)
                .children(Icon(h, "reload"), h.span.class("reload-text").children("Reload")),
            ),
        ),
        h.main
          .ref(ContentRef)
          .class("content")
          .attr("id", "content")
          .attr("tabindex", "-1")
          .children(options.children),
      ),
    );
