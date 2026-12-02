import { type AgeBand } from "@billet/contracts-flows/age";
import type { Answer } from "@billet/contracts-flows/answers";
import { type Flow, type QuestionStep, type Step } from "@billet/contracts-flows/flow";
import type { PartnerToken, RunToken } from "@billet/contracts-flows/web-api";
import type { QuizData } from "./flows";
import { type QuizApi, quizApi, type QuizFailure } from "./quiz-api";
import {
  button,
  type Child,
  copy,
  el,
  readQuizData,
  screen,
  sentence,
  show,
  storeButton,
} from "./quiz-dom";
import { type EventQueue, eventQueue } from "./quiz-events";
import {
  accessOf,
  afterStep,
  answer,
  answerAge,
  answeredOptions,
  answerOf,
  back,
  fits,
  go,
  landOn,
  questionPlace,
  type QuizRole,
  type RunState,
  startState,
  stepOf,
} from "./quiz-run";
import { ageBandLabels } from "@billet/contracts-flows/age-rules";
import { isQuestion } from "@billet/contracts-flows/steps";
import { readBack } from "@billet/contracts-flows/read-back";

/**
 * The public renderer of a web flow (docs/web-flows.md): it starts a run on the API, gets the
 * version it drew, and shows one screen at a time. The run token lives in this page's memory
 * only. Answers reach the server only when the visitor ticks the consent box.
 */

type Plan = QuizData["plans"][number];

interface Run {
  readonly api: QuizApi;
  readonly data: QuizData;
  readonly role: QuizRole;
  readonly flow: Flow;
  readonly version: number;
  readonly run: RunToken;
  readonly partner: PartnerToken | null;
  readonly events: EventQueue;
}

/** What the page holds beside the run's own state. */
interface Page {
  readonly state: RunState;
  /** The answers are kept on the server: the consent box is ticked. */
  readonly kept: boolean;
  readonly partnerLink: string | null;
  readonly plan: string;
  readonly adult: boolean;
  readonly comparison: { readonly matched: number; readonly total: number } | null;
  readonly notice: string | null;
  readonly busy: boolean;
}

const PARTNER_TOKEN = /^[0-9a-f]{32}$/;

const DAY_MS = 24 * 60 * 60 * 1000;

const failureText = (failure: QuizFailure): string => {
  switch (failure) {
    case "Offline":
      return "That didn't reach us. Check your connection and try again.";
    case "NotFound":
      return "This link has run out. Answers are kept for 30 days.";
    case "NotOnSale":
      return "Not on sale yet. You can still get the app for free.";
    case "NotAllowed":
      return "That isn't open to your age range.";
    case "NotReady":
    case "Taken":
    case "Invalid":
    case "Unavailable":
      return "Something went wrong on our side. Try again in a minute.";
  }
};

const trialEnd = (days: number) =>
  new Date(Date.now() + days * DAY_MS).toLocaleDateString("en-US", {
    day: "numeric",
    month: "long",
  });

const planTerms = (plan: Plan) =>
  plan.trialDays > 0
    ? `Free for ${plan.trialDays} days, then $${plan.price} a year from ${trialEnd(plan.trialDays)}. ` +
      "Renews automatically each year until you cancel. You can cancel any time."
    : `$${plan.price} a month. Renews automatically each month until you cancel. ` +
      "You can cancel any time.";

const closedScreen = (title: string, body: string) =>
  screen(
    el("h2", { tabindex: "-1" }, title),
    el("p", { class: "lead" }, body),
    el(
      "div",
      { class: "actions" },
      el("a", { class: "button secondary", href: "/" }, "Go to ourio.app"),
    ),
  );

/** Opens the run: a fresh one for the first person, the link's version for their partner. */
const openRun = async (api: QuizApi, data: QuizData): Promise<Run | QuizFailure> => {
  const role: QuizRole = data.mode === "partner" ? "partner" : "first";
  const token = location.hash.replace(/^#/, "");
  if (role === "partner" && !PARTNER_TOKEN.test(token)) return "NotFound";
  const started = await api.startRun(data.slug);
  if (!started.ok) return started.failure;
  const linked = role === "partner" ? await api.openPartnerLink(token) : null;
  if (linked !== null && !linked.ok) return linked.failure;
  const version = linked?.value.version ?? started.value.version;
  const flow = await api.version(data.slug, version);
  if (!flow.ok) return flow.failure;
  const place = { run: started.value.run, slug: flow.value.slug, version };
  return {
    api,
    data,
    role,
    flow: flow.value,
    version,
    run: started.value.run,
    partner: role === "partner" ? (token as PartnerToken) : null,
    events: eventQueue(place, api.sendEvents),
  };
};

export const startQuiz = async () => {
  const found = readQuizData<QuizData>();
  if (found === null) return;
  const { root, data } = found;
  const api = quizApi(data.apiOrigin);
  const opened = await openRun(api, data);
  if (typeof opened === "string") {
    const partner = data.mode === "partner";
    show(
      root,
      opened === "NotFound"
        ? closedScreen(
            partner ? "This link has run out" : "This quiz isn't open",
            partner ? "Ask your partner for a new one." : "Come back a little later.",
          )
        : closedScreen("We couldn't load the quiz", failureText(opened)),
      true,
    );
    return;
  }
  runQuiz(root, opened);
};

const runQuiz = (root: HTMLElement, run: Run) => {
  const { api, data, flow, role } = run;
  const mochi = root.dataset["mochi"] ?? "";
  let page: Page = {
    state: startState(flow),
    kept: false,
    partnerLink: null,
    plan: data.plans[0]?.plan ?? "yearly",
    adult: false,
    comparison: null,
    notice: null,
    busy: false,
  };
  let shownScreen: RunState["screen"] | null = null;

  const runPlace = () => ({
    run: run.run,
    slug: flow.slug,
    version: run.version,
  });

  const set = (next: Partial<Page>) => {
    page = { ...page, ...next };
    render();
  };

  const moveTo = (state: RunState) => {
    page = { ...page, state, notice: null };
    const current = state.screen;
    if (current.kind === "step") run.events.add({ step: current.id, event: "viewed" });
    run.events.flush(state.age);
    render();
    if (current.kind === "compared" && page.comparison === null) void loadComparison();
  };

  const goOn = (step: Step) => moveTo(go(page.state, afterStep(flow, role, page.state, step)));

  const goBack = () => {
    page = { ...page, state: back(page.state), notice: null };
    render();
  };

  // A new run, so the kept answers and the partner link stay with the one before.
  const restart = () => location.reload();

  const loadComparison = async () => {
    const { age, answers } = page.state;
    if (run.partner === null || age === null) return;
    const compared = await api.compare(run.partner, age, answers);
    if (compared.ok) set({ comparison: compared.value });
    else set({ notice: failureText(compared.failure) });
  };

  /** Ticking keeps the answers on the server; unticking deletes them. */
  const setKept = async (keep: boolean) => {
    const age = page.state.age;
    if (age === null || page.busy) return;
    set({ busy: true, notice: null });
    const done = keep
      ? await api.keepAnswers({
          ...runPlace(),
          age,
          answers: page.state.answers,
          ...(run.partner === null ? {} : { partner: run.partner }),
        } as Parameters<QuizApi["keepAnswers"]>[0])
      : await api.deleteAnswers({ run: run.run });
    if (!done.ok) {
      set({ busy: false, notice: failureText(done.failure) });
      return;
    }
    set({ busy: false, kept: keep, partnerLink: keep ? page.partnerLink : null });
  };

  const makePartnerLink = async () => {
    if (page.busy) return;
    set({ busy: true, notice: null });
    const made = await api.makePartnerLink(run.run);
    if (!made.ok) {
      set({ busy: false, notice: failureText(made.failure) });
      return;
    }
    const link = `${location.origin}/quiz/${flow.slug}/p/#${made.value.token}`;
    set({ busy: false, partnerLink: link });
  };

  const checkout = async (step: Extract<Step, { _tag: "Paywall" }>, plan: Plan) => {
    const age = page.state.age;
    if (age === null || page.busy) return;
    run.events.add({ step: step.id, event: "continued" });
    run.events.flush(age);
    set({ busy: true, notice: null });
    const started = await api.startCheckout({
      ...runPlace(),
      age,
      step: step.id,
      plan: plan.plan,
      adult: true,
    } as Parameters<QuizApi["startCheckout"]>[0]);
    if (!started.ok) {
      set({ busy: false, notice: failureText(started.failure) });
      return;
    }
    location.assign(started.value.url);
  };

  addEventListener("pagehide", () => {
    const current = page.state.screen;
    if (current.kind === "step") run.events.add({ step: current.id, event: "left" });
    run.events.flush(page.state.age, true);
  });

  const top = (progress?: { place: number; of: number }) =>
    el(
      "div",
      { class: "top" },
      page.state.history.length > 0 && button("Back", goBack, "back"),
      progress !== undefined &&
        el(
          "div",
          { class: "progress", "aria-hidden": "true" },
          el("i", { style: `width:${(progress.place / progress.of) * 100}%` }),
        ),
      progress !== undefined && el("span", {}, `${progress.place} of ${progress.of}`),
    );

  const notice = () =>
    page.notice !== null && el("p", { class: "notice", role: "alert" }, page.notice);

  const disclaimer = () => el("p", { class: "disclaimer" }, flow.disclaimer);

  const consentBox = (text: string) => {
    const input = el("input", { type: "checkbox", checked: page.kept, disabled: page.busy });
    input.addEventListener("change", () => void setKept(input.checked));
    return el("label", { class: "consent" }, input, el("span", {}, text));
  };

  const choiceInput = (
    type: "radio" | "checkbox",
    name: string,
    value: string,
    checked: boolean,
    disabled: boolean,
  ) => el("input", { type, name, value, checked, disabled });

  const answerWith = (step: QuestionStep, given: Answer) => {
    page = { ...page, state: answer(page.state, step.id, given) };
    render();
  };

  const answered = (step: QuestionStep) => {
    const given = answerOf(page.state.answers, step.id);
    if (given === undefined) return;
    run.events.add({ step: step.id, event: "answered", options: answeredOptions(given) });
    goOn(step);
  };

  const questionField = (step: QuestionStep, given: Answer | undefined) => {
    switch (step._tag) {
      case "SingleChoice":
        return el(
          "fieldset",
          { class: "choices" },
          el("legend", { class: "small" }, "Pick one"),
          step.options.map((option) => {
            const checked = given?._tag === "Single" && given.option === option.id;
            const input = choiceInput("radio", step.id, option.id, checked, false);
            input.addEventListener("change", () =>
              answerWith(step, { _tag: "Single", option: option.id }),
            );
            return el("label", { class: "choice" }, input, copy(option.label));
          }),
        );
      case "MultiChoice": {
        const picked = given?._tag === "Multi" ? given.options : [];
        return el(
          "fieldset",
          { class: "choices" },
          el("legend", { class: "small" }, step.max === 1 ? "Pick one" : `Pick up to ${step.max}`),
          step.options.map((option) => {
            const checked = picked.includes(option.id);
            const full = !checked && picked.length >= step.max;
            const input = choiceInput("checkbox", step.id, option.id, checked, full);
            input.addEventListener("change", () =>
              answerWith(step, {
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
        const points = Array.from({ length: step.points }, (_, index) => index + 1);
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
              const checked = given?._tag === "Scale" && given.value === value;
              const input = choiceInput("radio", step.id, String(value), checked, false);
              input.setAttribute("aria-label", `${value} of ${step.points}`);
              input.addEventListener("change", () => answerWith(step, { _tag: "Scale", value }));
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
  };

  const question = (step: QuestionStep) => {
    const given = answerOf(page.state.answers, step.id);
    return screen(
      top(questionPlace(flow, step.id)),
      el("h2", { tabindex: "-1" }, sentence(step.question)),
      questionField(step, given),
      el(
        "div",
        { class: "actions" },
        button("Next", () => answered(step), undefined, !fits(step, given)),
      ),
      disclaimer(),
    );
  };

  /** The age is held in the page until Next; it is never sent as a range in a count. */
  let pickedAge: AgeBand | null = null;

  const ageQuestion = (step: Extract<Step, { _tag: "AgeCheck" }>) => {
    const next = button(
      "Next",
      () => {
        if (pickedAge === null) return;
        run.events.add({ step: step.id, event: "answered" });
        moveTo(answerAge(flow, role, page.state, step, pickedAge));
      },
      undefined,
      pickedAge === null,
    );
    return screen(
      top(),
      el("h2", { tabindex: "-1" }, sentence(step.title)),
      el(
        "fieldset",
        { class: "choices" },
        el("legend", { class: "small" }, "Pick one"),
        (Object.entries(ageBandLabels) as Array<[AgeBand, string]>).map(([band, label]) => {
          const input = el("input", {
            type: "radio",
            name: "age",
            value: band,
            checked: (pickedAge ?? page.state.age) === band,
          });
          input.addEventListener("change", () => {
            pickedAge = band;
            next.disabled = false;
          });
          return el("label", { class: "choice" }, input, label);
        }),
      ),
      el("div", { class: "actions" }, next),
      disclaimer(),
    );
  };

  const readBackCard = (title: string, topics: ReadonlyArray<string> | null) =>
    el(
      "div",
      { class: "card" },
      el("h3", {}, title),
      el(
        "ul",
        { class: "readback" },
        readBack(flow, page.state.answers)
          .filter((item) => topics === null || topics.includes(item.topic))
          .map((item) =>
            el(
              "li",
              {},
              el("span", { class: "q" }, sentence(item.question)),
              el("span", { class: "a" }, item.answer.join(", ")),
            ),
          ),
      ),
    );

  const keepText =
    "Keep my answers for 30 days, so they can be compared when your partner answers. " +
    "Untick to delete them.";

  const intro = (step: Extract<Step, { _tag: "Intro" }>) =>
    screen(
      top(),
      mochi !== "" && el("img", { class: "mochi", src: mochi, alt: "" }),
      el(
        "h1",
        { tabindex: "-1" },
        role === "partner" ? "Your partner asked you" : sentence(step.title),
      ),
      el(
        "p",
        { class: "lead" },
        role === "partner"
          ? `Answer the same ${flow.steps.filter(isQuestion).length} questions they did. ` +
              "Then you both see how many of your answers match."
          : copy(step.body),
      ),
      el(
        "div",
        { class: "actions" },
        button("Start", () => goOn(step)),
      ),
      disclaimer(),
    );

  const paywall = (step: Extract<Step, { _tag: "Paywall" }>) => {
    const chosen = data.plans.find((plan) => plan.plan === page.plan) ?? data.plans[0];
    const adultInput = el("input", { type: "checkbox", checked: page.adult });
    adultInput.addEventListener("change", () => set({ adult: adultInput.checked }));
    return screen(
      top(),
      el("h2", { tabindex: "-1" }, sentence(step.title)),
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
          const input = choiceInput("radio", "plan", plan.plan, plan.plan === page.plan, false);
          input.addEventListener("change", () => set({ plan: plan.plan }));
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
      // The buyer's own tick, stored with the checkout whatever the age answer was.
      el("label", { class: "consent" }, adultInput, el("span", {}, "I am 18 or older")),
      notice(),
      el(
        "div",
        { class: "actions" },
        chosen !== undefined &&
          button(
            chosen.trialDays > 0 ? "Start the free trial" : "Subscribe",
            () => void checkout(step, chosen),
            undefined,
            !page.adult || page.busy,
          ),
        chosen !== undefined && el("p", { class: "terms" }, planTerms(chosen)),
        button(
          copy(step.skip.label),
          () => {
            run.events.add({ step: step.id, event: "skipped" });
            moveTo(go(page.state, landOn(flow, role, page.state, step.skip.to)));
          },
          "secondary",
        ),
      ),
      disclaimer(),
    );
  };

  const invitePartner = (step: Extract<Step, { _tag: "InvitePartner" }>) => {
    const link = page.partnerLink;
    const share = async (url: string) => {
      if (navigator.share !== undefined) {
        await navigator.share({ title: "Our couple quiz", url }).catch(() => undefined);
        return;
      }
      await navigator.clipboard.writeText(url).catch(() => undefined);
    };
    const linkCard = (): Child => {
      if (!page.kept) {
        return el(
          "div",
          { class: "card" },
          el("p", {}, "Your answers aren't kept, so there is nothing to compare with yet."),
          consentBox(keepText),
        );
      }
      if (link === null) return false;
      return el(
        "div",
        { class: "card" },
        el("h3", {}, "Their link"),
        el("p", { class: "link-box" }, link),
      );
    };
    return screen(
      top(),
      el("h2", { tabindex: "-1" }, sentence(step.title)),
      el("p", { class: "lead" }, copy(step.body)),
      linkCard(),
      notice(),
      el(
        "div",
        { class: "actions" },
        page.kept &&
          link === null &&
          button("Make their link", () => void makePartnerLink(), undefined, page.busy),
        link !== null && button("Share the link", () => void share(link)),
        button("Continue", () => goOn(step), "secondary"),
      ),
      disclaimer(),
    );
  };

  const result = (step: Extract<Step, { _tag: "Result" }>) =>
    screen(
      top(),
      el("h2", { tabindex: "-1" }, sentence(step.title)),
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
      accessOf(page.state)?.keepsAnswers === true && consentBox(keepText),
      notice(),
      el(
        "div",
        { class: "actions" },
        button("Continue", () => goOn(step)),
      ),
      disclaimer(),
    );

  const stepScreen = (step: Step) => {
    switch (step._tag) {
      case "Intro":
        return intro(step);
      case "Info":
      case "Success":
        return screen(
          top(),
          el("h2", { tabindex: "-1" }, sentence(step.title)),
          el("p", { class: "lead" }, copy(step.body)),
          el(
            "div",
            { class: "actions" },
            button("Continue", () => goOn(step)),
          ),
          disclaimer(),
        );
      case "SingleChoice":
      case "MultiChoice":
      case "Scale":
        return question(step);
      case "AgeCheck":
        return ageQuestion(step);
      case "Result":
        return result(step);
      case "Paywall":
        return paywall(step);
      case "InvitePartner":
        return invitePartner(step);
      case "GetTheApp":
        return screen(
          top(),
          mochi !== "" && el("img", { class: "mochi", src: mochi, alt: "" }),
          el("h2", { tabindex: "-1" }, sentence(step.title)),
          el("p", { class: "lead" }, copy(step.body)),
          el(
            "div",
            { class: "actions" },
            storeButton(data.appStoreUrl, "Download on the App Store"),
            button("Start again", restart, "secondary"),
          ),
          disclaimer(),
        );
    }
  };

  const ended = () =>
    screen(
      el("h2", { tabindex: "-1" }, "Thanks for taking part"),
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
      el("h2", { tabindex: "-1" }, "Your answers"),
      readBackCard("What you said", null),
      el(
        "p",
        { class: "lead" },
        "Ourio is a little home for the two of you, with a cat who lives there. It's free.",
      ),
      el("div", { class: "actions" }, storeButton(data.appStoreUrl, "Get Ourio, free")),
      disclaimer(),
    );

  const compared = () =>
    screen(
      top(),
      el("h2", { tabindex: "-1" }, "You matched on"),
      el(
        "p",
        { class: "count" },
        page.comparison === null ? "…" : `${page.comparison.matched} of ${page.comparison.total}`,
      ),
      el("p", { class: "lead" }, "questions with the same answer, or close on a scale."),
      el(
        "div",
        { class: "card" },
        el("h3", {}, "The full report"),
        el(
          "p",
          {},
          "Every question with both your answers side by side, and something to try where you " +
            "differ. It comes with Ourio Plus in the app.",
        ),
      ),
      consentBox(
        "Keep my answers for 30 days, so the report can include them. Untick to delete them.",
      ),
      notice(),
      el("div", { class: "actions" }, storeButton(data.appStoreUrl, "Join in Ourio")),
      disclaimer(),
    );

  const render = () => {
    const current = page.state.screen;
    const view = (() => {
      switch (current.kind) {
        case "step": {
          const step = stepOf(flow, current.id);
          return step === undefined ? ended() : stepScreen(step);
        }
        case "ended":
          return ended();
        case "own-answers":
          return ownAnswers();
        case "compared":
          return compared();
      }
    })();
    show(root, view, current !== shownScreen);
    shownScreen = current;
  };

  moveTo(page.state);
};
