// Ordered preparations and short coaching shared with HomerDomain. A single
// topic may occupy at most one of the three places. Match only complete key
// segments, never user labels. A new or unrecognized key keeps its real date.
export const preparations = [
  ["plan-days", "days", "Check both days with the people involved before changing arrangements."],
  [
    "check",
    "identity",
    "Check the actual carrier through an independent source before you pay or hand over belongings.",
  ],
  [
    "plan-place",
    "space",
    "Get permission for the container and check space at both ends before paying.",
  ],
  [
    "transport",
    "transport",
    "Confirm the vehicle, who can drive it and who can lift. Check the pickup and return times.",
  ],
  ["essentials", "essentials", "Keep what you’ll need the first night with you, out of the truck."],
  ["plan-driver", "driver", "Check who can drive, the rental terms and a backup plan."],
  [
    "plan-vehicle",
    "vehicle",
    "Measure the largest piece, doorways and clearance before choosing the vehicle.",
  ],
  [
    "agreement",
    "terms",
    "Compare the signed or proposed terms with the written estimate before paying.",
  ],
  ["compare", "terms", "Ask each bidder to price the same items, access and services in writing."],
  ["lift", "access", "Ask the building which slots are available and record what it confirms."],
  [
    "truck",
    "access",
    "Check the vehicle height, loading area and any transfer costs at this building.",
  ],
  [
    "access",
    "access",
    "Check both buildings for loading hours, elevators and any insurance paperwork.",
  ],
  [
    "container",
    "street",
    "Ask about permitted placement and a backup site before scheduling the container.",
  ],
  ["curb", "street", "Check the loading space and notice options at each Seattle stop."],
  ["post", "street", "Check notice requirements and ask about alternatives if time is short."],
  ["plan-load", "crew", "Confirm times, headcount and who will do the heavy lifting."],
  ["plan-pack", "crew", "Confirm which pieces the crew will pack and where to leave yours."],
  [
    "reservation-review",
    "equipment",
    "Check the service terms, extra charges and damage protection.",
  ],
  ["before", "condition", "Record existing marks while the pieces are still in place."],
  ["supplies", "packing", "Start with boxes, tape and labels for the first room."],
  ["pack", "packing", "Pack one room at a time and keep the first night’s things separate."],
  [
    "services",
    "services",
    "Check who manages the account and when service should change at this home.",
  ],
  ["address", "mail", "Update mail and billing addresses directly with the services you use."],
  ["reuse", "reuse", "Ask which items the drop-off accepts before setting out."],
  ["unpack", "home", "Check each fragile piece as you unpack."],
  ["warranties", "home", "Keep warranty dates with the items you own."],
  ["utilities", "services", "Review each home separately."],
];

export const headings = {
  near: "Today & tomorrow",
  first: "Start with these",
  week: "Other dates in the next 7 days",
  earlier: "Earlier dates to review",
  more: "More to start",
  later: "Coming up",
  open: "Date open",
  dated: "In date order",
};
export const sections = ["near", "first", "week", "earlier", "more", "later", "open"];
const rules = new Map(
  preparations.map(([name, topic, tip], rank) => [name, { name, topic, tip, rank }]),
);
export function preparation(key) {
  const rule = rules.get(key) ?? rules.get(key.split("-", 1)[0]);
  if (rule) return rule;
  if (key.startsWith("plan-") || key.startsWith("reservation-review-"))
    return rules.get(key.split("-", 2).join("-"));
  return undefined;
}

function days(a, b) {
  // A civil-day difference, independent of the current offset or time of day.
  return (Date.parse(`${b}T12:00:00Z`) - Date.parse(`${a}T12:00:00Z`)) / 86400000;
}
function countdown(start, end, exact) {
  if (start == null || start > 7 || end < 0) return null;
  if (!exact && start < 0) return "Inside the pickup window";
  const when = start === 0 ? "today" : start === 1 ? "tomorrow" : `in ${start} days`;
  return (exact ? "Pickup " : "First possible pickup ") + when;
}

export function arrange(rows, { today, pickup, last, exact, planning, conflict, chosen }) {
  const start = pickup ? days(today, pickup) : null;
  const head = planning
    ? countdown(start, pickup ? days(today, last ?? pickup) : null, exact)
    : null;
  const short = !!head && !conflict;
  const dated = rows.filter((t) => !t.done);
  const done = rows.filter((t) => t.done);
  const partitions = { near: [], first: [], week: [], earlier: [], more: [], later: [], open: [] };
  const options = [];
  for (const t of dated) {
    if (!t.day) {
      partitions.open.push(t);
      continue;
    }
    const until = days(today, t.day);
    const rule = preparation(t.key);
    if (rule) {
      if (short && until <= 1) {
        let rank = rule.rank;
        // Keep essentials for the last 24 hours. At two days, the ordinary
        // due date (tomorrow) stays visible without crowding out access.
        if (rule.name === "essentials" && start > 1) rank = rules.get("before").rank;
        if (rule.name === "agreement" && !chosen) rank = rules.get("compare").rank + 0.5;
        options.push({ t, rule, rank });
      } else if (until <= 1) partitions.more.push(t);
      else partitions.later.push(t);
    } else if ((t.last ?? t.day) < today) partitions.earlier.push(t);
    else if (until <= 1) partitions.near.push(t);
    else if (until <= 7) partitions.week.push(t);
    else partitions.later.push(t);
  }
  const topics = new Set();
  options.sort(
    (a, b) => a.rank - b.rank || a.t.day.localeCompare(b.t.day) || side(a.t.key) - side(b.t.key),
  );
  for (const { t, rule } of options) {
    if (topics.size < 3 && !topics.has(rule.topic)) {
      topics.add(rule.topic);
      partitions.first.push(t);
    } else partitions.more.push(t);
  }
  const cancellation = [...partitions.near, ...partitions.week].find((t) =>
    t.key.startsWith("cancel-"),
  );
  const active = planning && (!!head || partitions.near.length > 0 || !!cancellation);
  const groups = sections
    .filter((key) => partitions[key].length)
    .map((key) => ({ key, rows: partitions[key] }));
  return {
    active,
    short,
    caption: head && conflict ? "Check the dates first" : head,
    groups: active ? groups : [],
    first: partitions.first,
    near: partitions.near,
    cancellation,
    dated,
    done,
  };
}
function side(key) {
  return key === "services-new" || key.endsWith("-delivery") || key.includes("-delivery-") ? 1 : 0;
}
export function display(agenda, chronological) {
  if (agenda.active && !chronological) return agenda.groups;
  return agenda.dated.length ? [{ key: "dated", rows: agenda.dated }] : [];
}
export function timing(t, today, when, reference = false) {
  const day = when(t.day, t.last);
  if (!t.day) return "Date open";
  if (t.done) return day;
  const rule = preparation(t.key);
  const first = t.day < today;
  if (first && !reference && rule) return rule.name === "post" ? "Check notice now" : "Start now";
  const status = first
    ? (t.last ?? t.day) >= today
      ? "Window open"
      : "Check date"
    : t.day === today
      ? "Today"
      : days(today, t.day) === 1
        ? "Tomorrow"
        : null;
  if (rule) return `Suggested · ${reference ? day : (status ?? day)}`;
  return (status && !reference ? `${status} · ` : "") + day;
}
