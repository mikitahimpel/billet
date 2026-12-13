import { Story } from "@effect/ui/testing";
import couplesQuiz from "@billet/contracts-flows/couples-quiz.json" with { type: "json" };
import { Flow } from "@billet/contracts-flows/flow";
import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import { ReloadPanel } from "../src/flags/flags-api.ts";
import { DraftEditor, DraftEditorMessage, WriteFlow } from "../src/flows/draft-editor.ts";
import { checkFlowText, flowText, problemsByStep } from "../src/flows/flow-check.ts";
import type { FlowDetail, FlowStepTotals, FlowSummary } from "@billet/contracts-admin-api/flows";
import { checkVariants, evenSplit, liveText } from "../src/flows/flows-list.ts";
import { ChangeLive, LivePanel, LivePanelMessage } from "../src/flows/live-panel.ts";
import { advance, back, runThrough, startRun } from "../src/flows/preview-run.ts";
import { countText, optionsText } from "../src/flows/results-table.ts";

const quiz = Schema.decodeUnknownSync(Flow)(couplesQuiz);
const now = Date.UTC(2026, 11, 2);

const summary = (overrides: Partial<FlowSummary> = {}): FlowSummary => ({
  slug: quiz.slug,
  title: "Couples quiz",
  live: null,
  revision: 1,
  latest: 0,
  hasDraft: true,
  createdAt: now,
  createdBy: "owner@example.com",
  updatedAt: now,
  updatedBy: "owner@example.com",
  ...overrides,
});

const detailOf = (flow: Partial<FlowSummary> = {}): FlowDetail => ({
  flow: summary(flow),
  draft: { definition: quiz, saved: true, problems: [] },
  versions: [{ version: 1, status: "draft", savedAt: now, savedBy: "owner@example.com" }],
});

/** A draw that always returns the same point, so a walk is the same every run. */
const always = (value: number) => () => value;

describe("checking the editor's text", () => {
  it("says what is wrong with text that is not JSON or not a flow", () => {
    const broken = checkFlowText("{");
    expect(broken._tag).toBe("Unreadable");
    expect(broken._tag === "Unreadable" && broken.message).toMatch(/^Not JSON/);
    const wrong = checkFlowText(flowText({ ...couplesQuiz, ageRule: "from-13" }));
    expect(wrong._tag === "Unreadable" && wrong.message).toContain("ageRule");
  });

  it("finds no problem in the couples quiz and groups an edit's problems by step", () => {
    const fine = checkFlowText(flowText(quiz));
    expect(fine).toMatchObject({ _tag: "Checked", problems: [] });
    const edited = checkFlowText(flowText({ ...quiz, disclaimer: "Just for fun." }));
    expect(edited._tag === "Checked" && problemsByStep(edited.flow, edited.problems)).toEqual([
      { step: null, messages: [expect.stringContaining("For fun, not science.")] },
    ]);
  });
});

describe("the preview's walk", () => {
  it("answers, goes back and starts again from the first step", () => {
    const start = startRun(quiz);
    const next = advance(quiz, start, undefined);
    expect(next.trail).toEqual([quiz.first]);
    expect(back(next)).toEqual(start);
  });

  it("runs through to the end of a path, whatever the draws", () => {
    for (const point of [0, 0.49, 0.5, 0.99]) {
      const path = runThrough(quiz, always(point));
      const last = quiz.steps.find(({ id }) => id === path.at(-1));
      expect(last?._tag).toBe("GetTheApp");
      expect(new Set(path).size).toBe(path.length);
    }
  });

  it("goes on from a paywall by paid or by its skip", () => {
    const paywall = quiz.steps.find((step) => step._tag === "Paywall");
    if (paywall?._tag !== "Paywall") throw new Error("the quiz has a paywall");
    const at = { at: paywall.id, answers: {}, trail: [] };
    expect(advance(quiz, at, undefined, true).at).toBe(paywall.paid);
    expect(advance(quiz, at, undefined, false).at).toBe(paywall.skip.to);
  });
});

describe("the split and the counts as shown", () => {
  it("reads the live versions in words", () => {
    expect(liveText(null)).toBe("Not live");
    expect(liveText([{ version: 3, weight: 100 }])).toBe("v3");
    expect(
      liveText([
        { version: 2, weight: 50 },
        { version: 3, weight: 50 },
      ]),
    ).toBe("v2 50% · v3 50%");
  });

  it("takes a split only of whole percents that add up to 100", () => {
    expect(evenSplit([1, 2, 3])).toEqual([
      { version: 1, weight: "34" },
      { version: 2, weight: "33" },
      { version: 3, weight: "33" },
    ]);
    expect(checkVariants(evenSplit([1, 2]))).toMatchObject({ _tag: "Valid" });
    expect(
      checkVariants([
        { version: 1, weight: "60" },
        { version: 2, weight: "30" },
      ]),
    ).toEqual({
      _tag: "Invalid",
      message: "The weights add up to 90%, not 100%.",
    });
    expect(checkVariants([{ version: 1, weight: "half" }])).toMatchObject({ _tag: "Invalid" });
    expect(checkVariants([])).toMatchObject({ _tag: "Invalid" });
  });

  it("says too few under 5 and a dash where no one did it", () => {
    const totals: FlowStepTotals = {
      version: 1,
      step: "q1",
      events: { viewed: 12, answered: null },
      options: [
        { option: "a", count: null },
        { option: "b", count: 7 },
      ],
    };
    expect(countText(totals, "viewed")).toBe("12");
    expect(countText(totals, "answered")).toBe("too few");
    expect(countText(totals, "paid")).toBe("—");
    expect(optionsText(totals)).toBe("b 7 · a too few");
  });
});

describe("DraftEditor", () => {
  it("creates a new flow under the slug its definition names", () => {
    const s = Story.start(DraftEditor, { detail: null, start: flowText(quiz) });
    s.send(DraftEditorMessage.SubmittedForm());
    expect(s.pending).toHaveLength(0);
    s.send(DraftEditorMessage.UpdatedTitle({ value: "Couples quiz" }));
    s.send(DraftEditorMessage.SubmittedForm()).expectExact(WriteFlow);
    expect(s.pending[0]?.command.args).toMatchObject({
      action: "create",
      slug: quiz.slug,
      title: "Couples quiz",
    });
  });

  it("saves nothing while the text is not a flow", () => {
    const s = Story.start(DraftEditor, { detail: detailOf(), start: "" });
    s.send(DraftEditorMessage.UpdatedText({ value: "{ not json" }));
    s.send(DraftEditorMessage.SubmittedForm());
    expect(s.pending).toHaveLength(0);
  });

  it("saves against the revision it opened and keeps the edits when the props move on", () => {
    const s = Story.start(DraftEditor, { detail: detailOf({ revision: 4 }), start: "" });
    s.send(DraftEditorMessage.UpdatedText({ value: flowText({ ...quiz, theme: "dusk" }) }));
    s.props({ detail: detailOf({ revision: 7 }), start: "" });
    expect(s.model.text).toContain('"dusk"');
    s.send(DraftEditorMessage.SubmittedForm()).expectExact(WriteFlow);
    expect(s.pending[0]?.command.args).toMatchObject({ action: "save", expectedRevision: 4 });
  });

  it("refetches when someone else saved, and loads theirs only once it has arrived", () => {
    const s = Story.start(DraftEditor, { detail: detailOf({ revision: 4 }), start: "" });
    s.send(DraftEditorMessage.UpdatedText({ value: flowText({ ...quiz, theme: "dusk" }) }));
    s.send(DraftEditorMessage.SubmittedForm());
    s.resolve(
      WriteFlow,
      DraftEditorMessage.CompletedWrite({ action: "save", outcome: { _tag: "Conflict" } }),
    )
      .expectExact(ReloadPanel)
      .keepPending(ReloadPanel);
    expect(s.model.stage._tag).toBe("Conflict");
    s.send(DraftEditorMessage.ClickedLoadLatest());
    expect(s.model.text).toContain('"dusk"');
    s.props({ detail: detailOf({ revision: 5 }), start: "" });
    s.send(DraftEditorMessage.ClickedLoadLatest());
    expect(s.model).toMatchObject({ revision: 5, stage: { _tag: "Editing" } });
    expect(s.model.text).not.toContain('"dusk"');
  });

  it("publishes the saved draft after a confirmation and shows the Worker's problems", () => {
    const s = Story.start(DraftEditor, { detail: detailOf({ revision: 2 }), start: "" });
    s.send(DraftEditorMessage.ClickedPublish());
    expect(s.model.stage._tag).toBe("ConfirmingPublish");
    s.send(DraftEditorMessage.ClickedConfirmPublish()).expectExact(WriteFlow);
    expect(s.pending[0]?.command.args).toMatchObject({ action: "publish", expectedRevision: 2 });
    const problems = [{ rule: "disclaimer", step: null, message: "Say it is for fun." }];
    s.resolve(
      WriteFlow,
      DraftEditorMessage.CompletedWrite({
        action: "publish",
        outcome: { _tag: "Problems", problems },
      }),
    );
    expect(s.model.stage).toMatchObject({ _tag: "Editing", problems });
  });

  it("says why the Worker refused, in its own words", () => {
    const s = Story.start(DraftEditor, { detail: detailOf(), start: "" });
    s.send(DraftEditorMessage.SubmittedForm());
    s.resolve(
      WriteFlow,
      DraftEditorMessage.CompletedWrite({
        action: "save",
        outcome: { _tag: "Refused", message: "The flow does not fit its schema: theme" },
      }),
    );
    expect(s.model.stage).toMatchObject({ notice: "The flow does not fit its schema: theme" });
  });
});

describe("LivePanel", () => {
  const published = (overrides: Partial<FlowSummary> = {}): FlowDetail => ({
    ...detailOf({ latest: 2, hasDraft: false, live: [{ version: 2, weight: 100 }], ...overrides }),
    versions: [
      { version: 2, status: "published", savedAt: now, savedBy: "owner@example.com" },
      { version: 1, status: "published", savedAt: now, savedBy: "owner@example.com" },
    ],
  });

  it("rolls back after a confirmation, against the revision shown", () => {
    const s = Story.start(LivePanel, { detail: published({ revision: 6 }), now });
    s.send(LivePanelMessage.ClickedRollback({ version: 1 }));
    s.send(LivePanelMessage.ClickedConfirmRollback()).expectExact(ChangeLive);
    expect(s.pending[0]?.command.args).toMatchObject({ rollback: 1, expectedRevision: 6 });
  });

  it("splits visitors evenly and saves only a split that adds up", () => {
    const s = Story.start(LivePanel, { detail: published(), now });
    s.send(LivePanelMessage.ClickedSplit());
    s.send(LivePanelMessage.ToggledVersion({ version: 1, checked: true }));
    expect(s.model.stage).toEqual({
      _tag: "Splitting",
      rows: [
        { version: 1, weight: "50" },
        { version: 2, weight: "50" },
      ],
    });
    s.send(LivePanelMessage.UpdatedWeight({ version: 1, value: "70" }));
    s.send(LivePanelMessage.ClickedSaveSplit());
    expect(s.pending).toHaveLength(0);
    s.send(LivePanelMessage.UpdatedWeight({ version: 2, value: "30" }));
    s.send(LivePanelMessage.ClickedSaveSplit()).expectExact(ChangeLive);
    expect(s.pending[0]?.command.args).toMatchObject({
      rollback: null,
      live: [
        { version: 1, weight: 70 },
        { version: 2, weight: 30 },
      ],
    });
  });
});
