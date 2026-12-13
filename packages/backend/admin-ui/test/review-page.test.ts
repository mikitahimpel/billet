import { Story } from "@effect/ui/testing";
import { ReviewCode } from "@billet/contracts-domain/ids";
import { Schema } from "effect";
import { describe, expect, it } from "vitest";
import {
  IssueReviewCode,
  ReviewPage,
  ReviewPageMessage,
  RunReviewAction,
} from "../src/review/review-page.ts";

const now = Date.UTC(2026, 10, 30);
const issued = {
  code: Schema.decodeSync(ReviewCode)("ABCDEFGHJKLMNPQRSTUVWX2345"),
  lastFour: "2345",
  expiresAt: now,
};

describe("ReviewPage", () => {
  it("refuses days out of range and sends nothing", () => {
    const s = Story.start(ReviewPage, { now }).keepPending("review");
    s.send(ReviewPageMessage.UpdatedDays({ value: "31" }));
    s.send(ReviewPageMessage.SubmittedIssue({ replacesLive: false }));
    expect(s.model.problem).toContain("1 to 30");
    expect(s.pending).toHaveLength(0);
    s.send(ReviewPageMessage.UpdatedDays({ value: "5" }));
    expect(s.model.problem).toBeNull();
  });

  it("makes a code at once when none is live, and keeps it on the page", () => {
    const s = Story.start(ReviewPage, { now }).keepPending("review");
    s.send(ReviewPageMessage.SubmittedIssue({ replacesLive: false })).expectExact(IssueReviewCode);
    expect(s.pending[0]?.command.args).toEqual({ days: 7 });
    s.resolve(
      IssueReviewCode,
      ReviewPageMessage.CompletedIssue({ outcome: { _tag: "Issued", code: issued } }),
    );
    expect(s.model.issued).toEqual(issued);
    s.send(ReviewPageMessage.ClickedHideCode());
    expect(s.model.issued).toBeNull();
  });

  it("asks before a new code ends the live one, and Cancel sends nothing", () => {
    const s = Story.start(ReviewPage, { now }).keepPending("review");
    s.send(ReviewPageMessage.UpdatedDays({ value: "12" }));
    s.send(ReviewPageMessage.SubmittedIssue({ replacesLive: true }));
    expect(s.model.confirming).toBe("issue");
    expect(s.pending).toHaveLength(0);
    s.send(ReviewPageMessage.ClickedCancel());
    expect(s.model.confirming).toBeNull();
    s.send(ReviewPageMessage.SubmittedIssue({ replacesLive: true }));
    s.send(ReviewPageMessage.ClickedConfirm()).expectExact(IssueReviewCode);
    expect(s.pending[0]?.command.args).toEqual({ days: 12 });
  });

  it("revokes and wipes only after a confirmation, and says what happened", () => {
    const s = Story.start(ReviewPage, { now }).keepPending("review");
    s.send(ReviewPageMessage.ClickedWipe());
    expect(s.pending).toHaveLength(0);
    s.send(ReviewPageMessage.ClickedConfirm()).expectExact(RunReviewAction);
    expect(s.pending[0]?.command.args).toEqual({ action: "wipe" });
    s.resolve(
      RunReviewAction,
      ReviewPageMessage.CompletedAction({ action: "wipe", outcome: { _tag: "Done" } }),
    );
    expect(s.model.confirming).toBeNull();
    expect(s.model.toast).toMatchObject({ tone: "good", title: "Review pair wiped." });
  });

  it("explains a failure by its status and keeps an earlier code", () => {
    const s = Story.start(ReviewPage, { now }).keepPending("review");
    s.send(ReviewPageMessage.SubmittedIssue({ replacesLive: false }));
    s.resolve(
      IssueReviewCode,
      ReviewPageMessage.CompletedIssue({ outcome: { _tag: "Issued", code: issued } }),
    );
    s.send(ReviewPageMessage.ClickedRevoke());
    s.send(ReviewPageMessage.ClickedConfirm());
    s.resolve(
      RunReviewAction,
      ReviewPageMessage.CompletedAction({
        action: "revoke",
        outcome: { _tag: "Failed", status: 503 },
      }),
    );
    expect(s.model.toast).toMatchObject({ tone: "bad", detail: expect.stringContaining("D1") });
    expect(s.model.issued).toEqual(issued);
  });
});
