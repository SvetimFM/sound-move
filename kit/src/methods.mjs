/**
 * Facts, not provider ratings. Keep the same boundary tests as MethodComparison
 * in HomerDomain. A missing rate is not a zero-dollar move.
 */
export const PRIORITY = { cost: "Lower cost", convenience: "Less work", timing: "Timing" };
export const PACKING = { household: "My household", mover: "Hired help", shared: "We split it" };
export const METHODS = ["professional", "container", "rental", "self_move"];
export const ANSWERS = ["canDrive", "vehicle", "placement", "hiredLoading", "firmDays"];

export function blank() {
  return {
    priority: "cost",
    packing: "household",
    canDrive: null,
    vehicle: null,
    placement: null,
    hiredLoading: null,
    firmDays: null,
    budget: null,
  };
}
export function practical(method, a) {
  const blocked = [],
    open = [];
  function check(value, no, maybe) {
    if (value === false) blocked.push(no);
    else if (value == null) open.push(maybe);
  }
  if (method === "rental" || method === "self_move")
    check(a.canDrive, "No household driver or helper is available.", "Find a suitable driver.");
  if (method === "self_move")
    check(
      a.vehicle,
      "No suitable vehicle is available.",
      "Confirm a vehicle that can take this load.",
    );
  if (method === "container")
    check(
      a.placement,
      "There’s no place for a container at one or both homes.",
      "Confirm space and permission at both homes.",
    );
  return { blocked, open };
}
export function taskKeys(a, method) {
  if (!a) return [];
  const tasks = [];
  if (a.hiredLoading === true) tasks.push("plan-load");
  if (a.packing !== "household") tasks.push("plan-pack");
  if (a.firmDays === true || a.priority === "timing") tasks.push("plan-days");
  if (method === "container" && a.placement !== true) tasks.push("plan-place");
  if (["rental", "self_move"].includes(method) && a.canDrive !== true) tasks.push("plan-driver");
  if (method === "self_move" && a.vehicle !== true) tasks.push("plan-vehicle");
  return tasks;
}
export function validate(b, { fields, member, requireThat, moneyValue }) {
  const a = b.choices;
  fields(a, Object.keys(blank()).join(" "));
  member(a.priority, PRIORITY);
  member(a.packing, PACKING);
  moneyValue(a.budget);
  requireThat(ANSWERS.every((key) => a[key] === null || typeof a[key] === "boolean"));
  requireThat(
    practical(b.profile.method, a).blocked.length === 0,
    "Your method conflicts with your driver, vehicle or container answers. Open Compare ways to move and check the limits.",
  );
}
export function scope(a = blank()) {
  return [a.packing, a.hiredLoading, a.firmDays];
}
export function refresh(before, next) {
  if (!next.choices && !before.choices) return;
  const route = ["fromState", "fromCity", "toState", "toCity"].some(
    (k) => before.profile[k] !== next.profile[k],
  );
  if (route && next.choices) next.choices.placement = null;
  const different = ["method", "pickupOn", "deliveryOn"].some(
    (k) => before.profile[k] !== next.profile[k],
  );
  const answers = ["priority", "packing", ...ANSWERS].some(
    (k) => before.choices?.[k] !== next.choices?.[k],
  );
  if (route || different || answers || before.selected !== next.selected)
    next.done = next.done.filter((k) => !k.startsWith("plan-"));
}
function option(method, a, prices) {
  const { blocked, open } = practical(method, a);
  const lines = prices.filter((p) => p.method === method);
  const complete =
    lines.length > 0 && lines.every((p) => p.low != null && p.high != null && !p.gap);
  const range = complete
    ? [Math.min(...lines.map((p) => p.low)), Math.max(...lines.map((p) => p.high))]
    : null;
  let limit = "unknown";
  if (range && a.budget != null) {
    const cap = a.budget.amountCents;
    limit = range[0] > cap ? "above" : range[1] > cap ? "crosses" : "within";
  }
  return { method, blocked, open, lines, range, limit };
}
export function compare(
  a,
  prices,
  { changed = false, daysOpen = false, warning = false, invalid = false } = {},
) {
  const current = changed
    ? prices.map((p) => ({
        ...p,
        low: null,
        high: null,
        gap: p.gap || "Check this worksheet against your new plan.",
      }))
    : prices;
  const rows = METHODS.map((m) => option(m, a, current)),
    allowed = rows.filter((r) => !r.blocked.length);
  const conflicting = current.some((p) => !METHODS.includes(p.method));
  const ready = !conflicting && allowed.every((r) => r.range && !r.open.length);
  const choice = (reason, focus = null) => ({ rows, reason, focus });
  const over = (method) =>
    allowed.some((r) => r.method === method && ["above", "crosses"].includes(r.limit));
  if (invalid) return choice("invalidBudget");
  if (conflicting) return choice("unresolved");
  if (changed && prices.length) return choice("changed");
  if (ready && allowed.every((r) => r.limit === "above")) return choice("budget");
  if ((a.firmDays === true || a.priority === "timing") && daysOpen) return choice("timingOpen");
  if (warning) return choice("checkTerms");
  if (allowed.length === 1) return choice("only", "professional");
  if (a.priority === "convenience")
    return over("professional") ? choice("checkLimit") : choice("effort", "professional");
  if (a.priority === "timing") {
    if (
      a.canDrive === true &&
      a.vehicle === true &&
      a.hiredLoading !== true &&
      a.packing === "household"
    )
      return over("self_move") ? choice("checkLimit") : choice("control", "self_move");
    return choice("timing");
  }
  if (!ready) return choice("missing");
  const first = allowed.find((x) => allowed.every((y) => x === y || x.range[1] < y.range[0]));
  return first ? choice("prices", first.method) : choice("overlap");
}
