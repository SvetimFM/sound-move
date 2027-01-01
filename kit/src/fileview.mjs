import * as Crew from "./crew.mjs";
import * as E from "./engine.mjs";
import * as FileWords from "./filewords.mjs";
import * as Incident from "./incident.mjs";
import * as P from "./pages.mjs";
import * as X from "./planning.mjs";
import * as U from "./ui.mjs";

const { html, button, warning } = U;
const { screen } = FileWords;

// These screens start with the same three file tasks. Privacy guidance
// is available before setup and does not need to display any move data.
function choices(t, state) {
  const { active, pending, dirty, setup, demo, matched } = state;
  const note = !active
    ? setup
      ? "setup"
      : "none"
    : pending
      ? "pending"
      : dirty
        ? "working"
        : matched
          ? "matched"
          : demo
            ? "demo"
            : "reopened";
  return html`<p>${t(note)}</p>
  <div class="file-list file-primary">
  ${pending ? button("checkCopy", t("check"), "solid", "tick") : null}
  ${active ? button("save", t("save"), pending ? "outline" : "solid", "save") : null}
  ${button("open", t("open"), active ? "outline" : "solid", "open")}</div>`;
}
export function library(state, lang = "en") {
  return screen({ copy: "library" }, lang, (t) => ({
    title: t("yourFiles"),
    body: html`${choices(t, state)}
    <p class="caption">${t("inTab")}</p>
    ${button("help", t("privacy"), "link", "help")}
    <h3>${t("print")}</h3>
    <p class="caption">${t("printNotice")}</p>
    <div class="file-list">
      ${button("print", t("plan"), "plain", "print", "plan")}${button("print", t("truck"), "plain", "truck", "truck")}
      ${button("blank", t("blank"), "plain", "file")}${button("calendar", t("calendar"), "plain", "plan")}
    </div>
    <h3>${t("worksheets")}</h3>
    <div class="file-list">${U.packets(t)}</div>
    <p id="copy-status" role="status" class="caption"></p>
    <h3>${t("shared")}</h3>
    <p>${t("leave")}</p><p class="caption">${t("old")}</p>
    ${button("reset", t(state.demo ? "exit" : "clearAction"), "link concern", "bin")}`,
  }));
}
export function reset(state, confirm, lang = "en") {
  const { pending, dirty, demo } = state;
  // No password and no review data in this confirmation.
  return screen({ copy: "reset", danger: true, confirm }, lang, (t) => ({
    title: t(demo ? "exitPrompt" : "newPlan"),
    label: t(demo ? "exit" : "clear"),
    body: html`<p>${t(demo ? "exitDetail" : "clearing")} ${t("keepFiles")}</p>
      ${dirty ? warning(t("lose")) : null}
      ${pending ? warning(t("loseCheck")) : null}
      ${pending ? button("checkCopy", t("check"), "outline", "tick") : null}
      ${dirty ? button("save", t("saveFirst"), "outline", "save") : null}`,
  }));
}
export function help(state = {}, lang = "en") {
  return screen({ isHelp: true, copy: "help" }, lang, (t, l) => ({
    title: t("help"),
    body: html`<p>${t("start")}</p>
      ${choices(t, state)}
      ${state.active ? button("files", t("yourFiles"), "link", "open") : null}
      <p class="caption">${t("editor")}</p>
      <h3>${t("copyHelp")}</h3>
      <p>${t("how")}</p><p>${t("nextTime")}</p><p>${t("secure")}</p>
      <h3>${t("phoneTitle")}</h3><p>${t("phoneHelp")}</p>
      <h3>${t("private")}</h3><p>${t("scratch")}</p><p>${t("avoid")}</p>
      <h3>${t("shared")}</h3>
      <p>${t("leave")}</p><p>${t("old")}</p>
      ${state.active ? button("reset", t(state.demo ? "exit" : "clearAction"), "link concern", "bin") : null}
      <h3>${t("checks")}</h3><p>${t("bounds")}</p>
      <p>${t("out")}</p>
      <h3>${t("refs")}</h3><div class="references">
      ${U.link("wa", t("wa"), l)}${U.link("federalGuide", t("federal"), l)}
      ${U.link("federalFAQ", t("complaints"), l)}${U.link("curb", t("curb"), l)}
      ${U.link("container", t("containerLink"), l)}${U.link("utilities", t("utilities"), l)}
      ${U.link("reuse", t("reuse"), l)}${button("mailOpen", t("mail"), "link", "plan", "", l)}</div>
      <p class="caption">${t("credits")}</p>`,
  }));
}

// Compare fields that residents can check against paperwork. A display
// match is never used to decide which file to trust, restore or keep.
function summary(b, t, lang, requests) {
  const { profile: p } = b;
  const terms = E.chosen(b)?.terms;
  function day(value) {
    if (lang !== "es") return E.dayName(value);
    return new Intl.DateTimeFormat("es-US", {
      day: "numeric",
      month: "short",
      year: "numeric",
      timeZone: "UTC",
    }).format(new Date(`${value}T12:00:00Z`));
  }
  const when = (key) => {
    const planned = p[`${key}On`];
    if (planned) return day(planned);
    const offered = terms?.[key];
    if (!offered?.earliestOn) return t("dateOpen");
    const first = day(offered.earliestOn);
    const end = offered.latestOn;
    return `${end && end !== offered.earliestOn ? `${first} – ${day(end)}` : first} · ${t("onOffer")}`;
  };
  const route =
    E.place(p.fromCity, p.fromState, t("oldCity")) +
    " → " +
    E.place(p.toCity, p.toState, t("newCity"));
  const money = E.balance(b);
  const load = E.cargo(b);
  function service(where) {
    const dates = E.reservations(b)
      .filter((r) => E.utilityHome(r.kind) === where)
      .map((r) => day(r.startOn));
    if (b.done.includes(`services-${where}`)) dates.push(t("reviewed"));
    return dates.length ? dates.join(" · ") : null;
  }
  return {
    type: t(b.demo ? "example" : "real"),
    route,
    method: t(p.method),
    stage: t(b.stage),
    pickup: when("pickup"),
    delivery: when("delivery"),
    offers: b.offers.length,
    choice: terms
      ? `#${b.offers.findIndex((o) => o.id === b.selected) + 1} · ${terms.vendor} · ${terms.total ? E.dollars(terms.total.amountCents) : t("noAmount")}`
      : t("noSelection"),
    pieces: b.items.reduce((n, i) => n + X.amount(b, i.id), 0),
    issues: E.issues(b).filter((row) => row.state !== "resolved").length,
    entries: b.entries.length,
    paid: b.entries.some((e) => e.kind === "payment" || e.kind === "refund")
      ? E.dollars(money.paid)
      : null,
    extra: b.entries.some((e) => e.kind === "extra_requested") ? E.dollars(money.extras) : null,
    followUp: requests.followUp,
    costs: b.entries.some((e) => e.kind === "expense") ? E.dollars(money.expenses) : null,
    companies: b.checks.length || null,
    options: b.planning?.costs.length || null,
    leads: b.planning?.leads.length || null,
    groups: b.planning?.counts.length || null,
    labels: b.planning?.stickers.length || null,
    offLoad: load.held || null,
    personal: load.held ? load.personal : null,
    separateCount: b.separate?.length ?? null,
    mailReview: b.mail ? `${b.mail.length}/3` : null,
    oldService: service("old"),
    newService: service("new"),
    work: b.worksheets?.reservations.length || null,
    rooms: b.worksheets?.placements.length || null,
    visits: b.walks?.length ?? null,
    deliveryReports: b.deliveryReports?.reports.length ?? null,
    crewLogs: b.shifts?.length ?? null,
    pendingLogs: b.shifts?.filter((r) => !Crew.finished(r.shift)).length ?? null,
  };
}
// Compare positions, not identities. A deletion can renumber requests.
// Check until the end or the first different amount or state.
function requestLine(row, t) {
  if (!row) return null;
  const state =
    row.state === "open"
      ? "requestOpen"
      : row.state === "submitted"
        ? "requestSubmitted"
        : row.state === "resolved"
          ? "requestResolved"
          : "requestCheck";
  return `${row.label} · ${t(state)} · ${E.dollars(row.cents)}`;
}

export function comparison(incoming, current, lang) {
  const t = FileWords.text(lang);
  const incomingRequests = Incident.requestHistory(incoming, lang);
  const currentRequests = current ? Incident.requestHistory(current, lang) : null;
  const chosen = summary(incoming, t, lang, incomingRequests);
  const before = current ? summary(current, t, lang, currentRequests) : null;
  if (currentRequests) {
    const a = [...incomingRequests.rows.values()];
    const b = [...currentRequests.rows.values()];
    for (let i = 0; i < Math.max(a.length, b.length); i++) {
      if (a[i]?.cents === b[i]?.cents && a[i]?.state === b[i]?.state) continue;
      chosen.requestDifference = requestLine(a[i], t);
      before.requestDifference = requestLine(b[i], t);
      break;
    }
  }
  const keys = Object.keys(chosen).filter((k) => chosen[k] != null || before?.[k] != null);
  const differences = before ? keys.filter((k) => before[k] !== chosen[k]) : [];
  const same = keys.filter((k) => !differences.includes(k));
  const caveat =
    chosen.followUp || before?.followUp
      ? html`<p>${t("requestCaution")} ${t("requestNumbers")}</p>`
      : null;
  const sameList = () => U.datalist(same.map((k) => [t(k), chosen[k]]));
  if (!before)
    return html`<section class="file-summary"><h3>${t("selected")}</h3>${sameList()}${caveat}</section>`;
  return html`<section class="file-summary"><h3>${t("compare")}</h3>
    <p>${t("limit")}</p>${caveat}
    ${
      differences.length
        ? html`<h4>${t("different")}</h4>
      ${differences.map(
        (k) => html`<div class="file-change" data-compare="${k}">
        <h5>${t(k)}</h5>
        <dl>
          <div><dt>${t("current")}</dt><dd><bdi>${before[k] ?? "—"}</bdi></dd></div>
          <div><dt>${t("selected")}</dt><dd><bdi>${chosen[k] ?? "—"}</bdi></dd></div>
        </dl>
      </div>`,
      )}
      ${same.length ? html`<details><summary>${t("more")}</summary>${sameList()}</details>` : null}`
        : html`<p>${t("equal")}</p>${sameList()}`
    }
  </section>`;
}
function alerts(b) {
  // All versions, including an earlier offer that has since been revised.
  // Sort across companies so an office denial on a later row is visible.
  const unique = new Map();
  for (const [i, o] of b.offers.entries()) {
    for (const a of E.versionCheck(b, o).alerts) {
      const key = [i, a.rank, a.subject].join("-");
      if (!unique.has(key)) unique.set(key, { index: i + 1, rank: a.rank, name: a.name });
    }
  }
  return [...unique.values()].sort((a, b) => a.rank - b.rank || a.index - b.index);
}
function concerns(b, issues, t) {
  return html`${
    issues.length
      ? warning(html`<strong>${t("problems")}</strong>
    <ul>${issues.slice(0, 3).map((a) => html`<li>#${a.index} · <bdi>${a.name}</bdi> · ${t(a.rank >= 0 && a.rank <= 5 ? `m${a.rank}` : "other")}</li>`)}</ul>
    ${issues.length > 3 ? t("moreWarnings") : null}`)
      : b.checks.length
        ? html`<p>${t("problems")}</p>`
        : null
  }
    ${b.planning?.costs.length ? warning(t("costReview")) : null}
    ${E.cargo(b).separateConflicts ? warning(t("separateProblem")) : null}
    ${b.done.includes("utilities") ? html`<p>${t("oldUtility")}</p>` : null}
    ${b.done.some((k) => k.startsWith("services-")) || b.bookings.some((r) => E.utilityHome(r.kind)) ? html`<p>${t("utility")}</p>` : null}
    ${b.walks ? html`<p>${t("visitsReview")}</p>` : null}
    ${b.deliveryReports ? html`<p>${t("reportReview")}</p>` : null}`;
}
export function preview(incoming, protectedCopy, current, state, confirm, lang = "en") {
  const { setup, pending, dirty } = state;
  const replacing = !!current || setup;
  const issues = alerts(incoming);
  const details = P.openPreview(incoming, false, false);
  return screen({ copy: "preview", confirm, danger: replacing }, lang, (t, l) => ({
    title: t("previewTitle"),
    label: t(current ? "replace" : setup ? "replaceSetup" : "openThis"),
    cancelLabel: t(replacing ? "hold" : "cancel"),
    body: html`${protectedCopy ? html`<p>${t("accepted")}</p>` : null}
      ${current ? warning(t(dirty ? "discardChanges" : "discard")) : null}
      ${setup ? warning(t("discardSetup")) : null}
      ${pending ? html`<p>${t("needCheck")}</p>${button("checkCopy", t("check"), "outline", "tick")}` : null}
      ${current && dirty ? button("save", t("saveFirst"), "outline", "save") : null}
      ${incoming.demo ? warning(t("demo")) : null}
      <p>${t("source")}</p>
      ${
        l === "es" || current
          ? html`${concerns(incoming, issues, t)}${comparison(incoming, current, l)}
        <details class="file-detail"><summary>${t("details")}</summary><div lang="en">${details}</div></details>`
          : details
      }
      <p class="caption">${t("editor")}</p>`,
  }));
}
