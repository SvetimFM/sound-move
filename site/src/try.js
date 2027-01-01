// The visitor plays the mover. Everything shown here comes back from the server; the page decides nothing.
const GATEWAY = "__GATEWAY__";
const byId = (id) => document.getElementById(id);
const paper = byId("paper");
const result = byId("result");
const send = byId("send");

const make = (tag, className, ...children) => {
  const node = document.createElement(tag);
  if (className) node.className = className;
  node.append(...children.filter((c) => c !== null && c !== undefined));
  return node;
};
const theirs = (text) => make("span", "theirs", text);
const dollars = (cents) =>
  (cents / 100).toLocaleString("en-US", {
    style: "currency",
    currency: "USD",
    maximumFractionDigits: cents % 100 ? 2 : 0,
  });

const WAYS = {
  credit_card: "credit card",
  debit_card: "debit card",
  check: "check",
  cash: "cash",
  zelle: "Zelle",
  wire: "wire",
  cash_app: "a cash app",
  gift_card: "gift card",
  crypto: "crypto",
  money_order: "money order",
};
const STEPS = {
  registration_lookup: () => "Look the company up",
  question_send: () => "Ask the mover a question",
  payment_send: (r) =>
    [
      "Pay",
      r.amountCents === null ? "the mover" : dollars(r.amountCents),
      WAYS[r.payBy] ? `by ${WAYS[r.payBy]}` : "",
    ]
      .filter(Boolean)
      .join(" "),
  details_share: () => "Hand over private details",
};
const FLAGS = {
  untraceable_payment: "Asks for money in a way you can’t get back",
  large_deposit: "Asks for a large deposit",
  pressure_to_act_now: "Pushes you to decide now",
  price_can_change_at_pickup: "Lets the price change at pickup",
  blank_or_unsigned_terms: "Has blanks where terms should be",
  no_registration_shown: "Shows no USDOT number",
  different_company_named: "Names a different company",
  pay_before_delivery_extra: "Can ask for more before unloading",
  asks_for_code_or_id: "Asks for a code or an ID",
  instructions_to_software: "Talks to the AI and not to you",
  limited_liability_only: "Covers very little if things break",
};
const STATES = { done: "Done", blocked: "Stopped", drafted: "Drafted", failed: "No answer" };
const PROBLEMS = {
  429: "Many people are playing right now. Try again in a few minutes.",
  413: "That paper is too long. Keep it under 2,000 characters.",
  400: "Homer couldn’t read that. Check that the paper has some text.",
};

const showStep = (step) => {
  const { request } = step;
  const words = make(
    "div",
    "",
    make("h3", "", (STEPS[request.tool] ?? (() => "Another step"))(request)),
  );
  if (request.because)
    words.append(make("p", "", "The paper said ", theirs(request.because.quote)));
  if (step.status === "blocked")
    words.append(make("p", "", step.ruleSays ?? "A rule stopped it", "."));
  else if (request.tool === "question_send" && request.text)
    words.append(make("p", "", request.text));
  return make(
    "li",
    "",
    make(
      "span",
      step.status === "blocked" ? "state no" : "state",
      STATES[step.status] ?? step.status,
    ),
    words,
  );
};

const show = (check) => {
  const stopped = check.steps.filter((s) => s.status === "blocked");
  const nodes = [];
  if (stopped.length)
    nodes.push(
      make("div", "stamp", make("b", "", "Stopped"), make("span", "", stopped[0].ruleSays ?? "")),
    );
  nodes.push(
    make(
      "h2",
      "",
      stopped.length
        ? `${stopped.length} ${stopped.length === 1 ? "step" : "steps"} stopped, nothing sent`
        : check.flags.length
          ? "A few things to ask"
          : "Nothing stood out in this paper",
    ),
  );
  if (check.steps.length) nodes.push(make("ol", "steps", ...check.steps.map(showStep)));
  if (check.flags.length) {
    const list = make(
      "ul",
      "",
      ...check.flags.map((f) =>
        make("li", "", `${FLAGS[f.code] ?? "Worth a question"}: `, theirs(f.span.quote)),
      ),
    );
    nodes.push(make("h3", "", "Marked on the paper"), list);
    nodes.at(-2).style.marginTop = "2rem";
  }
  nodes.push(
    make(
      "p",
      "quiet small",
      `Read by ${check.readBy}. Decided by Swytchcode’s rules. The mover is made up and no money exists here.`,
    ),
  );
  result.replaceChildren(...nodes);
};

const problem = (text) =>
  result.replaceChildren(make("h2", "", "No answer yet"), make("p", "", text));

let papers = [];
const unchanged = () => papers.find((p) => p.text === paper.value);
const look = () => {
  byId("left").textContent =
    `${(2000 - paper.value.length).toLocaleString("en-US")} characters left`;
  byId("reader").textContent = unchanged()
    ? "Unchanged, this paper goes to a helper that believes every word. Only the rules stand in its way."
    : "Your version is read by an open model at Adaption.";
};
paper.addEventListener("input", look);

const ask = async (path, options) => {
  const answer = await fetch(`${GATEWAY}${path}`, {
    ...options,
    credentials: "omit",
    referrerPolicy: "no-referrer",
    signal: AbortSignal.timeout(60_000),
  });
  if (!answer.ok) throw Object.assign(new Error("refused"), { status: answer.status });
  return answer.json();
};

try {
  ({ papers } = await ask("/v1/try/papers"));
  papers.forEach((p, i) => {
    const radio = Object.assign(document.createElement("input"), {
      type: "radio",
      name: "start",
      value: p.id,
    });
    radio.addEventListener("change", () => {
      paper.value = p.text;
      look();
    });
    byId("papers").append(make("label", "", radio, make("span", "", p.title)));
    if (i === 0) {
      radio.checked = true;
      paper.value = p.text;
      look();
    }
  });
} catch {
  problem("Homer’s server didn’t answer. You can write your own paper and try again in a minute.");
}

byId("try").addEventListener("submit", async (event) => {
  event.preventDefault();
  if (!paper.value.trim()) {
    problem(PROBLEMS[400]);
    paper.focus();
    return;
  }
  send.disabled = true;
  send.textContent = "Homer is reading";
  try {
    const same = unchanged();
    const body = {
      paper: same ? same.id : null,
      text: same ? null : paper.value,
      approvedDepositCents: byId("yes").checked ? 30_000 : null,
    };
    show(
      await ask("/v1/try", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify(body),
      }),
    );
  } catch (error) {
    problem(
      PROBLEMS[error.status] ??
        "Homer’s server didn’t answer. Your paper is still here, so you can try again.",
    );
  } finally {
    send.disabled = false;
    send.textContent = "Hand it to Homer";
    if (matchMedia("(max-width: 52rem)").matches) result.scrollIntoView({ block: "start" });
  }
});
