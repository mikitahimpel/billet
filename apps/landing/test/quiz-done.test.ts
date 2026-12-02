import { describe, expect, it } from "vitest";
import { claimLinkOf } from "../src/quiz/quiz-done";

describe("the success page's claim link", () => {
  it("is the API's /c/ path with the code, which the app reads off the clipboard", () => {
    expect(claimLinkOf("https://api.example", "K7QM4R2XHP")).toBe(
      "https://api.example/c/K7QM4R2XHP",
    );
  });
});
