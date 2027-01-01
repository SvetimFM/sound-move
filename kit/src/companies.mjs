import * as E from "./engine.mjs";
import * as X from "./planning.mjs";
import * as S from "./scope.mjs";
import * as U from "./ui.mjs";

const { html, button, go, select, check, input, date, pair, group, datalist, warning } = U;
const hint = (s) => html`<p class="caption">${s}</p>`;
const read = (fd, key) => String(fd.get(key) ?? "").trim();
const route = (b) => (E.route(b.profile).key === "state" ? "other_state" : E.route(b.profile).key);
export function row(b, id) {
  const value = X.leads(b).find((r) => r.id === id);
  if (!value) throw new Error("Reopen the current company list.");
  return value;
}
const focus = (id, message) => ({ page: "companies", anchor: `company-${id}`, message });
const recent = (b, id) => X.contacts(b, id).at(-1);
const paused = (b, id) => X.paused(recent(b, id)?.kind);
const dateLine = (r) =>
  [
    X.NOTES[r.kind],
    r.surveyOn ? E.when(r.surveyOn) : null,
    r.followUpOn ? `Follow up ${E.when(r.followUpOn)}` : null,
  ]
    .filter(Boolean)
    .join(" · ");
const ref = (p) => [p.name, X.ROLES[p.role], ...X.identifiers(p)].join(" · ");

export function profile(b, id) {
  const lead = id ? row(b, id) : null,
    p = lead?.profile;
  const number = (key, label) =>
    input(key, label, p?.[key], { mode: "numeric", max: 14, placeholder: "Digits only" });
  return {
    title: p ? "Correct public details" : "Add a company",
    label: p ? "Save correction" : "Keep on my list",
    body: html`<p>Use only the public business name and reported numbers. Leave out personal contacts, street addresses and links.</p>
   ${input("name", "Public business name", p?.name, { required: true })}
   ${input("tradeName", "Trade name, if different", p?.tradeName)}
   ${select("origin", "How you found it", p?.origin ?? "other", X.ORIGINS)}
   ${select("role", "Role the company claims", p?.role ?? "unknown", X.ROLES)}
   ${group(
     "Public registration, if known",
     html`
     ${pair(number("utcId", "UTC company ID"), input("permit", "WA permit", p?.permit, { max: 16, placeholder: "HG… or THG…" }))}
     ${pair(number("usdot", "USDOT number"), number("mc", "MC number"))}
     ${hint("These are different numbers. Keep leading zeros and copy each from its own label. A directory entry can’t establish authority to handle your move.")}`,
   )}
   ${p ? warning("This corrects the working entry for the same firm. Past contact dates stay with it. Existing offers keep their original details. Add a separate entry for a different firm.") : null}
   ${check("confirmed", "I checked these business details against my source.", false)}
   ${X.leads(b).some((l) => l.id !== id) ? check("separate", "If a name or number overlaps another entry, I checked both and need to keep them separate.", false) : null}`,
    apply(n, fd) {
      if (!fd.has("confirmed")) throw new Error("Review the public details before keeping them.");
      const profile = {
        name: read(fd, "name").normalize("NFKC"),
        tradeName: read(fd, "tradeName").normalize("NFKC") || null,
        role: read(fd, "role"),
        origin: read(fd, "origin"),
        utcId: read(fd, "utcId") || null,
        permit: read(fd, "permit").toUpperCase() || null,
        usdot: read(fd, "usdot") || null,
        mc: read(fd, "mc") || null,
      };
      const duplicate = X.duplicates(n, profile, id)[0];
      if (duplicate && !fd.has("separate"))
        throw new Error(
          `A name or number overlaps ${duplicate.profile.name}. Check the existing entry or confirm you need both.`,
        );
      if (id) {
        const current = row(n, id);
        if (profile.role === "labor" && current.offerIds.length)
          throw new Error(
            "A transport quote is attached. Check the company and remove the link before switching to labor only.",
          );
        current.profile = profile;
        current.occurredAt = new Date().toISOString();
        return focus(id, "Public details updated. Check the original paperwork separately.");
      }
      const added = E.make({ profile, offerIds: [] });
      X.use(n).leads.push(added);
      return focus(added.id, "Company added. Verify its role and service independently.");
    },
  };
}
export function contact(b, id) {
  const l = row(b, id),
    last = recent(b, id),
    stopped = X.paused(last?.kind);
  const priorDates = last?.surveyOn || last?.followUpOn;
  return {
    title: "Record contact or a decision",
    label: "Keep this update",
    body: html`<h3>${l.profile.name}</h3>
  ${contactNotice(b, l)}
  ${last ? hint(`Current · ${dateLine(last)}`) : null}
  <p>Record what happened outside Homer. A new update replaces earlier reminders. The earlier dates will stay in history.</p>
  ${select("kind", "What happened?", stopped ? "reopen" : "called", X.NOTES)}
  <div id="survey-date" hidden>${date("surveyOn", "Survey date", null)}</div>
  <div id="follow-date">${date("followUpOn", "Follow up", null)}</div>
  ${priorDates ? check("replace", "Replace the dates above. I included any reminders I still need.", false) : null}
  ${hint("Declined or unavailable pauses reminders for this company. This doesn’t contact anyone, cancel an appointment or update earlier calendar exports.")}`,
    apply(n, fd) {
      if (priorDates && !fd.has("replace"))
        throw new Error(
          "Check which reminders should stay and confirm replacing the earlier dates.",
        );
      const kind = read(fd, "kind");
      X.use(n).contacts.push(
        E.make({
          leadId: id,
          kind,
          route: route(n),
          surveyOn: read(fd, "surveyOn") || null,
          followUpOn: read(fd, "followUpOn") || null,
        }),
      );
      return focus(
        id,
        X.paused(kind)
          ? "Contact paused. No new reminders for this company."
          : "Updated here. No message was sent.",
      );
    },
  };
}
export function remove(b, id) {
  const l = row(b, id);
  return {
    title: "Remove this company?",
    label: "Remove from list",
    danger: true,
    body: html`<h3>${l.profile.name}</h3><p>Remove its business details, contact history, reminders and links. Offers keep their own names, terms, checks and payments.</p>
 ${l.offerIds.length ? warning("Registration and role warnings based on this link will no longer appear. Check each linked offer directly.") : null}
 ${hint("Previous downloads, printouts and calendar exports stay unchanged.")}`,
    apply(n) {
      const p = X.use(n);
      p.leads = p.leads.filter((x) => x.id !== id);
      p.contacts = p.contacts.filter((x) => x.leadId !== id);
      return { page: "companies", message: "Company removed. Any offers remain in Movers." };
    },
  };
}
export function connect(b, id) {
  const o = E.byId(b.offers, id);
  const earlier = X.related(b, o);
  const leads = X.leads(b).filter((l) => l.profile.role !== "labor");
  const direct = earlier.find((l) => l.offerIds.includes(id));
  if (!o || (!direct && earlier.length) || !leads.length)
    throw new Error("Check the earlier quote and company link first.");
  const choice = Object.fromEntries(leads.map((l) => [l.id, ref(l.profile)]));
  return {
    title: direct ? "Check company link" : "Link to a company",
    label: direct ? "Save link" : "Link for review",
    body: html`<h3>${E.offerLabel(o)}</h3>
 ${select("lead", "Company on my shortlist", direct?.id ?? "", { "": direct ? "Remove this link" : "Select a company", ...choice })}
 <p>Link the business that issued the offer. Check the carrier separately. Revisions may inherit the link. This never verifies the company or changes your reference for payments.</p>
 ${direct ? warning("Removing or changing a link can change the discrepancies shown for this offer. Earlier links may still apply.") : null}
 ${check("confirmed", "I checked the offer and the company records.", false)}`,
    apply(n, fd) {
      const lead = read(fd, "lead");
      if (!fd.has("confirmed")) throw new Error("Check the paperwork before linking a company.");
      if (!direct && !lead) throw new Error("Choose a company.");
      if (lead && !leads.some((l) => l.id === lead))
        throw new Error("Choose a transport company from this list.");
      if (direct) {
        const old = row(n, direct.id);
        old.offerIds = old.offerIds.filter((x) => x !== id);
      }
      if (lead) row(n, lead).offerIds.push(id);
      return {
        page: "movers",
        anchor: `offer-${id}`,
        message: lead
          ? "Linked for review. Check the company and carrier."
          : "Direct link removed.",
      };
    },
  };
}
export function offerControl(b, o) {
  if (!X.leads(b).some((r) => r.profile.role !== "labor")) return null;
  const linked = X.related(b, o);
  const editable = !linked.length || linked.some((l) => l.offerIds.includes(o.id));
  return html`<div class="line">
 ${linked.length ? html`<small>Shortlist · ${linked.map((l) => l.profile.name).join(", ")}</small>` : null}
 ${editable ? button("linkLead", linked.length ? "Check link" : "Link to shortlist", "link", null, o.id) : hint("Linked through an earlier offer.")}</div>`;
}

export function request(b, id, fd = null) {
  const lead = id ? row(b, id) : null;
  if (lead && paused(b, id))
    throw new Error("Resume contact on the shortlist before preparing a new request.");
  const options = Object.fromEntries(
    ["cities", "windows", "access", "count", "loading", "unloading"].map((name) => [
      name,
      !!fd?.has(name),
    ]),
  );
  return S.estimateRequest(b, options, lead?.profile.role === "labor");
}
// For the household only. Never include findings in request(), a
// downloaded draft or the mover-facing print view.
function linkedOffers(b, lead) {
  return b.offers.filter((o) => X.related(b, o).some((r) => r.id === lead.id));
}
function contactNotice(b, lead, linked = linkedOffers(b, lead)) {
  const issues = new Set();
  for (const o of linked) {
    const details = E.handoff(b, o).concerns;
    for (const reason of details) issues.add(reason);
  }
  if (!issues.size) return null;
  return warning(html`<strong>Check the linked offer before sharing details</strong>
    ${[...issues].map((text) => html`<br>${text}`)}<br>
    Use a number you find independently. Review each affected offer in Movers.`);
}
export function choices(b, id) {
  const lead = id ? row(b, id) : null;
  const details = S.requestDetails(b);
  const options = {
    cities: "Cities and states",
    windows: "Requested dates",
    access: "Access and services",
    count: "Total piece and carton counts",
  };
  return html`${lead ? contactNotice(b, lead) : null}<fieldset data-request="${id}"><legend>Details to include</legend>
 ${hint("All optional. Changing a choice rebuilds the text. No item labels, prices or contacts are copied from the plan.")}
 ${lead?.profile.role === "labor" ? html`${check("loading", "Loading at pickup", false)}${check("unloading", "Unloading at delivery", false)}` : null}
 ${Object.entries(options)
   .filter(([key]) => details[key])
   .map(([key, label]) =>
     check(key, html`${label}<small class="request-preview">${details[key]}</small>`, false),
   )}
 </fieldset>`;
}

function card(b, l) {
  const p = l.profile,
    codes = X.identifiers(p),
    history = X.contacts(b, l.id),
    latest = history.at(-1);
  const stopped = paused(b, l.id),
    linked = linkedOffers(b, l);
  const issues = [];
  if (X.duplicates(b, p, l.id).length)
    issues.push("A name or public number overlaps another entry. Check for duplicate firms.");
  if (p.role === "labor")
    issues.push(
      "Confirm who employs the crew and how damage is handled. Recheck the service if they will transport anything.",
    );
  else {
    if (p.role === "broker")
      issues.push("A broker arranges transport. Identify and check the carrier before handoff.");
    if (["both", "unknown"].includes(p.role))
      issues.push("Confirm the role on this move and who takes custody.");
    if (!X.numbers(p, route(b)).length)
      issues.push(
        route(b) === "washington"
          ? "Ask about the Washington household goods permit."
          : "Confirm registrations for this service and route.",
      );
  }
  if (!stopped && latest) {
    if (latest.route !== route(b))
      issues.push(
        "The route has changed. Recheck service and authority before relying on this contact.",
      );
    if (latest.surveyOn && E.dates(b).pickup && latest.surveyOn >= E.dates(b).pickup)
      issues.push("The survey is on or after your first pickup day. Confirm both dates.");
    if (latest.followUpOn && latest.followUpOn < E.dayLocal())
      issues.push("The follow-up date has passed. Check whether you still need a reply.");
  }
  return html`<section class="company" tabindex="-1" id="company-${l.id}">
 <div class="line"><p class="kicker">${X.ROLES[p.role]}</p>
 ${U.iconBtn("lead", `Correct details for ${p.name}`, "edit", l.id)}</div>
 <h2>${p.name}</h2>${p.tradeName ? hint(`Also known as ${p.tradeName}`) : null}
 ${hint([X.ORIGINS[p.origin], ...codes].join(" · "))}
 ${latest ? html`<p><strong>${dateLine(latest)}</strong></p>` : null}
 ${contactNotice(b, l, linked)}
 ${[...new Set(issues)].map(warning)}
 <div class="actions">
 ${stopped ? null : button("estimateRequest", "Draft request", "outline small", "file", l.id)}
 ${button("contact", stopped ? "Resume contact" : "Log contact or survey", "link", "time", l.id)}
 ${stopped || p.role === "labor" ? null : button("leadOffer", "Record quote", "link", "plus", l.id)}
 ${!stopped && p.role === "labor" ? go("transport", "See bookings") : null}
 </div>
 ${linked.length ? html`<p class="caption">Linked offers</p>${linked.map((o) => html`<div>${button("seeOffer", E.offerLabel(o), "link", null, o.id)}</div>`)}` : null}
 <details><summary>Details & history</summary>
 ${datalist([
   ["Public details saved", E.instant(l.occurredAt)],
   ["Role as described", X.ROLES[p.role]],
   ["Source", X.ORIGINS[p.origin]],
 ])}
 ${hint("A name or number on this list is unverified. Check the actual written offer and each party in Movers.")}
 ${history.length ? html`<ul>${history.reverse().map((r) => html`<li>${dateLine(r)}<br><small>${E.instant(r.occurredAt)} · ${X.ROUTES[r.route]}</small></li>`)}</ul>` : null}
 ${button("eraseLead", "Remove this company", "link concern", "bin", l.id)}
 </details></section>`;
}
export function shortcut(b) {
  const leads = X.leads(b);
  const active = leads.filter((l) => !paused(b, l.id)).length;
  return html`<section>
 ${U.section("Shortlist", button("lead", "Add company", "outline small", "plus"))}
 <p>${leads.length ? `${active} active · ${leads.length - active} paused. Check each offer against the original business details.` : b.offers.length ? "Keep a list of companies to compare. Check each offer against the original business details." : "Start before you have a quote. Find the official lists and keep track of calls and survey dates."}</p>
 ${go("companies", leads.length ? "Open shortlist" : "Find movers & start a list")}</section>`;
}
export function dates(b) {
  const entries = X.schedule(b);
  if (!entries.length) return null;
  return html`<section><h2>Company dates</h2>${entries.map(
    (v) => html`<div class="reserve">
  <small>${E.dayName(v.day)} · ${v.key === "surveyOn" ? "Survey" : "Follow up"}</small>
  ${button("seeLead", v.lead.profile.name, "link", null, v.lead.id)}
 </div>`,
  )}
 ${hint("Change these dates in your contact log. They are included in the private calendar export.")}</section>`;
}
export function page(b) {
  const leads = X.leads(b),
    stopped = leads.filter((l) => paused(b, l.id)),
    active = leads.filter((l) => !paused(b, l.id));
  return html`${U.head("Company shortlist", "Track contacts and surveys before a quote. No company is verified or contacted here.", [button("lead", "Add company", "solid", "plus"), go("movers", "Movers & quotes")])}
 <div class="spread"><div class="flow">
 ${active.length ? active.map((l) => card(b, l)) : U.empty(stopped.length ? "No active contacts" : "Start with the official list", "Choose companies independently. Keep public details only. Ask for comparable written estimates and check each service.", button("lead", "Add a business", "link", "plus"))}
 ${stopped.length ? html`<h2>Paused contacts</h2>${stopped.map((l) => card(b, l))}` : null}
 </div><aside>
 ${U.regulator(b.profile)}
 <section><h2>Start with a separate source</h2>
 <ol><li>Look up public records yourself. Match the legal name, role, service and numbers on every revision.</li>
 <li>Use a number you found independently to ask about the actual carrier, survey, crew, payment and complaint history.</li>
 <li>Keep the originals. After getting a bid, record its terms and your separate company check under Movers.</li></ol>
 ${button("profile", "Check your route", "link", "edit")}
 </section>
 <section><h2>Compare the same work</h2>
 <p>Keep a single list of work for every company. Include stairs, parking limits, packing and setup.</p>
 ${button("access", "Check access & services", "link", "edit")}</section>
 </aside></div>`;
}
