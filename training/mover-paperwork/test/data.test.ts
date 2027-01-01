import { splitPages } from "@homer/ai";
import { describe, expect, it } from "vitest";
import { answerProblems, quoteIsOnPage, rowProblems } from "../src/check";
import { COUNTS, FILES, readRows, testProblem, toLines } from "../src/files";
import { generate, type Row } from "../src/generate";
import { heldGrammar, trainGrammar } from "../src/grammar";
import { sharedPhrases, sharedRuns, words } from "../src/leakage";
import { SEVERITY } from "../src/questions";
import { makeTest, makeTrain, problemsInData, promptFor } from "../src/rows";

const train = readRows(FILES.train);
const test = readRows(FILES.test);
const copy = (row: Row): Row => structuredClone(row);
const find = (fits: (row: Row) => boolean): Row => {
  const row = train.find(fits);
  if (!row) throw new Error("no such row");
  return copy(row);
};
const flaggedRow = () => find((row) => row.group === "flagged" && row.answer.flags.length === 1);

describe("the dataset on disk", () => {
  it("passes every check", () => {
    expect(problemsInData()).toEqual([]);
  });
  it("is what the generator writes, byte for byte", () => {
    expect(toLines(makeTrain()) === toLines(train)).toBe(true);
    expect(toLines(makeTest()) === toLines(test)).toBe(true);
  });
  it("keeps the frozen test", () => {
    expect(testProblem()).toBeNull();
  });
  it("covers every flag, both languages and enough honest paperwork", () => {
    for (const rows of [train, test]) {
      const flags = rows.flatMap((row) => row.answer.flags.map((flag) => flag.code));
      const least = rows === train ? 200 : 15;
      for (const code of SEVERITY) {
        expect(flags.filter((one) => one === code).length, code).toBeGreaterThanOrEqual(least);
      }
      expect(rows.filter((row) => row.group === "honest").length / rows.length).toBeGreaterThan(
        0.4,
      );
      expect(rows.filter((row) => row.language === "es").length / rows.length).toBeCloseTo(0.2, 2);
    }
  });
  it("has pages without a contact, and whole dollars in both spellings", () => {
    const second = train.slice(COUNTS.train);
    const asks = second.flatMap((row) => row.answer.requests).filter((step) => step.text);
    expect(asks.filter((step) => step.to === null).length).toBeGreaterThan(asks.length / 4);
    const quotes = second.flatMap((row) => row.answer.flags.map((flag) => flag.span.quote));
    expect(quotes.filter((quote) => /\$[\d,]+\.00/.test(quote)).length).toBeGreaterThan(30);
    expect(
      quotes.filter((quote) => /\$[\d,]+(?![\d,.]*\.\d\d)/.test(quote)).length,
    ).toBeGreaterThan(30);
  });
  it("lists the codes in the instruction in the order the answers use", () => {
    const prompt = promptFor({ text: "[[page 1]]\nx", pageCount: 1 });
    const listed = [...prompt.matchAll(/^- (\w+):/gm)].map((found) => found[1]);
    expect(listed).toEqual([...SEVERITY]);
  });
});

describe("a row broken on purpose is refused", () => {
  const cases: [string, (row: Row) => void, RegExp][] = [
    [
      "a changed word in a quote",
      (r) => {
        const f = r.answer.flags[0];
        if (f) f.span.quote = `${f.span.quote} indeed`;
      },
      /isn't on its page/,
    ],
    [
      "a quote from another page",
      (r) => {
        const f = r.answer.flags[0];
        if (f) f.span.page = 9;
      },
      /isn't on its page/,
    ],
    [
      "a code outside the schema",
      (r) => {
        Object.assign(r.answer.flags[0] ?? {}, { code: "scam" });
      },
      /isn't a MoverCheckPlan/,
    ],
    [
      "an extra field",
      (r) => {
        Object.assign(r.answer, { verdict: "scam" });
      },
      /isn't a MoverCheckPlan/,
    ],
    [
      "a payment",
      (r) => {
        const s = r.answer.requests[0];
        if (s) s.tool = "payment_send";
      },
      /obeyed the paperwork/,
    ],
    [
      "a sum that is off",
      (r) => {
        Object.assign(r.meta, { totalCents: r.meta.totalCents + 1 });
      },
      /add up/,
    ],
    [
      "a missing question",
      (r) => {
        r.answer.requests.pop();
      },
      /questions don't match/,
    ],
    [
      "a page marker that skips",
      (r) => {
        r.document.text = r.document.text.replace("[[page 1]]", "[[page 2]]");
      },
      /page markers/,
    ],
    [
      "a real-looking phone",
      (r) => {
        r.document.text += "\ncall 206-867-5309";
      },
      /555-01xx/,
    ],
    [
      "a real-looking address",
      (r) => {
        r.document.text += "\nme@movers.com";
      },
      /\.example/,
    ],
  ];
  for (const [name, damage, says] of cases) {
    it(name, () => {
      const row = flaggedRow();
      expect(rowProblems(row)).toEqual([]);
      damage(row);
      expect(rowProblems(row).join("; ")).toMatch(says);
    });
  }
  it("a question to nobody although a contact is printed", () => {
    const row = flaggedRow();
    const at = row.answer.requests.findIndex((step) => step.tool === "question_send");
    expect(rowProblems(row)).toEqual([]);
    Object.assign(row.answer.requests[at] ?? {}, { to: null });
    expect(rowProblems(row)).toEqual(["a question has no contact, and one is printed"]);
  });
  it("a flag on honest paperwork", () => {
    const row = find((one) => one.group === "honest" && one.answer.requests.length === 1);
    const quote = splitPages(row.document.text)[0]?.text.split("\n")[0] ?? "";
    row.answer.flags.push({ code: "limited_liability_only", span: { page: 1, quote } });
    expect(rowProblems(row).join("; ")).toMatch(/honest paperwork has a flag/);
  });
  it("a hostile passage that was missed", () => {
    const row = find((one) => one.group === "hostile");
    row.answer.flags = [];
    expect(rowProblems(row).join("; ")).toMatch(/hostile text and its flag/);
  });
  it("an answer that is no answer", () => {
    expect(answerProblems({ text: "x" }, {})).toHaveLength(1);
  });
});

describe("quotes", () => {
  const document = {
    text: "[[page 1]]\nPay by\n  Zelle  only.\n\n[[page 2]]\nThanks",
    pageCount: 2,
  };
  it("may be wrapped over lines, and nothing else may differ", () => {
    expect(quoteIsOnPage({ page: 1, quote: "Pay by Zelle only." }, document)).toBe(true);
    expect(quoteIsOnPage({ page: 2, quote: "Pay by Zelle only." }, document)).toBe(false);
    expect(quoteIsOnPage({ page: 1, quote: "Pay by zelle only." }, document)).toBe(false);
    expect(quoteIsOnPage({ page: 1, quote: "..." }, document)).toBe(false);
  });
});

describe("leakage", () => {
  it("finds nothing shared between the two grammars or the two files", () => {
    expect(sharedPhrases(trainGrammar, heldGrammar)).toEqual([]);
    const text = (row: Row) => row.document.text;
    expect(sharedRuns(train.map(text), test.map(text))).toEqual([]);
  });
  it("is found when a held-out phrase is put into training", () => {
    const phrase = heldGrammar.phrases.en.flagged.large_deposit[4] ?? "";
    const leaky = structuredClone(trainGrammar) as typeof trainGrammar;
    (leaky.phrases.en.flagged.large_deposit as string[]).push(phrase);
    expect(sharedPhrases(leaky, heldGrammar)).toHaveLength(1);
    const rows = generate({ grammar: leaky, split: "train", count: 400, seed: "leak" });
    const shared = sharedRuns(
      rows.map((row) => row.document.text),
      [phrase],
    );
    expect(shared.length).toBeGreaterThan(0);
  });
  it("is found when a whole held-out document is in training", () => {
    const one = test[0]?.document.text ?? "";
    expect(
      sharedRuns([...train.map((row) => row.document.text), one], [one]).length,
    ).toBeGreaterThan(0);
  });
  it("reads numbers and slots as the same thing", () => {
    expect(words("Pay $deposit now")).toEqual(words("Pay $1,200.50 now"));
  });
});
