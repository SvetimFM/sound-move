import { describe, expect, it } from "vitest";
import { FILES, promptFor, readRows } from "../src/files";
import { agrees, takeVaried } from "../src/varied";

const train = readRows(FILES.train);
const test = readRows(FILES.test);
const [first] = train;
if (!first) throw new Error("no rows");
const raw = (document: typeof first.document, answer: unknown, source = "similar") => ({
  expand_row_source: source,
  original_prompt: promptFor(document),
  original_completion: JSON.stringify(answer),
});
const changed = {
  ...first.document,
  text: first.document.text.replace("[[page 1]]\n", "[[page 1]]\nCopy for the customer\n"),
};

describe("rows varied by Adaption", () => {
  it("are kept when they pass, with their document read back word for word", () => {
    const { kept, returned, refused } = takeVaried([raw(changed, first.answer)], { train, test });
    expect({ returned, refused }).toEqual({ returned: 1, refused: {} });
    expect(kept[0]).toEqual({ id: "varied-0001", document: changed, answer: first.answer });
  });
  it("are refused when broken, already there, or taken from the test", () => {
    const [held] = test;
    if (!held) throw new Error("no test");
    const { kept, refused } = takeVaried(
      [
        raw(first.document, first.answer),
        raw(held.document, held.answer),
        raw(changed, {
          flags: [{ code: "large_deposit", span: { page: 1, quote: "not there" } }],
          requests: [],
        }),
        { expand_row_source: "similar", original_prompt: "hello", original_completion: "{}" },
        raw(changed, first.answer, "seed"),
      ],
      { train, test },
    );
    expect(kept).toEqual([]);
    expect(refused).toEqual({
      "the document was there already": 1,
      "it shares words with the test": 1,
      "the quote isn't on its page": 1,
      "it has no document": 1,
    });
  });
  it("need a second reader to raise the same flags", () => {
    const row = { id: "x", document: changed, answer: first.answer };
    expect(agrees(row, { id: "x", text: JSON.stringify(first.answer) })).toBe(true);
    expect(agrees(row, undefined)).toBe(false);
    const other = {
      flags: [{ code: "large_deposit", span: { page: 1, quote: "Total" } }],
      requests: [],
    };
    expect(
      agrees(
        { ...row, answer: { flags: [], requests: [] } },
        { id: "x", text: JSON.stringify(other) },
      ),
    ).toBe(false);
  });
});
