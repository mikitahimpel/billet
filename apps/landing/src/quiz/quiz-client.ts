import {
  type AgeAccess,
  type AgeBand,
  ageAccess,
  ageBandLabels,
  landingStep,
} from "@billet/contracts-flows/age";
import type { Answer, Answers } from "@billet/contracts-flows/answers";
import {
  type Flow,
  isQuestion,
  partnerPlaceholder,
  type QuestionStep,
  type Step,
  type StepId,
} from "@billet/contracts-flows/flow";
import { readBack, shortComparison } from "@billet/contracts-flows/report";
import { nextStep } from "@billet/contracts-flows/scoring";
import type { QuizData } from "./flows";

/**
 * The test renderer of a web flow: one screen at a time, with no server. The run lives in this
 * page's memory only, so nothing is kept before the age answer, nor after it for a range that may
 * not keep answers. The flow was decoded and validated when the page was built (flows.ts), so it
 * is read back here as it was written.
 */

type Screen =
  | { readonly kind: "step"; readonly id: StepId }
  | { readonly kind: "checkout"; readonly plan: string }
  | { readonly kind: "compared" }
  | { readonly kind: "own-answers" }
  | { readonly kind: "ended" };

interface State {
  readonly screen: Screen;
  readonly history: ReadonlyArray<Screen>;
  readonly answers: Answers;
  readonly age: AgeBand | null;
  readonly consent: boolean;
  readonly plan: string;
  readonly claimCode: string | null;
}

const CLAIM_CODE_LENGTH = 10;
const PARTNER_WORDS = "your partner";

type Child = Node | string | false | null | undefined;

const el = <K extends keyof HTMLElementTagNameMap>(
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

const appleIcon = () => {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  const use = document.createElementNS("http://www.w3.org/2000/svg", "use");
  use.setAttribute("href", "#apple");
  svg.setAttribute("aria-hidden", "true");
  svg.append(use);
  return svg;
};

const copy = (text: string) => text.replaceAll(partnerPlaceholder, PARTNER_WORDS);

const sentence = (text: string) => copy(text).replace(/^your partner/, "Your partner");

const stepOf = (flow: Flow, id: StepId): Step => {
  const step = flow.steps.find((candidate) => candidate.id === id);
  if (step === undefined) throw new Error(`no step ${id}`);
  return step;
};

const answerOf = (answers: Answers, id: StepId): Answer | undefined =>
  new Map<StepId, Answer>(Object.entries(answers) as Array<[StepId, Answer]>).get(id);

/** The partner's link carries the first person's answers, since this test has no server. */
const encodeAnswers = (answers: Answers) =>
  btoa(encodeURIComponent(JSON.stringify(answers))).replaceAll("=", "");

const decodeAnswers = (text: string): Answers | null => {
  try {
    return JSON.parse(decodeURIComponent(atob(text))) as Answers;
  } catch {
    return null;
  }
};

const demoClaimCode = (alphabet: string) => {
  const bytes = crypto.getRandomValues(new Uint8Array(CLAIM_CODE_LENGTH));
  return Array.from(bytes, (byte) => alphabet[byte % alphabet.length]).join("");
};

const trialEnd = (days: number) => {
  const end = new Date(Date.now() + days * 24 * 60 * 60 * 1000);
  return end.toLocaleDateString("en-US", { day: "numeric", month: "long" });
};

const planTerms = (plan: QuizData["plans"][number]) =>
  plan.trialDays > 0
    ? `Free for ${plan.trialDays} days, then $${plan.price} a year from ${trialEnd(plan.trialDays)}. ` +
      "Renews each year until you cancel. Cancel any time in your account page or the link in " +
      "your receipt; you keep everything you chose."
    : `$${plan.price} a month, renews each month until you cancel.`;

export const startQuiz = () => {
  const root = document.getElementById("quiz");
  const dataNode = document.getElementById("quiz-data");
  if (root === null || dataNode?.textContent == null) return;
  const data = JSON.parse(dataNode.textContent) as QuizData;
  const { flow, mode } = data;
  const mochi = root.dataset["mochi"] ?? "";
  const questions = flow.steps.filter(isQuestion);
  const firstAnswers = mode === "partner" ? decodeAnswers(location.hash.replace(/^#a=/, "")) : null;

  const fresh: State = {
    screen: { kind: "step", id: flow.first },
    history: [],
    answers: {},
    age: null,
    consent: false,
    plan: data.plans[0]?.plan ?? "yearly",
    claimCode: null,
  };
  let state: State = fresh;

  const set = (next: State) => {
    state = next;
    render();
  };
  const go = (screen: Screen) =>
    set({ ...state, screen, history: [...state.history, state.screen] });
  const back = () => {
    const previous = state.history.at(-1);
    if (previous !== undefined)
      set({ ...state, screen: previous, history: state.history.slice(0, -1) });
  };
  const restart = () => set(fresh);

  /** Before the age answer a run only meets the intro and the questions, which every range sees. */
  const access = (): AgeAccess | null => (state.age === null ? null : ageAccess(state.age));

  /** The screen a run heading for `id` shows, passing over the steps its age range may not see. */
  const landOn = (id: StepId | undefined): Screen => {
    const allowed = access();
    if (allowed === null) return id === undefined ? { kind: "ended" } : { kind: "step", id };
    if (!allowed.continues) return { kind: "ended" };
    if (mode === "partner")
      return allowed.compares ? { kind: "compared" } : { kind: "own-answers" };
    const landed = id === undefined ? undefined : landingStep(flow, id, state.answers, allowed);
    return landed === undefined ? { kind: "ended" } : { kind: "step", id: landed };
  };

  const after = (step: Step): Screen => landOn(nextStep(step, state.answers));

  /** Under 13 the run ends at once and forgets its answers. */
  const answerAge = (step: Step) => {
    const age = state.age;
    if (age === null) return;
    if (!ageAccess(age).continues) {
      set({ ...fresh, age, screen: { kind: "ended" } });
      return;
    }
    go(after(step));
  };

  const top = (progress?: number) =>
    el(
      "div",
      { class: "top" },
      state.history.length > 0 && button("Back", back, "back"),
      progress !== undefined &&
        el(
          "div",
          { class: "progress", "aria-hidden": "true" },
          el("i", { style: `width:${progress * 100}%` }),
        ),
      progress !== undefined &&
        el("span", {}, `${Math.round(progress * questions.length)} of ${questions.length}`),
    );

  const button = (label: string, onClick: () => void, kind?: string, disabled = false) => {
    const node = el("button", { type: "button", class: kind ?? false, disabled }, label);
    node.addEventListener("click", onClick);
    return node;
  };

  const storeButton = (label: string) =>
    el("a", { class: "button store", href: data.appStoreUrl }, appleIcon(), label);

  const disclaimer = () => el("p", { class: "disclaimer" }, flow.disclaimer);

  const screen = (...children: ReadonlyArray<Child | ReadonlyArray<Child>>) =>
    el("section", { class: "screen" }, ...children);

  const choiceInput = (
    type: "radio" | "checkbox",
    name: string,
    value: string,
    checked: boolean,
    disabled: boolean,
  ) => el("input", { type, name, value, checked, disabled });

  const question = (step: QuestionStep) => {
    const answer = answerOf(state.answers, step.id);
    const index = questions.findIndex((candidate) => candidate.id === step.id);
    const answerWith = (next: Answer) =>
      set({ ...state, answers: { ...state.answers, [step.id]: next } });
    const fits =
      answer !== undefined &&
      (answer._tag !== "Multi" || step._tag !== "MultiChoice" || answer.options.length >= step.min);

    const field = (() => {
      switch (step._tag) {
        case "SingleChoice":
          return el(
            "fieldset",
            { class: "choices" },
            el("legend", { class: "small" }, "Pick one"),
            step.options.map((option) => {
              const input = choiceInput(
                "radio",
                step.id,
                option.id,
                answer?._tag === "Single" && answer.option === option.id,
                false,
              );
              input.addEventListener("change", () =>
                answerWith({ _tag: "Single", option: option.id }),
              );
              return el("label", { class: "choice" }, input, copy(option.label));
            }),
          );
        case "MultiChoice": {
          const picked = answer?._tag === "Multi" ? answer.options : [];
          return el(
            "fieldset",
            { class: "choices" },
            el(
              "legend",
              { class: "small" },
              step.max === 1 ? "Pick one" : `Pick up to ${step.max}`,
            ),
            step.options.map((option) => {
              const checked = picked.includes(option.id);
              const input = choiceInput(
                "checkbox",
                step.id,
                option.id,
                checked,
                !checked && picked.length >= step.max,
              );
              input.addEventListener("change", () =>
                answerWith({
                  _tag: "Multi",
                  options: input.checked
                    ? [...picked, option.id]
                    : picked.filter((id) => id !== option.id),
                }),
              );
              return el("label", { class: "choice" }, input, copy(option.label));
            }),
          );
        }
        case "Scale": {
          const points = Array.from({ length: step.points }, (_, i) => i + 1);
          return el(
            "fieldset",
            { class: "choices" },
            el(
              "legend",
              { class: "visually-hidden" },
              `1 is ${step.low}, ${step.points} is ${step.high}`,
            ),
            el(
              "div",
              { class: "scale", style: `--points:${step.points}` },
              points.map((value) => {
                const input = choiceInput(
                  "radio",
                  step.id,
                  String(value),
                  answer?._tag === "Scale" && answer.value === value,
                  false,
                );
                input.setAttribute("aria-label", `${value} of ${step.points}`);
                input.addEventListener("change", () => answerWith({ _tag: "Scale", value }));
                return el("label", { class: "choice" }, input, String(value));
              }),
            ),
            el(
              "div",
              { class: "scale-ends", "aria-hidden": "true" },
              el("span", {}, step.low),
              el("span", {}, step.high),
            ),
          );
        }
      }
    })();

    return screen(
      top((index + 1) / questions.length),
      el("h2", {}, sentence(step.question)),
      field,
      el(
        "div",
        { class: "actions" },
        button("Next", () => go(after(step)), undefined, !fits),
      ),
      disclaimer(),
    );
  };

  const consentBox = (text: string) => {
    const input = el("input", { type: "checkbox", checked: state.consent });
    input.addEventListener("change", () => set({ ...state, consent: input.checked }));
    return el("label", { class: "consent" }, input, el("span", {}, text));
  };

  const readBackCard = (title: string, topics: ReadonlyArray<string> | null) =>
    el(
      "div",
      { class: "card" },
      el("h3", {}, title),
      el(
        "ul",
        { class: "readback" },
        readBack(flow, state.answers)
          .filter((answer) => topics === null || topics.includes(answer.topic))
          .map((answer) =>
            el(
              "li",
              {},
              el("span", { class: "q" }, sentence(answer.question)),
              el("span", { class: "a" }, answer.answer.join(", ")),
            ),
          ),
      ),
    );

  const ageQuestion = (step: Extract<Step, { _tag: "AgeCheck" }>) =>
    screen(
      top(),
      el("h2", {}, sentence(step.title)),
      el(
        "fieldset",
        { class: "choices" },
        el("legend", { class: "small" }, "Pick one"),
        (Object.entries(ageBandLabels) as Array<[AgeBand, string]>).map(([band, label]) => {
          const input = el("input", {
            type: "radio",
            name: "age",
            value: band,
            checked: state.age === band,
          });
          input.addEventListener("change", () => set({ ...state, age: band }));
          return el("label", { class: "choice" }, input, label);
        }),
      ),
      el(
        "div",
        { class: "actions" },
        button("Next", () => answerAge(step), undefined, state.age === null),
      ),
      disclaimer(),
    );

  const partnerLink = () =>
    `${location.origin}/quiz/${flow.slug}/p/#a=${encodeAnswers(state.answers)}`;

  const stepScreen = (step: Step) => {
    switch (step._tag) {
      case "Intro":
        return screen(
          top(),
          mochi !== "" && el("img", { class: "mochi", src: mochi, alt: "" }),
          el("h1", {}, mode === "partner" ? "Your partner asked you" : sentence(step.title)),
          el(
            "p",
            { class: "lead" },
            mode === "partner"
              ? "Answer the same ten questions they did. Then you both see how many of your answers match."
              : copy(step.body),
          ),
          mode === "partner" &&
            firstAnswers === null &&
            el("p", { class: "small" }, "This link has no answers in it. Ask for a new one."),
          el(
            "div",
            { class: "actions" },
            button(
              "Start",
              () => go(after(step)),
              undefined,
              mode === "partner" && firstAnswers === null,
            ),
          ),
          disclaimer(),
        );
      case "Info":
      case "Success": {
        const code = state.claimCode ?? "";
        return screen(
          top(),
          el("h2", {}, sentence(step.title)),
          el("p", { class: "lead" }, copy(step.body)),
          step._tag === "Success" &&
            el(
              "div",
              { class: "card" },
              el("h3", {}, "Your claim code"),
              el("p", { class: "code" }, `${code.slice(0, 5)}-${code.slice(5)}`),
              el("p", { class: "small" }, "A demo code from this test. It claims nothing."),
            ),
          el(
            "div",
            { class: "actions" },
            button("Continue", () => go(after(step))),
          ),
          disclaimer(),
        );
      }
      case "SingleChoice":
      case "MultiChoice":
      case "Scale":
        return question(step);
      case "AgeCheck":
        return ageQuestion(step);
      case "Result":
        return screen(
          top(),
          el("h2", {}, sentence(step.title)),
          step.sections.map((section) => {
            switch (section._tag) {
              case "Text":
                return el(
                  "div",
                  { class: "card" },
                  el("h3", {}, copy(section.title)),
                  el("p", {}, copy(section.body)),
                );
              case "Answers":
                return readBackCard(copy(section.title), section.topics);
            }
          }),
          access()?.keepsAnswers === true &&
            consentBox(
              "Keep my answers for 30 days, so they can be compared when your partner answers. You can delete them any time.",
            ),
          el(
            "div",
            { class: "actions" },
            button("Continue", () => go(after(step))),
          ),
          disclaimer(),
        );
      case "Paywall": {
        const chosen = data.plans.find((plan) => plan.plan === state.plan) ?? data.plans[0];
        return screen(
          top(),
          el("h2", {}, sentence(step.title)),
          el(
            "ul",
            { class: "benefits" },
            step.benefits.map((benefit) => el("li", {}, copy(benefit))),
          ),
          el(
            "fieldset",
            { class: "choices" },
            el("legend", { class: "small" }, "One subscription for the two of you"),
            data.plans.map((plan) => {
              const input = choiceInput(
                "radio",
                "plan",
                plan.plan,
                plan.plan === state.plan,
                false,
              );
              input.addEventListener("change", () => set({ ...state, plan: plan.plan }));
              const yearly = plan.trialDays > 0;
              return el(
                "label",
                { class: "choice plan" },
                input,
                el("span", {}, yearly ? "Yearly" : "Monthly"),
                el(
                  "span",
                  { class: "price" },
                  el("b", {}, yearly ? `$${plan.price} a year` : `$${plan.price} a month`),
                  el("span", {}, yearly ? `${plan.trialDays} days free first` : "No trial"),
                ),
              );
            }),
          ),
          el(
            "div",
            { class: "actions" },
            chosen !== undefined &&
              button(chosen.trialDays > 0 ? "Start the free trial" : "Subscribe", () =>
                go({ kind: "checkout", plan: chosen.plan }),
              ),
            chosen !== undefined && el("p", { class: "terms" }, planTerms(chosen)),
            button(copy(step.skip.label), () => go(landOn(step.skip.to)), "secondary"),
          ),
          disclaimer(),
        );
      }
      case "InvitePartner": {
        const link = partnerLink();
        const share = async () => {
          if (navigator.share !== undefined) {
            await navigator.share({ title: "Our couple quiz", url: link }).catch(() => undefined);
            return;
          }
          await navigator.clipboard.writeText(link);
        };
        return screen(
          top(),
          el("h2", {}, sentence(step.title)),
          el("p", { class: "lead" }, copy(step.body)),
          state.consent
            ? el(
                "div",
                { class: "card" },
                el("h3", {}, "Their link"),
                el("p", { class: "link-box" }, link),
              )
            : el(
                "div",
                { class: "card" },
                el("p", {}, "Your answers aren't kept, so there is nothing to compare with yet."),
                consentBox("Keep my answers for 30 days, so they can be compared."),
              ),
          el(
            "div",
            { class: "actions" },
            state.consent && button("Share the link", () => void share()),
            state.consent &&
              el(
                "a",
                { class: "button secondary", href: link, target: "_blank" },
                "Try it as your partner",
              ),
            button("Continue", () => go(after(step)), "secondary"),
          ),
          disclaimer(),
        );
      }
      case "GetTheApp":
        return screen(
          top(),
          mochi !== "" && el("img", { class: "mochi", src: mochi, alt: "" }),
          el("h2", {}, sentence(step.title)),
          el("p", { class: "lead" }, copy(step.body)),
          el(
            "div",
            { class: "actions" },
            storeButton("Download on the App Store"),
            button("Start the test again", restart, "secondary"),
          ),
          disclaimer(),
        );
    }
  };

  const ended = () =>
    screen(
      top(),
      el("h2", {}, "Thanks for taking part"),
      el(
        "p",
        { class: "lead" },
        "This quiz isn't for under-13s, so it ends here. Nothing you answered was kept.",
      ),
      el(
        "div",
        { class: "actions" },
        el("a", { class: "button secondary", href: "/" }, "Go to ourio.app"),
      ),
    );

  /** A partner of 13 to 15 sees their own answers and nothing compared with anyone's. */
  const ownAnswers = () =>
    screen(
      top(),
      el("h2", {}, "Your answers"),
      readBackCard("What you said", null),
      el(
        "p",
        { class: "lead" },
        "Ourio is a little home for the two of you, with a cat who lives there. It's free.",
      ),
      el(
        "div",
        { class: "actions" },
        storeButton("Get Ourio, free"),
        button("Start the test again", restart, "secondary"),
      ),
      disclaimer(),
    );

  const checkout = (planId: string) => {
    const plan = data.plans.find((candidate) => candidate.plan === planId);
    const pay = () =>
      set({
        ...state,
        claimCode: demoClaimCode(data.codeAlphabet),
        screen: landOn(paywallPaid()),
        history: [...state.history, state.screen],
      });
    // The provider's own tick, as the real checkout asks it whatever the age answer was.
    const confirm = button("Confirm (test)", pay, undefined, true);
    const tick = el("input", { type: "checkbox" });
    tick.addEventListener("change", () => {
      confirm.disabled = !tick.checked;
    });
    const adultTick = el("label", { class: "consent" }, tick, el("span", {}, "I am 18 or older"));
    return screen(
      top(),
      el("h2", {}, "Test checkout"),
      el(
        "p",
        { class: "lead" },
        "This is a mock of the payment page. No card is asked for and nothing is charged.",
      ),
      plan !== undefined &&
        el(
          "div",
          { class: "card" },
          el("h3", {}, plan.trialDays > 0 ? "Ourio Plus, yearly" : "Ourio Plus, monthly"),
          el("p", {}, planTerms(plan)),
        ),
      adultTick,
      el("div", { class: "actions" }, confirm, button("Back", back, "secondary")),
    );
  };

  const paywallPaid = (): StepId => {
    const paywall = flow.steps.find((step) => step._tag === "Paywall");
    return paywall?._tag === "Paywall" ? paywall.paid : flow.first;
  };

  const compared = () => {
    const { matched, total } =
      firstAnswers === null
        ? { matched: 0, total: 0 }
        : shortComparison(flow, firstAnswers, state.answers);
    return screen(
      top(),
      el("h2", {}, "You matched on"),
      el("p", { class: "count" }, `${matched} of ${total}`),
      el("p", { class: "lead" }, "questions with the same answer, or close on a scale."),
      el(
        "div",
        { class: "card" },
        el("h3", {}, "The full report"),
        el(
          "p",
          {},
          "Every question with both your answers side by side, and something to try where you differ. It comes with Ourio Plus in the app.",
        ),
      ),
      consentBox("Keep my answers for 30 days, so the report can include them."),
      el(
        "div",
        { class: "actions" },
        storeButton("Join in Ourio"),
        button("Start the test again", restart, "secondary"),
      ),
      disclaimer(),
    );
  };

  const render = () => {
    const view = (() => {
      switch (state.screen.kind) {
        case "step":
          return stepScreen(stepOf(flow, state.screen.id));
        case "ended":
          return ended();
        case "own-answers":
          return ownAnswers();
        case "checkout":
          return checkout(state.screen.plan);
        case "compared":
          return compared();
      }
    })();
    root.replaceChildren(view);
    window.scrollTo({ top: 0 });
    view.querySelector<HTMLElement>("h1, h2")?.focus({ preventScroll: true });
  };

  render();
};
