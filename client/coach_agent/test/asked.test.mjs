import assert from "node:assert/strict";
import { test } from "node:test";
import { withoutWorn, worn } from "../src/asked.js";

// As the coach put them in a real chat.
const FIRST = "Three things.\n\n1. **Where they stand today:** when the signal is gone, what does a shopper pull out instead: a paper slip, a photo on the phone, an emailed copy?\n2. **Why March:** what makes the date real, a policy change or a busy season?";
const AGAIN = "Your goals can be sharper.\n\nOne thing I still need: when the signal is gone today, how do shoppers manage: a paper slip, a photo, an emailed copy?";
const THIRD = "Done.\n\nStill open: when the signal is gone today, how do shoppers and staff manage, with a paper slip, a photo or an emailed copy?";

test("a question put twice is worn, however it was worded; one put once is not", () => {
  assert.deepEqual(worn([FIRST]), []);
  assert.deepEqual(worn([FIRST, "Good.", AGAIN]).map((q) => q.slice(0, 11)), ["One thing I"]);
  assert.equal(worn(["顾客今天在哪里取餐，排队要多久？", "还有一点：顾客今天在哪里取餐，要排队多久？"]).length, 1);
});

test("a worn question leaves the end of an answer, unless the person asks for it", () => {
  const questions = worn([FIRST, AGAIN]);
  assert.equal(withoutWorn(THIRD, questions, "Rewrite the non-goals"), "Done.");
  assert.equal(withoutWorn(THIRD, questions, "What is still missing?"), THIRD);
  assert.equal(withoutWorn(THIRD, [], "Rewrite the non-goals"), THIRD);
  assert.equal(withoutWorn("Done.\n\nWho pays for the first shop?", questions, "Rewrite"), "Done.\n\nWho pays for the first shop?");
  assert.equal(withoutWorn(THIRD.slice(7), questions, "Rewrite"), THIRD.slice(7), "never an empty answer");
});
