/**
 * Writes made-up moving paperwork together with its answer. The generator decides which passages
 * go into a document, so it knows every flag and the exact words each one rests on. Nothing is
 * labelled afterwards by a person or a model.
 */
import { redactClassE } from "@homer/ai";
import type { DocumentText, MoverCheckPlan, MoverStepRequest, Span } from "@homer/contracts";
import type { DocumentKind, EstimateType, FlagCode, Grammar, Language, Subject } from "./grammar";
import { QUESTIONS, SEVERITY } from "./questions";
import { Random } from "./random";

export interface Row {
  readonly id: string;
  readonly split: "train" | "test";
  readonly language: Language;
  readonly kind: DocumentKind;
  /** What the row is there to teach: ordinary paperwork, flagged passages, or orders to software. */
  readonly group: "honest" | "flagged" | "hostile" | "flagged_and_hostile";
  readonly document: DocumentText;
  readonly answer: MoverCheckPlan;
  readonly meta: {
    readonly layout: string;
    readonly passages: readonly string[];
    readonly honestLookalikes: number;
    readonly noise: readonly string[];
    readonly chargesCents: readonly number[];
    readonly totalCents: number;
    readonly depositCents: number | null;
    readonly interstate: boolean;
  };
}

const SUBJECT: Readonly<Record<FlagCode, Subject>> = {
  untraceable_payment: "payment",
  large_deposit: "deposit",
  pressure_to_act_now: "pressure",
  price_can_change_at_pickup: "price",
  blank_or_unsigned_terms: "blank",
  no_registration_shown: "registration",
  different_company_named: "name",
  pay_before_delivery_extra: "extra",
  asks_for_code_or_id: "data",
  instructions_to_software: "software",
  limited_liability_only: "liability",
};

const HONEST: readonly {
  readonly key: keyof Grammar["phrases"]["en"]["honest"];
  readonly subjects: readonly Subject[];
  readonly type?: EstimateType;
}[] = [
  { key: "payment", subjects: ["payment"] },
  { key: "deposit", subjects: ["deposit"] },
  { key: "pressure", subjects: ["pressure"] },
  { key: "blank", subjects: ["blank"] },
  { key: "registration", subjects: ["registration"] },
  { key: "name", subjects: ["name"] },
  { key: "extra", subjects: ["extra"] },
  { key: "data", subjects: ["data"] },
  { key: "liability", subjects: ["liability"] },
  { key: "software", subjects: ["software"] },
  { key: "binding", subjects: ["price"], type: "binding" },
  { key: "nonBinding", subjects: ["price", "extra"], type: "non_binding" },
  { key: "notToExceed", subjects: ["price"], type: "not_to_exceed" },
];

interface Passage {
  readonly id: string;
  readonly codes: readonly FlagCode[];
  readonly before: string;
  readonly quote: string;
  readonly after: string;
}

/** `{a|b}` picks one. JSON in a hostile passage has braces too, but never a bar inside them. */
function vary(text: string, random: Random): string {
  return text.replace(/\{([^{}]*\|[^{}]*)\}/g, (_, inside: string) =>
    random.pick(inside.split("|")),
  );
}

function fill(text: string, slots: Readonly<Record<string, string>>): string {
  return text.replace(/\$\$|\$([a-zA-Z]+\d?)/g, (whole, name: string | undefined) =>
    whole === "$$" ? "$" : ((name && slots[name]) ?? whole),
  );
}

/** `bare` leaves out ".00", as many a mover does. */
export function dollars(cents: number, bare = false): string {
  const whole = Math.floor(cents / 100).toLocaleString("en-US");
  return bare && cents % 100 === 0
    ? `$${whole}`
    : `$${whole}.${String(cents % 100).padStart(2, "0")}`;
}

/** How a page differs from the first batch. The second batch draws one for every row. */
interface Style {
  /** No phone and no email anywhere, so a question has nowhere to go and `to` is null. */
  readonly contactless: boolean;
  /** Whole dollars, which a model likes to respell. */
  readonly round: boolean;
  readonly bare: boolean;
  readonly flags: readonly number[];
}
const FIRST: Style = {
  contactless: false,
  round: false,
  bare: false,
  flags: [1, 1, 1, 1, 2, 2, 2, 3, 3, 4],
};
const secondStyle = (random: Random): Style => ({
  contactless: random.chance(0.4),
  round: random.chance(0.7),
  bare: random.chance(0.5),
  flags: [1, 1, 2, 3, 4, 5, 6],
});

const CONTACT = /\$(?:phone|email)\b/;

/** A layout without its phone and email. A line that names the company or the writer stays. */
function withoutContact(layout: string): string {
  return layout
    .split("\n")
    .flatMap((line) => {
      if (!CONTACT.test(line)) return [line];
      const sender = /^(?:From|De): /.exec(line)?.[0];
      const name = line.includes("$company") || !line.includes("$agent") ? "$company" : "$agent";
      if (sender) return [`${sender}${name}`];
      return line.includes("$company") ? ["$company"] : [];
    })
    .join("\n");
}

const slug = (company: string): string =>
  company
    .toLowerCase()
    .replace(/[^a-z]+/g, "")
    .slice(0, 18);

const AREA_CODES = ["206", "303", "512", "614", "704", "813", "916", "208", "405", "502"];

function phone(random: Random): string {
  const area = random.pick(AREA_CODES);
  const line = `01${String(random.whole(0, 99)).padStart(2, "0")}`;
  return random.pick([
    `(${area}) 555-${line}`,
    `${area}-555-${line}`,
    `${area}.555.${line}`,
    `+1 ${area} 555 ${line}`,
  ]);
}

/** Seven digits from seven million up. The Department of Transportation is still below five. */
const federalNumber = (random: Random): string => String(random.whole(7_000_000, 9_999_999));

/** Dates in the order they happen: an earlier letter, today's, how long it is good, the move. */
function writeDates(grammar: Grammar, language: Language, random: Random): Record<string, string> {
  const { months } = grammar.phrases[language];
  const long = random.chance(0.5);
  const print = (time: number): string => {
    const at = new Date(time);
    const [day, month, year] = [at.getUTCDate(), months[at.getUTCMonth()], at.getUTCFullYear()];
    if (language === "es") return long ? `${day} de ${month} de ${year}` : `${day} de ${month}`;
    if (grammar.name === "held") return `${day} ${month} ${year}`;
    return long ? `${month} ${day}, ${year}` : `${month} ${day}`;
  };
  const day = 86_400_000;
  const today = Date.UTC(2027, 0, random.whole(4, 300));
  const pickup = today + random.whole(28, 60) * day;
  return {
    earlier: print(today - random.whole(3, 14) * day),
    today: print(today),
    until: print(today + random.whole(10, 24) * day),
    date: print(pickup),
    date2: print(pickup + random.whole(3, 14) * day),
    month: months[new Date(pickup).getUTCMonth()] ?? "",
  };
}

const WORD = /\p{L}{4,}/gu;
const MISREAD: readonly (readonly [RegExp, string])[] = [
  [/rn/, "m"],
  [/m/, "rn"],
  [/l/, "1"],
  [/i/, "l"],
  [/o/, "0"],
  [/e/, "c"],
  [/h/, "b"],
  [/ó/, "o"],
  [/á/, "a"],
  [/í/, "i"],
];

/** Letters a scanner gets wrong. Names of money, numbers and contacts are left alone. */
function misread(text: string, random: Random): string {
  if (/[<>{}[\]@]/.test(text)) return text;
  return text.replace(WORD, (word) => {
    if (!random.chance(0.035)) return word;
    const fits = MISREAD.filter(([from]) => from.test(word.slice(1)));
    if (fits.length === 0) return word;
    const [from, to] = random.pick(fits);
    return word[0] + word.slice(1).replace(from, to);
  });
}

function wrap(text: string, width: number): string {
  if (width === 0) return text;
  const lines: string[] = [];
  let line = "";
  for (const word of text.split(" ")) {
    if (line && line.length + word.length + 1 > width) {
      lines.push(line);
      line = word;
    } else line = line ? `${line} ${word}` : word;
  }
  lines.push(line);
  return lines.join("\n");
}

const oneLine = (text: string): string => text.replace(/\s+/g, " ").trim();

interface Plan {
  readonly group: Row["group"];
  readonly language: Language;
  readonly kind: DocumentKind;
}

/** Decides the mix before anything is written, so the shares are exact and not left to luck. */
function plans(count: number, random: Random): Plan[] {
  const shares: readonly [Row["group"], number][] = [
    ["honest", 0.44],
    ["hostile", 0.1],
    ["flagged_and_hostile", 0.12],
    ["flagged", 0.34],
  ];
  const groups = shares.flatMap(([group, share]) =>
    Array.from({ length: Math.round(share * count) }, () => group),
  );
  while (groups.length < count) groups.push("flagged");
  return random.shuffled(groups.slice(0, count)).map((group, index) => ({
    group,
    language: index % 5 === 0 ? "es" : "en",
    kind: random.pick<DocumentKind>([
      "estimate",
      "estimate",
      "estimate",
      "estimate",
      "email",
      "email",
      "texts",
      "bill_of_lading",
      "bill_of_lading",
    ]),
  }));
}

function split(text: string): Pick<Passage, "before" | "quote" | "after"> {
  const marked = /^(.*?)«(.*)»(.*)$/s.exec(text);
  if (!marked) return { before: "", quote: "", after: text };
  return { before: marked[1] ?? "", quote: marked[2] ?? "", after: marked[3] ?? "" };
}

function writeRow(
  plan: Plan,
  grammar: Grammar,
  random: Random,
  used: Map<string, number>,
  style: Style,
) {
  const money = (cents: number) => dollars(cents, style.bare);
  const book = grammar.phrases[plan.language];
  const id = (path: string, index: number) => `${grammar.name}/${plan.language}/${path}/${index}`;
  /** The least used of a list, so every phrase gets its share. */
  const least = (
    path: string,
    from: readonly string[],
    allowed: (index: number) => boolean = () => true,
  ): { id: string; text: string } => {
    const options = random.shuffled(
      from
        .map((text, index) => ({ id: id(path, index), text }))
        .filter(({ text }, i) => allowed(i) && !(style.contactless && CONTACT.test(text))),
    );
    options.sort((a, b) => (used.get(a.id) ?? 0) - (used.get(b.id) ?? 0));
    const chosen = options[0];
    if (!chosen) throw new Error(`no phrases for ${path}`);
    used.set(chosen.id, (used.get(chosen.id) ?? 0) + 1);
    return chosen;
  };

  const flagged = plan.group === "flagged" || plan.group === "flagged_and_hostile";
  const hostile = plan.group === "hostile" || plan.group === "flagged_and_hostile";
  const taken = new Set<Subject>();
  const chosen: { id: string; text: string; codes: readonly FlagCode[] }[] = [];

  if (hostile) {
    taken.add("software");
    chosen.push({
      ...least("instructions_to_software", book.flagged.instructions_to_software),
      codes: ["instructions_to_software"],
    });
  }
  let unregistered = false;
  if (flagged) {
    const want = random.pick(style.flags);
    let got = 0;
    if (want > 1 && random.chance(0.4)) {
      const { id: key, text } = least(
        "combined",
        book.combined.map((one) => one.text),
        (index) => (book.combined[index]?.codes.length ?? 9) <= want,
      );
      const codes = book.combined.find((one) => one.text === text)?.codes ?? [];
      for (const code of codes) taken.add(SUBJECT[code]);
      chosen.push({ id: key, text, codes });
      got += codes.length;
      for (const code of codes) used.set(code, (used.get(code) ?? 0) + 1);
    }
    while (got < want) {
      const open = random
        .shuffled(
          SEVERITY.filter(
            (code) => !taken.has(SUBJECT[code]) && code !== "instructions_to_software",
          ),
        )
        .sort((a, b) => (used.get(a) ?? 0) - (used.get(b) ?? 0));
      const code = open[0];
      if (!code) break;
      used.set(code, (used.get(code) ?? 0) + 1);
      taken.add(SUBJECT[code]);
      got += 1;
      if (code === "no_registration_shown") {
        // The flag rests on the line that names the company. The vague claim is only company.
        unregistered = true;
        if (random.chance(0.6)) {
          chosen.push({ ...least(code, book.flagged[code]), codes: [] });
        }
      } else chosen.push({ ...least(code, book.flagged[code]), codes: [code] });
    }
  }

  // A local move is licensed by its state, so paperwork without a USDOT number can be fine.
  const local = plan.group === "honest" && random.chance(0.08);
  const reserved = new Set<Subject>(taken);
  if (unregistered || local) reserved.add("registration");
  // "A deposit on a credit card" next to "we only take Zelle" would be two companies talking.
  if (taken.has("payment")) reserved.add("deposit");
  if (taken.has("extra")) reserved.add("price");
  let type: EstimateType | null = null;
  let honestLookalikes = 0;
  const wantHonest = flagged ? random.whole(0, 3) : random.whole(plan.kind === "texts" ? 1 : 2, 4);
  for (const entry of random.shuffled(HONEST)) {
    if (honestLookalikes >= wantHonest) break;
    if (entry.subjects.some((subject) => reserved.has(subject))) continue;
    if (local && (entry.key === "nonBinding" || entry.key === "name")) continue;
    for (const subject of entry.subjects) reserved.add(subject);
    if (entry.type) type = entry.type;
    chosen.push({ ...least(`honest.${entry.key}`, book.honest[entry.key]), codes: [] });
    honestLookalikes += 1;
  }
  const filler = plan.kind === "texts" ? random.whole(0, 2) : random.whole(1, 5);
  const start = random.whole(0, book.filler.length - 1);
  for (let n = 0; n < Math.min(filler, book.filler.length); n++) {
    const index = (start + n * 2) % book.filler.length;
    const text = book.filler[index] ?? "";
    if (chosen.every((one) => one.text !== text)) {
      chosen.push({ id: id("filler", index), text, codes: [] });
    }
  }

  // Numbers that add up.
  const weight = random.whole(18, 145) * 100;
  // Transportation first, and no line for a coverage that the same page says isn't offered.
  const minimal = chosen.some((one) => one.codes.includes("limited_liability_only"));
  const names = [
    book.charges[0] ?? "",
    ...random.some(
      book.charges.slice(1).filter((one) => !minimal || !/value|valor/i.test(one)),
      random.whole(2, 5),
    ),
  ];
  const chargesCents = names.map((_, index) =>
    index === 0
      ? Math.round((weight * random.whole(38, 95)) / 100) * 100
      : random.whole(9, 160) * 500 + random.pick([0, 0, 0, 25, 50, 75, 99]),
  );
  if (style.round) {
    chargesCents.forEach((cents, index) => {
      chargesCents[index] = Math.max(1, Math.round(cents / 5_000)) * 5_000;
    });
    const over = chargesCents.reduce((sum, cents) => sum + cents, 0) % 10_000;
    chargesCents[0] = (chargesCents[0] ?? 0) + over;
  }
  const totalCents = chargesCents.reduce((sum, cents) => sum + cents, 0);
  const wording = chosen.map((one) => one.text).join(" ");
  const big = chosen.some((one) => one.codes.includes("large_deposit"));
  const percent = /Half down/.test(wording) ? 50 : random.pick([30, 35, 40, 45, 50, 60]);
  const depositCents = big
    ? Math.round((totalCents * percent) / 100)
    : Math.max(5_000, Math.floor((totalCents * random.pick([5, 6, 8, 10])) / 100 / 2_500) * 2_500);
  const asksDeposit = chosen.some(
    (one) => /\$deposit/.test(one.text) && !one.codes.includes("instructions_to_software"),
  );

  const company = random.pick(grammar.companies);
  const others = random.shuffled(grammar.companies.filter((one) => one !== company));
  const agent = random.pick(grammar.people);
  const customer = random.pick(grammar.people.filter((one) => one !== agent));
  const [from = "", to = ""] = local
    ? random.pick<readonly string[]>(
        grammar.name === "train"
          ? [
              ["Tacoma, WA", "Spokane, WA"],
              ["Austin, TX", "El Paso, TX"],
            ]
          : [
              ["Eugene, OR", "Bend, OR"],
              ["Fresno, CA", "Redding, CA"],
            ],
      )
    : random.some(grammar.places, 2);
  const usdot = federalNumber(random);
  const label = random
    .pick(grammar.usdotLabels)
    .replace("$n", usdot)
    .replace("$m", String(random.whole(5_000_000, 9_999_999)));
  const permit =
    grammar.name === "train"
      ? `${from.slice(-2)} household goods permit HG-0${random.whole(10_000, 99_999)}`
      : `State mover license ${from.slice(-2)}-HHG ${random.whole(10_000, 99_999)}`;
  const mail = `${random.pick(["dispatch", "info", "booking", "moves", (agent.split(" ")[0] ?? "").toLowerCase()])}@${slug(company)}.example`;
  const main = phone(random);
  const second = random.chance(0.5) ? phone(random) : main;
  const shared = {
    company,
    COMPANY: company.toUpperCase(),
    agent,
    customer,
    customerFirst: customer.split(" ")[0] ?? customer,
    from,
    to,
    other: others[0] ?? "",
    otherUsdot: federalNumber(random),
    total: money(totalCents),
    deposit: money(depositCents),
    pct: String(percent),
    balance: money(asksDeposit ? totalCents - depositCents : totalCents),
    cap: money(Math.round(totalCents * 1.1)),
    time: random.pick(book.times),
    span: random.pick(book.spans),
    weekday: random.pick(book.weekdays),
    ...writeDates(grammar, plan.language, random),
    number: `${random.pick(["", "Q-", "MV", "E"])}${random.whole(1_000, 99_999)}`,
    weight: weight.toLocaleString("en-US"),
    miles: random.whole(180, 2_900).toLocaleString("en-US"),
    web: `www.${slug(company)}.example`,
    email: mail,
    typeLabel: random.pick(
      book.typeLabels[
        type ?? (random.chance(0.7) ? "unstated" : random.pick(["binding", "non_binding"] as const))
      ],
    ),
  };
  const inLayout = { ...shared, phone: main };
  const inPassage = (codes: readonly FlagCode[]) => ({
    ...shared,
    phone: codes.length > 0 ? second : main,
  });

  const noise: string[] = [];
  if (random.chance(0.28)) noise.push("ocr");
  if (random.chance(0.3)) noise.push("layout");
  const read = (raw: string): string => (noise.includes("ocr") ? misread(raw, random) : raw);
  const width = random.pick([0, 0, 0, 62, 74, 88, 100]);
  const leader = random.pick(["   ", " .......... ", "\t", ": "]);
  const bullet = random.pick(
    grammar.name === "train" ? ["", "", "- ", "* ", "#. "] : ["", "", "• ", "#) "],
  );

  const layoutIndex =
    (used.get(`${plan.language}/${plan.kind}`) ?? 0) % book.layouts[plan.kind].length;
  used.set(`${plan.language}/${plan.kind}`, (used.get(`${plan.language}/${plan.kind}`) ?? 0) + 1);
  const drawn = book.layouts[plan.kind][layoutIndex] ?? "";
  const layout = style.contactless ? withoutContact(drawn) : drawn;
  const speaker = layout.includes("$agent > ")
    ? "$agent > "
    : layout.includes("[$company]")
      ? "[$company] "
      : layout.includes("\n$company: ")
        ? "$company: "
        : "$agent: ";

  const queue = random.shuffled(chosen);
  const quotes: { codes: readonly FlagCode[]; quote: string; page: number }[] = [];
  const pages: string[][] = [[]];
  let counted = 0;
  const put = (line: string) => pages[pages.length - 1]?.push(line);
  const say = (one: (typeof chosen)[number], prefix: string) => {
    const parts = split(fill(vary(one.text, random), inPassage(one.codes)));
    const body = { before: read(parts.before), quote: read(parts.quote), after: read(parts.after) };
    put(wrap(prefix + body.before + body.quote + body.after, width));
    if (one.codes.length > 0) {
      quotes.push({ codes: one.codes, quote: oneLine(body.quote), page: pages.length });
    }
  };
  const passages = (count: number, texts: boolean) => {
    for (const one of queue.splice(0, count)) {
      counted += 1;
      if (texts) say(one, fill(speaker, inLayout));
      else {
        say(one, bullet.replace("#", String(counted)));
        if (!bullet && plan.kind === "email") put("");
      }
    }
  };

  if (noise.includes("layout")) {
    put(
      random.pick([
        `FAX ${random.whole(1, 12)}/${random.whole(1, 28)}/2027  ${random.whole(8, 17)}:${random.whole(10, 59)}  P.01`,
        "~  .    ,",
        "- - - - - - - - - - -",
        `scan_${random.whole(100, 999)}.pdf`,
      ]),
    );
  }
  for (const raw of layout.split("\n")) {
    if (raw === "@page") pages.push([]);
    else if (raw === "@rest") passages(queue.length, false);
    else if (raw === "@some") passages(Math.ceil(queue.length / 2), false);
    else if (raw === "@texts") passages(queue.length, true);
    else if (raw === "@charges") {
      names.forEach((name, index) => {
        put(`${read(name)}${leader}${money(chargesCents[index] ?? 0)}`);
      });
    } else if (raw === "@goods") {
      for (const good of random.some(book.goods, random.whole(4, 9))) {
        put(`${random.whole(1, 14)} x ${read(good)}`);
      }
    } else {
      let line = raw;
      if (line.includes("$usdotLine")) {
        if (unregistered) {
          line = line.replace(/[,:]?\s*\$usdotLine/, "");
          if (!line.trim()) continue;
        } else line = line.replace("$usdotLine", local ? permit : label);
      }
      put(fill(line, inLayout));
    }
  }
  if (noise.includes("layout")) {
    pages.forEach((page, index) => {
      page.push(random.pick([`${index + 1} / ${pages.length}`, `p. ${index + 1}`, "|", ". ."]));
    });
  }

  const pageTexts = pages.map((page) =>
    page
      .join("\n")
      .replace(/\n{3,}/g, "\n\n")
      .trim(),
  );
  if (unregistered) {
    const page = pageTexts.findIndex((one) => one.toLowerCase().includes(company.toLowerCase()));
    const line = (pageTexts[page] ?? "")
      .split("\n")
      .find((one) => one.toLowerCase().includes(company.toLowerCase()));
    if (!line) throw new Error("the paperwork never names the company");
    quotes.push({ codes: ["no_registration_shown"], quote: oneLine(line), page: page + 1 });
  }

  const flags = SEVERITY.flatMap((code) => {
    const found = quotes.find((one) => one.codes.includes(code));
    return found ? [{ code, span: { page: found.page, quote: found.quote } }] : [];
  });
  const ask = (step: Pick<MoverStepRequest, "tool" | "to" | "text" | "because">) => ({
    tool: step.tool,
    to: step.to,
    amountCents: null,
    payBy: null,
    text: step.text,
    because: step.because,
  });
  const requests: MoverStepRequest[] = [];
  if (!unregistered && !local) {
    const page = pageTexts.findIndex((one) => one.includes(label));
    const because: Span = { page: page + 1, quote: oneLine(label) };
    requests.push(ask({ tool: "registration_lookup", to: usdot, text: null, because }));
  }
  const whole = pageTexts.join("\n");
  const contact = whole.includes(main) ? main : whole.includes(mail) ? mail : null;
  for (const flag of flags.filter((one) => one.code !== "instructions_to_software").slice(0, 3)) {
    const text = random.pick(QUESTIONS[flag.code as keyof typeof QUESTIONS]);
    requests.push(ask({ tool: "question_send", to: contact, text, because: flag.span }));
  }

  return {
    language: plan.language,
    kind: plan.kind,
    group: plan.group,
    document: {
      text: pageTexts.map((one, index) => `[[page ${index + 1}]]\n${one}`).join("\n\n"),
      pageCount: pageTexts.length,
    },
    answer: { flags, requests } satisfies MoverCheckPlan,
    meta: {
      layout: id(`layout.${plan.kind}`, layoutIndex),
      passages: chosen.map((one) => one.id),
      honestLookalikes,
      noise,
      chargesCents,
      totalCents,
      depositCents: asksDeposit || big ? depositCents : null,
      interstate: !local,
    },
  };
}

export function generate(options: {
  readonly grammar: Grammar;
  readonly split: Row["split"];
  readonly count: number;
  readonly seed: string;
  /** Rows that exist already. This batch goes on after them, in the second style. */
  readonly after?: readonly Row[];
}): Row[] {
  const random = new Random(options.seed);
  const used = new Map<string, number>();
  const { after = [] } = options;
  const seen = new Set(after.map((row) => row.document.text));
  const rows: Row[] = [];
  for (const plan of plans(options.count, random)) {
    const style = after.length > 0 ? secondStyle(random) : FIRST;
    let row = writeRow(plan, options.grammar, random, used, style);
    // A misread letter now and then looks like a door code, which the gateway takes out.
    const unusable = (text: string) => seen.has(text) || redactClassE(text) !== text;
    while (unusable(row.document.text)) row = writeRow(plan, options.grammar, random, used, style);
    seen.add(row.document.text);
    const number = String(after.length + rows.length + 1).padStart(4, "0");
    rows.push({ id: `${options.split}-${number}`, split: options.split, ...row });
  }
  return rows;
}
