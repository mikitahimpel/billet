import { partnerPlaceholder } from "@billet/contracts-flows/steps";

/** The few DOM helpers the quiz screens share. */

export type Child = Node | string | false | null | undefined;

export const el = <K extends keyof HTMLElementTagNameMap>(
  tag: K,
  props: Partial<Record<string, string | boolean>> = {},
  ...children: ReadonlyArray<Child | ReadonlyArray<Child>>
): HTMLElementTagNameMap[K] => {
  const node = document.createElement(tag);
  for (const [name, value] of Object.entries(props)) {
    if (value === true) node.setAttribute(name, "");
    if (typeof value === "string") node.setAttribute(name, value);
  }
  for (const child of children.flat()) {
    if (child === false || child === null || child === undefined) continue;
    node.append(child);
  }
  return node;
};

export const button = (label: string, onClick: () => void, kind?: string, disabled = false) => {
  const node = el("button", { type: "button", class: kind ?? false, disabled }, label);
  node.addEventListener("click", onClick);
  return node;
};

const appleIcon = () => {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  const use = document.createElementNS("http://www.w3.org/2000/svg", "use");
  use.setAttribute("href", "#apple");
  svg.setAttribute("aria-hidden", "true");
  svg.append(use);
  return svg;
};

/** The App Store button; `onClick` runs first, as when a code is copied on the way. */
export const storeButton = (href: string, label: string, onClick?: () => void) => {
  const node = el("a", { class: "button store", href }, appleIcon(), label);
  if (onClick !== undefined) node.addEventListener("click", onClick);
  return node;
};

export const screen = (...children: ReadonlyArray<Child | ReadonlyArray<Child>>) =>
  el("section", { class: "screen" }, ...children);

const PARTNER_WORDS = "your partner";

/** `{partner}` as a visitor who typed no name reads it. */
export const copy = (text: string) => text.replaceAll(partnerPlaceholder, PARTNER_WORDS);

export const sentence = (text: string) => copy(text).replace(/^your partner/, "Your partner");

/**
 * Shows a screen. On a new screen it scrolls up and moves focus to the heading, for screen
 * readers; a redraw of the same screen (an option ticked) leaves focus where the visitor is.
 */
export const show = (root: HTMLElement, view: HTMLElement, newScreen: boolean) => {
  const focused = document.activeElement;
  const focusedName = focused instanceof HTMLInputElement ? focused.name : "";
  const focusedValue = focused instanceof HTMLInputElement ? focused.value : "";
  root.replaceChildren(view);
  if (newScreen) {
    window.scrollTo({ top: 0 });
    view.querySelector<HTMLElement>("h1, h2")?.focus({ preventScroll: true });
    return;
  }
  const again = Array.from(view.querySelectorAll("input")).find(
    (input) => input.name === focusedName && input.value === focusedValue,
  );
  again?.focus({ preventScroll: true });
};

/** The claim code as the app's code field shows it: two groups of five. */
export const groupedCode = (code: string) => `${code.slice(0, 5)}-${code.slice(5)}`;

export const readQuizData = <A>(): { root: HTMLElement; data: A } | null => {
  const root = document.getElementById("quiz");
  const dataNode = document.getElementById("quiz-data");
  if (root === null || dataNode?.textContent == null) return null;
  return { root, data: JSON.parse(dataNode.textContent) as A };
};
