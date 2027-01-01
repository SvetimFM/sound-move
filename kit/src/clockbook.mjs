import * as Crew from "./crew.mjs";
import * as E from "./engine.mjs";
import * as W from "./rates.mjs";
import * as U from "./ui.mjs";

const { html, button, input, select, money, check, pair, datalist, warning, icon } = U;
const link = (action, label, style = "link", symbol = null, extra = "") =>
  button("crew", label, style, symbol, action, extra);
const note =
  "One base rate only. Check separate travel charges, breaks, overtime, fees and any changes to the crew. This comparison can’t establish what you owe.";
const limits =
  "These readings are household reports. A time mark can’t verify attendance or who caused a delay. Times shown to the minute.";
const last = (row) => row.shift.marks.at(-1);
const active = (b) => b.shifts?.filter((row) => !Crew.finished(row.shift)) ?? [];
const minutes = (n) => (n === null ? "Unknown" : `${n} min`);
const logName = (row) =>
  `${Crew.PARTS[row.shift.part]} · ${Crew.reading(row.shift.marks[0]).local}`;
const status = (row) => `${Crew.ACTIVITY[last(row).activity]} · ${Crew.reading(last(row)).full}`;
const recorded = (m) =>
  `${Crew.reading(m).full} · ${Crew.SOURCES[m.source]} · saved ${m.enteredAt}`;
const summary = (t) =>
  `${t.work} min working, ${t.drive} min driving, ${t.pause} min on crew breaks, ${t.wait} min waiting and ${t.unseen} min out of sight.`;
function timeMethod(t) {
  const rule =
    t.recording === "up" ? `Round up in ${t.increment}-minute steps` : W.RULES[t.recording];
  const note =
    t.recorded[0] === t.billed[0]
      ? `Minimum ${t.minimum} min.`
      : t.recorded[1] <= t.minimum
        ? `The ${t.minimum} min minimum applies.`
        : `The minimum raises the range to ${W.band(...t.billed)} min.`;
  return `${rule} · ${W.band(...t.recorded)} min. ${note}`;
}
const partInput = (part) => select("part", "Part of the job", part, Crew.PARTS);
function priceLabel(b) {
  const change = b.varies
    ? " · crew changed"
    : b.workers === null
      ? " · count unknown"
      : ` · ${b.workers} at this rate`;
  return (
    Crew.BASIS[b.basis] +
    (b.basis === "worker" ? change : "") +
    (b.rate ? ` · ${E.priceText(b.rate)}` : "")
  );
}
function assumptions({ log, times }) {
  const b = log.bill;
  const treatment = (v) => ({ include: "included", exclude: "excluded", unknown: "unclear" })[v];
  return [
    "Crew breaks excluded.",
    times.drive ? `Drive ${treatment(b.drive)}.` : null,
    times.wait ? `Wait ${treatment(b.wait)}.` : null,
    b.outside === null ? null : `Additional travel ${b.outside} min.`,
  ]
    .filter(Boolean)
    .join(" ");
}
const billRows = (b) => [
  [
    "Time rule",
    Crew.RULES[b.recording] + (b.recording === "up" ? ` · ${minutes(b.increment)}` : ""),
  ],
  ["Minimum", minutes(b.minimum)],
  ["Outside travel", minutes(b.outside)],
  ["Driving", Crew.INCLUSION[b.drive]],
  ["Waiting", Crew.INCLUSION[b.wait]],
  ["Rate", priceLabel(b)],
  ["Time on bill", minutes(b.chargedMinutes)],
  ["Base charge on bill", E.priceText(b.chargedAmount)],
];

function result(review) {
  const { counted, time, price, timeDiff, priceDiff, questions, log } = review;
  return html`<div class="crew-summary">
  ${
    time
      ? html`<h3>${W.band(...time.billed)} min${price ? ` · ${W.display(price.cents)}` : ""}</h3>
   ${datalist([
     ...(timeDiff ? [["Billed duration", Crew.direction(timeDiff)]] : []),
     ...(priceDiff ? [["Base charge", Crew.direction(priceDiff, true)]] : []),
     [
       "Minutes counted",
       `${W.band(...counted)} min in log + ${log.bill.outside} min outside = ${W.band(...time.total)} min`,
     ],
     ["Time used", timeMethod(time)],
     ...(price ? [["Hourly rate", priceLabel(log.bill)]] : []),
   ])}
   <p>${assumptions(review)}</p>`
      : html`<h3>Before comparing</h3>`
  }
  ${questions.length ? html`<ul>${questions.map((q) => html`<li>${q}</li>`)}</ul>` : null}
  <p class="caption">${note}</p>
 </div>`;
}

export function launch(b) {
  return link(
    b.shifts ? "list" : "start",
    b.shifts ? "Crew logs & time charges" : "Time the crew",
    "outline",
    "time",
  );
}
export function resume(b) {
  const logs = active(b);
  if (!logs.length) return null;
  return html`<div class="clock-resume">${icon("time")}
 <span>${logs.length === 1 ? status(logs[0]) : `${logs.length} unfinished logs`}</span>
 ${logs.length === 1 ? link("open", "Continue crew log", "link", null, logs[0].id) : link("list", "Choose a crew log")}</div>`;
}
export function count(b) {
  return !b.shifts
    ? []
    : [
        ["Crew logs", b.shifts.length],
        ["Unfinished", active(b).length],
        ["Earlier time readings", b.shifts.reduce((n, row) => n + row.shift.retired.length, 0)],
      ];
}
export function list(b) {
  const group = (title, rows) =>
    rows.length
      ? html`<h3>${title}</h3>
 <ul class="rows">${rows.map((row) => html`<li>${link("open", logName(row), "link", "time", row.id)}<small>${status(row)}</small></li>`)}</ul>`
      : null;
  return {
    crew: "list",
    title: "Crew logs",
    body: html`
  ${group("In progress", active(b).reverse())}
  ${link("start", "Start a separate log", "solid", "plus")}
  <p class="caption">One log per shift. Keep a shift together to avoid applying a minimum twice.</p>
  ${group("Finished", b.shifts?.filter((row) => Crew.finished(row.shift)).reverse() ?? [])}`,
  };
}
export function start({ base, omitted = false, firstStops = null }, opening = false) {
  return {
    crew: "start",
    title: "Time the crew",
    base,
    omitted,
    opening,
    body: html`
  ${opening && !firstStops ? html`<p><strong>New move · ${E.trip(base.profile)}</strong></p>` : null}
  ${omitted ? warning("A place or date needs review. Starting keeps your method and unambiguous state selections. Close to finish setup first.") : null}
  <p>Mark changes when they happen. No location tracking. You can put the phone away between taps.</p>
  ${partInput("whole_move")}
  <div class="crew-controls">${link("work", "Start work now", "solid", "time")}${link("drive", "Start driving now", "outline", "truck")}</div>
  ${link("earlier", "Enter an earlier start", "link", "edit")}
  <p class="caption">Check the device clock first. Earlier readings stay with the log after a correction. Save a copy before closing this tab.</p>`,
  };
}

function timeline(log, editable = true) {
  return html`<ol class="crew-marks">${log.marks.map((mark, index) => {
    const next = log.marks[index + 1];
    const time = next ? ` · ${next.minute - mark.minute} min` : "";
    return html`<li><strong>${index + 1} · ${Crew.ACTIVITY[mark.activity]}${time}</strong>
   <p>${Crew.reading(mark).full}</p><small>${Crew.SOURCES[mark.source]} · saved ${mark.enteredAt}</small>
   ${
     editable
       ? html`<div class="actions">
     ${link("correct", "Correct", "link", null, index)}
     ${log.marks.length > 1 ? link("omit", mark.activity === "end" ? "Undo finish" : "Exclude mark", "link", null, index) : null}
    </div>`
       : null
   }</li>`;
  })}</ol>`;
}
function prior(log) {
  return html`<ol class="crew-marks">${log.retired.map((m, i) => html`<li><strong>Earlier ${i + 1} · ${Crew.ACTIVITY[m.activity]}</strong><p>${recorded(m)}</p></li>`)}</ol>`;
}

function rateDetail(rate) {
  const v = rate.terms;
  const rule = v.increment ? `Round up in ${v.increment}-minute steps` : Crew.RULES[v.recording];
  return `${Crew.PARTS[rate.part]} · ${Crew.BASIS[v.basis]} · ${E.priceText(v.rate)} · ${rule} · Minimum ${v.minimum} min`;
}
function suggested(b, row) {
  const rates = E.crewRates(b, row.shift);
  if (!rates.length) return null;
  return html`<details class="crew-rates"><summary>Use an hourly rate from planning</summary>
  <p>These rates match this part of the job and offer selection. Review the terms before using a line.</p>
  ${rates.map(
    (rate) => html`<div><strong>${rate.title}</strong><p>${rateDetail(rate)}</p>
    ${link("rate", `Review ${rate.title}`, "outline", "time", rate.id)}</div>`,
  )}</details>`;
}
export function details(b, row) {
  if (!row) throw new Error("Reopen the log to review the latest readings.");
  const log = row.shift,
    closed = Crew.finished(log),
    current = last(row),
    review = Crew.review(log);
  const terms =
    Object.entries(Crew.blank()).some(([k, v]) => v !== log.bill[k]) || log.offerId !== null;
  const offer = E.byId(b.offers, log.offerId);
  return {
    crew: "log",
    title: "Crew log",
    row,
    body: html`
  <div class="crew-current"><p class="caption">${Crew.PARTS[log.part]} · ${closed ? "Ended" : "Current activity"}</p>
  <h3>${Crew.ACTIVITY[current.activity]}</h3><p>${closed ? "At" : "Since"} ${Crew.reading(current).full}</p>${log.marks.length > 1 ? html`<p class="caption">Started ${Crew.reading(log.marks[0]).full}</p>` : null}</div>
  ${
    !closed
      ? html`<p>Tap when the activity changes.</p>
   <div class="crew-controls">${Object.entries(Crew.NEXT)
     .filter(([k]) => k !== current.activity)
     .map(([k, v]) => link("mark", v, k === "end" ? "plain" : "outline", null, k))}</div>`
      : null
  }
  ${link("missed", "Add missed time", "link", "time")}
  <h3>${review.elapsed} min recorded</h3><p>${summary(review.times)}</p>
  ${!closed ? html`<small>The current interval stays open until the next mark.</small>` : null}
  ${
    offer
      ? html`<p>Linked version ${b.offers.indexOf(offer) + 1} · ${E.offerLabel(offer)} · ${E.instant(offer.occurredAt)}</p>
   ${b.offers.some((o) => o.baselineId === offer.id) ? warning("Another version refers to these terms. Recheck which one applies.") : null}`
      : null
  }
  ${terms ? html`<details><summary>Entered terms and bill</summary>${datalist(billRows(log.bill))}</details>` : null}
  ${terms || closed ? result(review) : null}
  <div class="actions">${link("terms", terms ? "Edit rate or bill" : "Compare a time charge", "solid", "money")}
   ${suggested(b, row)}
   ${link("request", "Ask for an itemized bill", "outline", "file")}
   ${link("paper", "Review a private printout", "link", "print")}</div>
  <h3>Time marks</h3><p class="caption">${limits}</p>
  ${timeline(log)}
  ${
    log.retired.length
      ? html`<details><summary>Earlier readings · ${log.retired.length}</summary>
   <p>Excluded from the current intervals.</p>${prior(log)}</details>`
      : null
  }
  <div class="actions">${link("list", "All crew logs", "link", "back")}${link("erase", "Erase log", "plain", "bin")}</div>`,
  };
}

function field(name, label, value, options = {}) {
  return input(name, label, value ?? "", { max: 24, ...options });
}
function zoneFor(m) {
  const civil = Crew.reading(m);
  try {
    if (Crew.wall(civil.local, "seattle").offset === m.offset) return "seattle";
  } catch {}
  return "fixed";
}

export function editor(
  row,
  { old = null, part = null, now = new Date(), base = null, opening = false, omitted = false } = {},
) {
  const initial = !row;
  const reference = old ?? (row ? last(row) : Crew.stamp("work", now));
  const value = Crew.reading(reference);
  const zone = old ? "fixed" : zoneFor(reference);
  return {
    crew: "wall",
    title: initial ? "Earlier start" : old ? "Correct a mark" : "Add missed time",
    label: initial ? "Save this start" : old ? "Save correction" : "Add mark",
    row,
    old,
    part,
    base,
    opening,
    omitted,
    body: html`
   ${initial ? html`<p>${Crew.PARTS[part]} · ${E.trip(base.profile)}</p>` : null}
   ${old ? html`<p>Earlier reading · ${Crew.ACTIVITY[old.activity]} · ${value.full}</p>` : null}
   ${select("activity", "What began?", old?.activity ?? "work", initial ? { work: "Working", drive: "Driving" } : Crew.ACTIVITY)}
   ${pair(
     input("day", "Date", value.date, { type: "date", required: true }),
     input("time", "24-hour time", old ? value.time : "", {
       placeholder: "09:05",
       max: 16,
       required: true,
       hint: "Use HH:MM.",
     }),
   )}
   ${select("zone", "Time zone", zone, Crew.ZONES)}
   <div id="crew-offset" ${zone === "fixed" ? "" : "hidden"}>${field("offset", "UTC offset at this time", value.offset, { hint: "For example, -08:00 or +05:45. Use +00:00 for UTC." })}</div>
   <p role="status" class="caption" id="crew-reading">${old ? value.full : ""}</p>
   <p class="caption">A missed time goes between the surrounding marks. Corrections stay between their neighbors. Earlier readings stay with the log.</p>`,
  };
}
const moment = (fd) =>
  Crew.wall(
    `${fd.get("day")} ${fd.get("time")?.trim()}`,
    fd.get("zone") === "fixed" ? fd.get("offset")?.trim() : fd.get("zone"),
  );

export function remove(row, old = null) {
  const restart = old && Crew.restartAfterExcluding(row.shift, old);
  if (restart)
    return {
      crew: "omit",
      row,
      old,
      restart,
      danger: true,
      title: "Exclude two readings?",
      label: "Exclude both marks",
      body: html`<p>${Crew.ACTIVITY[old.activity]} · ${Crew.reading(old).full}</p>
    <p>Return to ${Crew.ACTIVITY[restart.activity]} · ${Crew.reading(restart).full}</p>
    <p>This counts the ${restart.minute - old.minute} min between them as ${Crew.ACTIVITY[restart.activity]}. Both readings stay in the private record.</p>`,
    };
  return {
    crew: old ? "omit" : "erase",
    row,
    old,
    danger: true,
    title: old ? "Exclude this reading?" : "Erase this crew log?",
    label: old ? "Exclude mark" : "Erase log",
    body: old
      ? html`<p>${Crew.ACTIVITY[old.activity]} · ${Crew.reading(old).full}</p>
  <p>Check the surrounding intervals afterwards. The old reading will still appear in the private record.</p>`
      : html`<p>${logName(row)}</p>
  <p>This removes the marks, earlier readings and bill figures for this shift. It won’t remove independent payments or copies you saved outside the guide. You can’t undo this.</p>`,
  };
}

function whole(fd, name, limit) {
  const text = fd.get(name)?.trim() ?? "";
  if (!text) return null;
  if (!/^\d{1,6}$/.test(text) || Number(text) > limit)
    throw new Error(
      name === "workers" ? "Use 1–100 workers." : "Use an increment of 2–1,440 minutes.",
    );
  return Number(text);
}
function amount(fd, key) {
  return E.readUSD(fd.get(key) ?? "");
}
export function termsAction(fd, source = null) {
  if (
    source &&
    ["part", "offerId", "basis", "rate", "recording", "increment", "minimum"].some((key) =>
      fd.has(key),
    )
  ) {
    throw new Error("Reopen the planning line to check this price.");
  }
  const picked = source?.terms ?? {
    recording: fd.get("recording"),
    increment: whole(fd, "increment", 1440),
    minimum: Crew.duration(fd.get("minimum") ?? ""),
    basis: fd.get("basis"),
    rate: amount(fd, "rate"),
  };
  return {
    type: "details",
    ...(source ? { source, checked: fd.has("checkedRate") } : {}),
    part: source ? source.part : fd.get("part"),
    offerId: source ? source.offerId : fd.get("offerId") || null,
    bill: {
      ...picked,
      outside: Crew.duration(fd.get("outside") ?? ""),
      drive: fd.get("drive"),
      wait: fd.get("wait"),
      workers: whole(fd, "workers", 100),
      varies: fd.has("varies"),
      chargedMinutes: Crew.duration(fd.get("chargedMinutes") ?? ""),
      chargedAmount: amount(fd, "chargedAmount"),
    },
  };
}
export function terms(b, row, source = null) {
  const log = row.shift,
    v = source ? { ...log.bill, ...source.terms } : log.bill;
  const offers = { "": "No link" };
  b.offers.forEach((o, i) => {
    if (o.kind !== "proposed")
      offers[o.id] = `${i + 1} · ${E.offerLabel(o)} · ${E.instant(o.occurredAt)}`;
  });
  const outside = field("outside", "Extra travel outside this log", v.outside);
  const written = source
    ? html`<fieldset><legend>From planning</legend>
  <strong>${source.title}</strong>
  <p>${rateDetail(source)}</p>
  ${source.offerId ? html`<p>Linked version · ${offers[source.offerId]}</p>` : null}
  <p>Only the hourly rate, time rule and minimum carry over. Check them against the original. Saving keeps an independent entry even if the plan changes.</p>
  ${check("checkedRate", "I checked these terms for this shift.", false)}
  ${outside}`
    : html`
 ${pair(partInput(log.part), b.offers.length ? select("offerId", "Link this version", log.offerId ?? "", offers) : null)}
 <fieldset><legend>Written terms</legend>
 ${select("recording", "Time rule", v.recording, Crew.RULES)}
 <p id="crew-rule" class="caption">${W.notes[v.recording] ?? W.notes[""]}</p>
 <div id="crew-increment" ${v.recording === "up" ? "" : "hidden"}>${field("increment", "Increment in minutes", v.increment, { mode: "numeric" })}</div>
 ${pair(field("minimum", "Minimum time", v.minimum), outside)}`;
  return {
    crew: "terms",
    row,
    source,
    title: "Time charge",
    label: "Save terms & bill",
    body: html`
 <p>Use one base rate. For time, enter whole minutes, 3:30 or 3.5 h. Leave anything unknown blank.</p>
  ${written}
 <p class="caption">Enter 0 for none. Leave out drive minutes already in the log and flat trip charges.</p></fieldset>
 <fieldset><legend>Inside this log</legend>
 ${pair(select("drive", "Driving", v.drive, Crew.INCLUSION), select("wait", "Waiting", v.wait, Crew.INCLUSION))}
 <p class="caption">Crew breaks are excluded. Uncertain driving or waiting gives a range. Time out of sight needs a separate check.</p></fieldset>
 ${
   !source || v.basis === "worker"
     ? html`<fieldset><legend>${source ? "Crew size" : "Hourly rate"}</legend>
 ${source ? null : pair(select("basis", "Who does it cover?", v.basis, Crew.BASIS), money("rate", "Hourly rate in USD", v.rate))}
 <div id="crew-heads" ${v.basis === "worker" ? "" : "hidden"}>
  ${check("varies", "Crew size changed", v.varies)}
  <div id="crew-workers" ${v.varies ? "hidden" : ""}>${field("workers", "Workers at this rate", v.workers, { mode: "numeric" })}</div>
 </div>
 <p class="caption">${source ? "Enter the actual count at this rate." : "Changing the rate basis clears its price and worker count."}</p></fieldset>`
     : null
 }
 <fieldset><legend>As shown on the bill</legend>
 ${pair(field("chargedMinutes", "Billed time", v.chargedMinutes), money("chargedAmount", "Base time charge in USD", v.chargedAmount))}
 <p class="caption">Exclude tips and separate fees. This records no payment.</p></fieldset>
 <div id="crew-result" aria-live="polite">${result(Crew.review({ ...log, bill: v }))}</div>`,
  };
}

export function requestText(review, { observed = false, billed = false, comparison = false } = {}) {
  const b = review.log.bill;
  const parts = [
    "Could you send an itemized copy of the time charge and the terms used to calculate it?",
    "Please show start and finish times, crew size and any changes, breaks, waiting, driving and travel outside the job. Please include the rate, how time was recorded, the minimum and any separate fees. If overtime was charged, please include the estimate and written approval.",
  ];
  if (observed)
    parts.push(
      `My completed intervals show ${summary(review.times)}${Crew.finished(review.log) ? "" : " My current interval is still open."}`,
    );
  if (billed) {
    const figures = [
      b.chargedMinutes !== null ? minutes(b.chargedMinutes) : null,
      b.chargedAmount ? E.priceText(b.chargedAmount) : null,
    ].filter(Boolean);
    if (figures.length)
      parts.push(`The bill lists the base time charge as ${figures.join(" and ")}.`);
  }
  const { time, price } = review;
  if (comparison && time) {
    const rule =
      time.recording === "nearest"
        ? "I rounded the total to the nearest 15 minutes."
        : time.recording === "up"
          ? `I rounded the total up in ${time.increment}-minute steps.`
          : "I used exact minutes.";
    let line = `For comparison, I counted ${W.band(...time.total)} min. ${assumptions(review)} ${rule} With a minimum of ${time.minimum} min, I get ${W.band(...time.billed)} min.`;
    if (price && b.rate) {
      const unit =
        b.workers === null
          ? "per hour for the whole crew"
          : `per person per hour for ${b.workers} ${b.workers === 1 ? "worker" : "workers"}`;
      line += ` At ${E.priceText(b.rate)} ${unit}, my base time estimate is ${W.display(price.cents)}.`;
    }
    parts.push(line);
  }
  parts.push("Please explain how the entries add up to the billed time and amount. Thank you.");
  return parts.join("\n\n");
}
export function request(row) {
  const review = Crew.review(row.shift),
    b = row.shift.bill;
  return {
    crew: "request",
    title: "Itemization request",
    row,
    verifyDraft(book) {
      if (E.byId(book.shifts ?? [], row.id) !== row) throw new Error("Check the latest log first.");
    },
    body: html`<fieldset><legend>Include in this request</legend>
  ${check("observed", "My observed totals", false)}
  ${b.chargedMinutes !== null || b.chargedAmount ? check("billed", "Figures from the bill", false) : null}
  ${review.time ? check("comparison", "Time comparison and any calculated price", false) : null}</fieldset>
  <p class="caption">Names, addresses, individual clock readings and other logs stay out. Review this text before copying or sending it yourself.</p>
  <label class="field"><span>Draft</span><textarea rows="12" id="f-draft" readonly>${requestText(review)}</textarea></label>
  <div class="actions">${button("copy", "Copy text", "solid", "copy")}${button("saveText", "Save text", "outline", "save")}${button("print", "Print draft", "link", "print", "draft")}</div>
  <small>Text downloads are unencrypted.</small>`,
  };
}
export function paper(row) {
  const log = row.shift,
    r = Crew.review(log);
  return html`<article class="crew-paper">
 <p class="caption">Homer Seattle · Private copy</p>
 <h2>${logName(row)}</h2><p>${status(row)}</p>
 <h3>${r.elapsed} min in closed intervals</h3><p>${summary(r.times)}</p>
 ${datalist(billRows(log.bill))}
 ${result(r)}
 <h3>Time marks</h3><p>${limits}</p>${timeline(log, false)}
 ${log.retired.length ? html`<h3>Earlier readings · excluded</h3>${prior(log)}` : null}
 </article>`;
}
export function preview(row) {
  return {
    crew: "paper",
    row,
    title: "One private log",
    body: html`
 <p>Includes dates, clock readings, earlier marks and bill figures for this shift. Paper copies remain outside this app.</p>
 ${link("print", "Print this log", "solid", "print")}
 ${paper(row)}`,
  };
}

// Actions return a descriptor or the next validated move. Saving a clock
// mark opens its new record immediately. No form carries a running timer.
export function step(b, view, action, extra, fd, now = new Date(), setup = null) {
  const row = view?.row;
  const context = b ?? view?.base ?? setup?.base;
  if (row && JSON.stringify(E.byId(b.shifts ?? [], row.id)) !== JSON.stringify(row))
    throw new Error("Reopen the log to check the latest changes.");
  const part = view?.crew === "wall" && !row ? view.part : fd?.get("part");
  const old = row?.shift.marks[Number(extra)];
  function create(mark) {
    const next = E.startCrew(context, mark, part);
    return { next, panel: details(next, next.shifts.at(-1)) };
  }
  function commit(change) {
    const next = E.editCrew(b, row, change, now);
    return {
      next,
      panel:
        change.type === "erase"
          ? next.shifts
            ? list(next)
            : null
          : details(next, E.byId(next.shifts, row.id)),
    };
  }
  switch (action) {
    case "list":
      return { panel: list(b) };
    case "open":
      return { panel: details(b, E.byId(b.shifts, extra)) };
    case "start":
      return { panel: start(b ? { base: b } : setup, !b) };
    case "work":
    case "drive":
      return create(Crew.stamp(action, now));
    case "earlier":
      return {
        panel: editor(null, {
          part,
          now,
          base: context,
          omitted: view.omitted,
          opening: view.opening,
        }),
      };
    case "mark":
      return commit({ type: "mark", mark: Crew.stamp(extra, now) });
    case "missed":
      return { panel: editor(row, { now }) };
    case "correct":
    case "omit":
      if (!old) throw new Error("Choose one mark to correct.");
      return { panel: action === "correct" ? editor(row, { old, now }) : remove(row, old) };
    case "erase":
      return { panel: remove(row) };
    case "request":
      return { panel: request(row) };
    case "paper":
      return { panel: preview(row) };
    case "print":
      return { print: paper(row) };
    case "terms":
      return { panel: terms(b, row) };
    case "rate": {
      const source = E.crewRates(b, row.shift).find((r) => r.id === extra);
      if (!source) throw new Error("This rate changed. Review the current worksheet.");
      return { panel: terms(b, row, source) };
    }
    case "save":
      if (view.crew === "omit")
        return commit(
          view.restart
            ? { type: "join", old: view.old, restart: view.restart }
            : { type: "remove", old: view.old },
        );
      if (view.crew === "erase") return commit({ type: "erase" });
      if (view.crew === "terms") return commit(termsAction(fd, view.source));
      if (view.crew === "wall") {
        const mark = Crew.stamp(
          fd.get("activity"),
          now,
          moment(fd),
          view.old ? "corrected" : "entered",
        );
        if (!row) return create(mark);
        return commit(view.old ? { type: "correct", old: view.old, mark } : { type: "mark", mark });
      }
      break;
  }
  throw new Error("Reopen the log to continue.");
}

export function update(dialog, view, el) {
  dialog.querySelector(".error").hidden = true;
  const form = el.form;
  if (view.crew === "request") {
    const fd = new FormData(form);
    dialog.querySelector("#f-draft").value = requestText(Crew.review(view.row.shift), {
      observed: fd.has("observed"),
      billed: fd.has("billed"),
      comparison: fd.has("comparison"),
    });
  } else if (view.crew === "wall") {
    const fd = new FormData(form);
    dialog.querySelector("#crew-offset").hidden = fd.get("zone") !== "fixed";
    const output = dialog.querySelector("#crew-reading");
    output.textContent = "";
    if (fd.get("time")) {
      try {
        output.textContent = Crew.reading(moment(fd)).full;
      } catch (error) {
        output.textContent = error.message;
      }
    }
  } else if (view.crew === "terms") {
    const { basis, varies, rate, workers, recording, increment } = form.elements;
    if (el.name === "basis") {
      varies.checked = false;
      workers.value = "";
      rate.value = "";
    }
    if (el.name === "recording") increment.value = "";
    if (varies?.checked) workers.value = "";
    if (!view.source) {
      dialog.querySelector("#crew-rule").textContent = W.notes[recording.value] ?? W.notes[""];
      dialog.querySelector("#crew-increment").hidden = recording.value !== "up";
      dialog.querySelector("#crew-heads").hidden = basis.value !== "worker";
    }
    if (varies) dialog.querySelector("#crew-workers").hidden = varies.checked;
    const output = dialog.querySelector("#crew-result");
    output.replaceChildren();
    try {
      const changed = Crew.change(view.row.shift, termsAction(new FormData(form), view.source));
      U.mount(output, result(Crew.review(changed)));
    } catch (error) {
      U.mount(output, warning(error.message));
    }
  }
}
