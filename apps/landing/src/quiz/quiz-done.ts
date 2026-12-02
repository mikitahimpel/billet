import type { CheckoutReference } from "@billet/contracts-flows/web-api";
import type { QuizData } from "./flows";
import { quizApi } from "./quiz-api";
import { button, el, groupedCode, readQuizData, screen, show, storeButton } from "./quiz-dom";

/**
 * The checkout's success page (`/quiz/<slug>/done/?ref=<reference>`): the claim code the app
 * takes. The provider's webhook can land a little after the visitor, so a code not ready yet is
 * asked for again a few times. Each new code ends the one before, so a reload shows a new one.
 */

const REFERENCE = /^[0-9a-f]{32}$/;

/** `claimLinkPrefix` in `@billet/contracts-http-api/routes`; opened in a browser, the App Store. */
const CLAIM_LINK_PREFIX = "/c/";

export const claimLinkOf = (apiOrigin: string, code: string) =>
  `${apiOrigin}${CLAIM_LINK_PREFIX}${code}`;

/** About half a minute in all: a webhook later than that is a fault to look at, not to wait on. */
const READY_TRIES = 8;
const READY_WAIT_MS = 4000;

const wait = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

const message = (title: string, body: string) =>
  screen(el("h2", { tabindex: "-1" }, title), el("p", { class: "lead" }, body));

export const startDone = async () => {
  const found = readQuizData<QuizData>();
  if (found === null) return;
  const { root, data } = found;
  const reference = new URLSearchParams(location.search).get("ref") ?? "";
  if (!REFERENCE.test(reference)) {
    show(root, message("This page needs its link", "Open it from your receipt email."), true);
    return;
  }
  const api = quizApi(data.apiOrigin);
  show(root, message("Setting up Ourio Plus", "This takes a few seconds."), true);

  for (let tries = 1; tries <= READY_TRIES; tries += 1) {
    const claimed = await api.claimCode(reference as CheckoutReference);
    if (claimed.ok) {
      showCode(root, data, claimed.value.code);
      return;
    }
    if (claimed.failure !== "NotReady" || tries === READY_TRIES) {
      show(root, failed(claimed.failure), true);
      return;
    }
    await wait(READY_WAIT_MS);
  }
};

const failed = (failure: string) =>
  failure === "NotReady"
    ? message(
        "Your payment is still on its way",
        "Reload this page in a minute. If the code doesn't come, write to us from Support.",
      )
    : message(
        "We couldn't find this checkout",
        "The link may have been used up. Write to us from Support and we'll sort it out.",
      );

const showCode = (root: HTMLElement, data: QuizData, code: string) => {
  const copyCode = () => void navigator.clipboard.writeText(code).catch(() => undefined);
  // The claim link, not the bare code: the app's first open looks for a link on the clipboard,
  // which it can ask about without a paste prompt.
  const copyLink = () =>
    void navigator.clipboard.writeText(claimLinkOf(data.apiOrigin, code)).catch(() => undefined);
  const view = screen(
    el("h2", { tabindex: "-1" }, "You have Ourio Plus"),
    el(
      "p",
      { class: "lead" },
      "Get the app and sign in: it offers to add this code. Or enter it in Settings › Have a " +
        "code? It works once, for 30 days.",
    ),
    el(
      "div",
      { class: "card" },
      el("h3", {}, "Your code"),
      el("p", { class: "code" }, groupedCode(code)),
    ),
    el(
      "div",
      { class: "actions" },
      storeButton(data.appStoreUrl, "Download on the App Store", copyLink),
      button("Copy the code", copyCode, "secondary"),
    ),
    el(
      "p",
      { class: "small" },
      "We show this code once. A reload makes a new one and ends this one.",
    ),
  );
  show(root, view, true);
};
