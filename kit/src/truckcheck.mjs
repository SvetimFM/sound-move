// A private comparison at the vehicle. Nothing here makes a company check,
// changes a mover or decides who can take a shipment.
import * as E from "./engine.mjs";
import * as Identity from "./identity.mjs";
import * as TT from "./truckwords.mjs";

const { choices, words } = TT;
const routes = { washington: "washington", interstate: "interstate", state: "otherState" };
export function text(key, spanish = false) {
  return words[key][spanish ? 1 : 0];
}

function registration(raw) {
  if (typeof raw !== "string" || raw.length > 64 || /[^ -~]/.test(raw)) return null;
  const s = raw.trim().toUpperCase();
  if (!s) return "";
  if (/^T?HG/.test(s)) {
    const permit = Identity.canonical("wa", s);
    return permit ? `wa-${permit}` : null;
  }
  if (!/^US ?DOT/.test(s)) return null;
  const digits = Identity.canonical("us", s);
  if (!digits || digits.length > 8) return null;
  return `us-${digits}`;
}
function unit(raw, numbers) {
  if (typeof raw !== "string" || raw.length > 24 || /[^ -~]/.test(raw)) return null;
  const x = raw.trim().toUpperCase();
  if (!x) return "";
  if (
    !/^[A-Z0-9]{1,8}(?:-[A-Z0-9]{1,6})?$/.test(x) ||
    x.length > 12 ||
    !/[1-9]/.test(x) ||
    /^(?:US|DOT|T?HG|MC|VIN|ICC|PIN|CODE)/.test(x) ||
    x.replace(/\D/g, "").length > 6
  )
    return null;
  if (numbers.some((n) => n && n.replace(/\D/g, "") === x)) return null;
  return x;
}
function name(raw) {
  if (typeof raw !== "string" || raw.length > 100 || /[0-9]{5}/.test(raw)) return null;
  return Identity.canonical("name", raw);
}

export function reference(terms = null) {
  if (!terms) return { paperName: "", paperRegistration: "", hint: null };
  const { role, vendor, carrier, identifier } = terms;
  const isSeller = role === "carrier";
  const one = isSeller && (!carrier || (name(vendor) && name(vendor) === name(carrier)));
  const who = one ? vendor : !isSeller ? carrier : null;
  const hint = isSeller
    ? one
      ? null
      : "twoNames"
    : !carrier
      ? "roleGap"
      : role === "broker"
        ? "brokerHint"
        : "unsureRole";
  return {
    paperName: who && name(who) ? who : "",
    paperRegistration: one && identifier && registration(identifier) ? identifier : "",
    hint,
  };
}

export function start(ref = reference(), route = "unknown") {
  return {
    route,
    vehicle: "notSeen",
    changes: [],
    paperName: ref.paperName,
    paperRegistration: ref.paperRegistration,
    truckName: "",
    truckRegistration: "",
    paperUnit: "",
    truckUnit: "",
  };
}
function read(input) {
  if (
    !choices.route.includes(input.route) ||
    !choices.vehicle.includes(input.vehicle) ||
    !Array.isArray(input.changes) ||
    input.changes.some((k) => !choices.changes.includes(k))
  )
    throw new Error("Check the selected answers.");
  const form = {
    route: input.route,
    vehicle: input.vehicle,
    changes: Object.freeze(choices.changes.filter((k) => input.changes.includes(k))),
  };
  for (const field of choices.fields) {
    if (typeof input[field] !== "string" || input[field].length > 256)
      throw new Error("Use only short business details.");
    form[field] = input[field];
  }
  return Object.freeze(form);
}
function compare(a, b, reg = false) {
  if (a === null || b === null) return "unreadable";
  if (!a || !b) return "missing";
  if (reg && a.slice(0, 2) !== b.slice(0, 2)) return "mixed";
  return a === b ? "looksSame" : "different";
}
function details(input, ref) {
  const own = input.vehicle === "ownRental";
  const a = registration(input.paperRegistration),
    b = registration(input.truckRegistration);
  const result = own
    ? []
    : [
        compare(name(input.paperName), name(input.truckName)),
        compare(a, b, true),
        compare(unit(input.paperUnit, [a, b]), unit(input.truckUnit, [a, b])),
      ];
  const changes = new Set(input.changes);
  const differs = result.includes("different") || result.includes("mixed");
  const earlierOffer =
    !own &&
    Boolean(
      (ref.paperName && name(ref.paperName) !== name(input.paperName)) ||
        (ref.paperRegistration && registration(ref.paperRegistration) !== a),
    );
  const issues = own
    ? []
    : [
        ...(earlierOffer ? ["changedFromOffer"] : []),
        ...(input.route === "interstate" && [a, b].some((v) => v?.startsWith("wa-"))
          ? ["stateOnly"]
          : []),
        ...(input.route === "washington" && [a, b].some((v) => v?.startsWith("us-"))
          ? ["needPermit"]
          : []),
      ];
  const alerts = [];
  if (changes.has("pressure") || changes.has("newPayee")) alerts.push("payment");
  if (changes.has("alreadyLoaded")) alerts.push("loaded");
  if (changes.has("importantBlank") || changes.has("noCopy")) alerts.push("documents");
  if (differs || earlierOffer) alerts.push("resolve");
  if (["rented", "unclear", "differentTruck"].includes(input.vehicle)) alerts.push("inspect");
  if (changes.has("newPrice")) alerts.push("money");
  return { pairs: result, issues, alerts, earlierOffer, own };
}

// Keep category names from completed comparisons. A typing mistake or an
// unfinished pair by itself does not create a second, historical discrepancy.
function findings(input, r, inNote = false) {
  const keys = [];
  const differences = ["logName", "logRegistration", "logUnit"];
  for (const [i, k] of r.pairs.entries())
    if (k === "different" || k === "mixed") keys.push(differences[i]);
  if (
    (inNote && r.pairs.some((k) => ["missing", "unreadable", "mixed"].includes(k))) ||
    r.issues.some((k) => k !== "changedFromOffer")
  )
    keys.push("logOpen");
  if (r.issues.includes("changedFromOffer")) keys.push("logOffer");
  const changes = {
    newPrice: "logCost",
    newPayee: "logPayee",
    pressure: "logPressure",
    importantBlank: "logBlank",
    noCopy: "logCopy",
    alreadyLoaded: "logLoaded",
  };
  for (const k of input.changes) keys.push(changes[k]);
  if (!inNote && ["rented", "unclear", "differentTruck"].includes(input.vehicle))
    keys.push("logVehicle");
  return keys;
}

function context(book, now) {
  if (!book) return null;
  const o = E.chosen(book);
  const check = E.handoff(book, o, now);
  return {
    stage: book.stage,
    profile: book.profile,
    selected: book.selected,
    terms: o?.terms ?? null,
    // Any new independent check, including one from a different device or file,
    // needs a fresh look. Nothing from these records goes in the note.
    checks: book.checks,
    history: check.concerns,
    gaps: o ? check.gaps : [],
  };
}

export class TruckCheck {
  #source;
  #companies;
  #key;
  #revision = 0;
  #saved = false;
  #reference;
  #input;
  #earlier = new Set();
  #denied = false;
  #independent = false;
  #office = "pending";
  #changed = false;
  #checked = false;
  #prior;
  #gaps;
  #route;
  #role;
  constructor(book = null, now = new Date()) {
    const base = context(book, now);
    this.#source = book;
    this.#key = JSON.stringify(base);
    this.#prior = Boolean(base?.history.length);
    this.#gaps = Boolean(base?.gaps.length);
    this.#role = base?.terms?.role ?? null;
    this.#companies = Object.freeze({
      seller: name(base?.terms?.vendor) ? base.terms.vendor : "",
      carrier: name(base?.terms?.carrier) ? base.terms.carrier : "",
    });
    this.#route = routes[base?.profile ? E.route(base.profile).key : ""] ?? "unknown";
    this.#reference = Object.freeze(reference(base?.terms));
    this.#input = read(start(this.#reference, this.#route));
  }
  get privateMove() {
    return this.#source !== null;
  }
  get input() {
    return this.#input;
  }
  get reference() {
    return this.#reference;
  }
  get companies() {
    return this.#companies;
  }
  get role() {
    return this.#role;
  }
  get office() {
    return this.#office;
  }
  get independent() {
    return this.#independent;
  }
  get isChecked() {
    return this.#checked;
  }
  update(next) {
    const value = read(next);
    if (this.#checked && JSON.stringify(this.#input) !== JSON.stringify(value)) {
      const before = details(this.#input, this.#reference);
      for (const k of findings(this.#input, before)) this.#earlier.add(k);
      if (this.#office === "denied") this.#denied = true;
      this.#changed = this.#changed || this.#independent || this.#office !== "pending";
      this.#office = "pending";
      this.#independent = false;
    }
    this.#input = value;
    this.#checked = true;
    this.#revision++;
  }
  confirmSource(on) {
    if (!this.#checked || this.#independent === on) return;
    this.#revision++;
    this.#independent = on === true;
    if (this.#office === "confirmed") {
      this.#office = "pending";
      this.#changed = true;
    }
  }
  answer(office) {
    if (!this.#checked || !choices.office.includes(office)) return;
    if (this.#office === "denied") this.#denied = true;
    this.#revision++;
    this.#office = office;
    this.#changed = false;
  }
  reset() {
    this.#revision++;
    this.#saved = false;
    this.#earlier.clear();
    this.#denied = false;
    this.#independent = false;
    this.#office = "pending";
    this.#changed = false;
    this.#checked = false;
    this.#input = read(start(this.#reference, this.#route));
  }

  get result() {
    const d = details(this.#input, this.#reference);
    const answered = this.#office === "confirmed" && this.#independent;
    const denied = this.#office === "denied";
    const earlierDenial = this.#denied && !denied;
    const earlier = this.#earlier.size > 0;
    const active = new Set([...findings(this.#input, d), ...findings(this.#input, d, true)]);
    const previous = choices.history.filter((k) => this.#earlier.has(k) && !active.has(k));
    const call = this.#changed
      ? "newCall"
      : this.#office === "confirmed" && !answered
        ? "notIndependent"
        : ["partial", "unreachable"].includes(this.#office)
          ? "noAnswer"
          : null;
    const actions = [
      ...(denied ? ["denial"] : earlierDenial ? ["earlierDenial"] : []),
      ...(this.#prior ? ["older"] : []),
      ...d.alerts,
      ...(earlier ? ["earlier"] : []),
      ...(call ? [call] : []),
      ...(d.own ? ["helpers"] : []),
      ...(!d.own && !answered && !denied ? ["checkCompany"] : []),
      ...(d.pairs.some((k) => ["missing", "unreadable"].includes(k)) ||
      d.issues.some((k) => k !== "changedFromOffer")
        ? ["checkGaps"]
        : []),
    ];
    if (!actions.length) actions.push("checkDocs");
    const script = this.#input.changes.includes("alreadyLoaded")
      ? "busyScript"
      : d.own
        ? "hireScript"
        : "script";
    const observed =
      this.#input.changes.length > 0 ||
      this.#input.vehicle !== "notSeen" ||
      this.#office !== "pending" ||
      this.#denied ||
      earlier ||
      d.earlierOffer ||
      (!d.own && d.pairs.some((k) => k === "different" || k === "looksSame" || k === "mixed"));
    return {
      pairs: d.pairs,
      issues: d.issues,
      earlier,
      previous,
      denied,
      earlierDenial,
      answered,
      call,
      script,
      concerns: this.#prior,
      gaps: this.#gaps,
      actions: actions.slice(0, 3),
      remaining: actions.slice(3),
      canNote: this.privateMove && this.#checked && observed,
    };
  }
  note(spanish = false) {
    const r = this.result;
    if (!r.canNote) return null;
    const vehicle = {
      marked: "logMarked",
      rented: "logRented",
      unclear: "logPlain",
      differentTruck: "logOther",
      ownRental: "logOwn",
    };
    const call = r.answered
      ? "logAnswered"
      : this.#office === "unreachable"
        ? "logNoAnswer"
        : this.#office === "partial"
          ? "logPartial"
          : "logWaiting";
    const keys = [
      "journal",
      vehicle[this.#input.vehicle],
      ...findings(this.#input, r, true),
      r.concerns ? "logIssue" : null,
      r.earlier ? "logPrevious" : null,
      r.denied || r.earlierDenial ? "logDenied" : null,
      r.denied ? null : call,
      "logSame",
      ...(r.previous.length ? ["logBefore", ...r.previous] : []),
    ];
    return keys
      .filter(Boolean)
      .map((k) => text(k, spanish))
      .join(" ");
  }
  prepare(spanish = false) {
    const detail = this.note(spanish);
    if (!detail || detail.length > 500) throw new Error(text("nothing", spanish));
    const revision = ++this.#revision;
    return Object.freeze({
      detail,
      save: (book, now = new Date()) => {
        if (
          this.#saved ||
          book !== this.#source ||
          this.#key !== JSON.stringify(context(book, now)) ||
          this.#revision !== revision ||
          detail !== this.note(spanish)
        )
          throw new Error(text("stale", spanish));
        if (book.journal.length >= 500) throw new Error(text("full", spanish));
        const row = E.make({ kind: "crew", detail });
        const updated = E.update(book, (n) => {
          n.journal.push(row);
        });
        this.#saved = true;
        return { book: updated, id: row.id };
      },
    });
  }
}
