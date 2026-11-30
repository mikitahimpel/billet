import { Story } from "@effect/ui/testing";
import { describe, expect, it } from "vitest";
import {
  FlagEditor,
  FlagEditorEvents,
  FlagEditorMessage,
  SaveFlag,
} from "../src/flags/flag-editor.ts";
import { ReloadPanel } from "../src/flags/flags-api.ts";
import { flagItem } from "./fixtures.ts";

const item = flagItem();
const now = Date.UTC(2026, 10, 29);

describe("FlagEditor", () => {
  it("reviews the diff, saves against the version it read and tells its parent", () => {
    const s = Story.start(FlagEditor, { item, now });
    s.send(FlagEditorMessage.UpdatedExposure({ value: "50" }));
    s.send(FlagEditorMessage.SubmittedForm());
    expect(s.model.stage._tag).toBe("Reviewing");
    s.send(FlagEditorMessage.ClickedSave()).expectExact(SaveFlag);
    expect(s.pending[0]?.command.args).toMatchObject({ key: item.key, expectedVersion: 3 });
    const saved = flagItem({ version: 4 });
    s.resolve(SaveFlag, FlagEditorMessage.SucceededSaveFlag({ item: saved }));
    s.emitted(FlagEditorEvents.Saved({ item: saved }));
    expect(s.model.base.version).toBe(4);
  });

  it("stays in the form with the problems when a field is wrong, and saves nothing", () => {
    const s = Story.start(FlagEditor, { item, now });
    s.send(FlagEditorMessage.UpdatedExposure({ value: "lots" }));
    s.send(FlagEditorMessage.SubmittedForm());
    expect(s.model.stage).toMatchObject({ _tag: "Editing" });
    expect(s.model.stage._tag === "Editing" && s.model.stage.problems[0]?.path).toBe("exposure");
    s.send(FlagEditorMessage.ClickedSave());
    expect(s.pending).toHaveLength(0);
  });

  it("keeps the edits when another save moves the props on", () => {
    const s = Story.start(FlagEditor, { item, now });
    s.send(FlagEditorMessage.UpdatedExposure({ value: "10" }));
    s.props({ item: flagItem({ version: 9 }), now });
    expect(s.model.form.exposure).toBe("10");
    s.send(FlagEditorMessage.SubmittedForm());
    s.send(FlagEditorMessage.ClickedSave());
    expect(s.pending[0]?.command.args).toMatchObject({ expectedVersion: 3 });
  });

  it("drops the review on any edit, so a save is always of what shows", () => {
    const s = Story.start(FlagEditor, { item, now });
    s.send(FlagEditorMessage.SubmittedForm());
    s.send(FlagEditorMessage.UpdatedDescription({ value: "Changed" }));
    expect(s.model.stage._tag).toBe("Editing");
  });

  it("refetches when another save won, and loads the latest only once it has arrived", () => {
    const s = Story.start(FlagEditor, { item, now });
    s.send(FlagEditorMessage.UpdatedExposure({ value: "10" }));
    s.send(FlagEditorMessage.SubmittedForm());
    s.send(FlagEditorMessage.ClickedSave());
    s.resolve(
      SaveFlag,
      FlagEditorMessage.FailedSaveFlag({ failure: { _tag: "Conflict", current: 4 } }),
    )
      .expectExact(ReloadPanel)
      .keepPending(ReloadPanel);
    expect(s.model.stage).toEqual({ _tag: "Conflict", current: 4 });

    s.send(FlagEditorMessage.ClickedLoadLatest());
    expect(s.model.stage._tag).toBe("Conflict");
    expect(s.model.form.exposure).toBe("10");

    const latest = flagItem({ version: 4, config: { ...item.config, exposure: 20 } });
    s.props({ item: latest, now });
    s.send(FlagEditorMessage.ClickedLoadLatest());
    expect(s.model.base.version).toBe(4);
    expect(s.model.form.exposure).toBe("20");
  });

  it("shows the server's reason when it refuses, and discards edits back to what is live", () => {
    const s = Story.start(FlagEditor, { item, now });
    s.send(FlagEditorMessage.UpdatedExposure({ value: "10" }));
    s.send(FlagEditorMessage.SubmittedForm());
    s.send(FlagEditorMessage.ClickedSave());
    s.resolve(
      SaveFlag,
      FlagEditorMessage.FailedSaveFlag({ failure: { _tag: "Refused", message: "bad weights" } }),
    );
    expect(s.model.stage).toEqual({ _tag: "Editing", problems: [], notice: "bad weights" });
    s.send(FlagEditorMessage.ClickedDiscard());
    expect(s.model.form.exposure).toBe("100");
  });

  it("fills paired-since with the current minute", () => {
    const s = Story.start(FlagEditor, { item, now });
    s.send(FlagEditorMessage.CompletedReadClock({ at: Date.UTC(2026, 10, 29, 9, 30) }));
    expect(s.model.form.pairedSince).toBe("2026-11-29T09:30Z");
  });
});
