import * as G from "./cautions.mjs";
import * as E from "./engine.mjs";
import * as PayPanel from "./paypanel.mjs";
import * as PayWords from "./paywords.mjs";
import * as X from "./planning.mjs";
import * as U from "./ui.mjs";

const { html, button, link } = U;

// The warning button contains only its local pointers. Don't route by a
// display number, company name, message, DOM position or the last call.
function pointer(a) {
  return [a.offerId, a.subject ?? "list", a.checkId ?? a.leadIds.join("."), a.rank].join(":");
}
function version(b, id) {
  const index = b.offers.findIndex((o) => o.id === id);
  if (index < 0) throw new Error("Reopen this move to check the latest offer.");
  return `Offer #${index + 1}`;
}
function reviewLabel(b, a) {
  const who = !a.subject
    ? "Compare shortlist"
    : a.subject === "carrier"
      ? "Review carrier check"
      : "Review company check";
  return `${who} · ${version(b, a.offerId)}`;
}
export function concernButton(b, a) {
  return button(
    "concern",
    html`${reviewLabel(b, a)}<span class="sr"> · ${a.name}${a.contextId !== a.offerId ? ` · From ${version(b, a.contextId)}` : null}</span>`,
    "link",
    "file",
    a.contextId,
    pointer(a),
  );
}
export function evidence(b, id, key) {
  const context = E.byId(b.offers, id),
    a = context && E.handoff(b, context).alert;
  const offer = a && E.byId(b.offers, a.offerId);
  if (!offer || pointer(a) !== key)
    throw new Error("This question changed. Check the latest offer and company record.");
  const record = a.checkId && E.byId(b.checks, a.checkId);
  if (a.checkId && (!record || record.subject !== a.subject || record.offerId !== offer.id))
    throw new Error("This check changed. Review the original offer.");
  const companies = a.leadIds ? X.related(b, offer) : [];
  const t = offer.terms;
  const reference = (o) =>
    `${version(b, o.id)} · ${E.OFFER[o.kind]} · ${o.terms.vendor} · ${E.priceText(o.terms.total)}`;
  return {
    temporary: true,
    concern: {
      contextId: id,
      key,
      offerId: offer.id,
      subject: a.subject,
      leadIds: companies.map((l) => l.id),
    },
    title: reviewLabel(b, a),
    body: html`<p class="kicker">${!record ? "Shortlist and offer" : a.subject === "carrier" ? "Named carrier" : "Company on the offer"}</p>
    <h3>${a.name}</h3>
    ${U.warning(a.detail)}
    <p><strong>${reference(offer)}</strong></p>
    ${
      record
        ? html`
      <p>${E.instant(record.occurredAt)} · ${E.SOURCE[record.source]}</p>
      <p>${E.callSummary(b, record) || "No separate call recorded."}</p>
      ${record.registeredName || record.registration ? html`<p>Listed · ${[record.registeredName, record.registration].filter(Boolean).join(" · ")}</p>` : null}
      ${a.imported ? html`<p>Imported note. Check the official source again.</p>` : null}
      ${
        offer.id !== context.id
          ? html`<p>Earlier version. The question belongs here, even if the carrier changed.</p>
        <p>Later · ${reference(context)}</p>`
          : null
      }
      ${button("concernCheck", a.subject === "carrier" ? "Recheck this carrier" : "Recheck this company", "solid", "phone")}
      <p class="caption">Call an independently listed office. A new check leaves earlier concerns open unless you explicitly resolve them.</p>`
        : html`<p>${[E.ROLE[t.role], t.identifier].filter(Boolean).join(" · ")}</p>
    ${companies.map(
      ({ profile: p, id: lead }) => html`<p class="kicker">Shortlist</p>
      <p>${[p.name, p.tradeName, X.ROLES[p.role], ...X.identifiers(p)].filter(Boolean).join(" · ")}</p>
      ${button("concernLead", `Review shortlist · ${p.name}`, "outline", null, lead)}`,
    )}`
    }
    <div class="actions">
       ${button("concernOffer", offer.id === context.id ? "Open the offer" : "Open the earlier offer", "link", "file")}
       ${offer.id !== context.id ? button("concernLater", "Open the later offer", "link", "file") : null}
    </div>`,
  };
}

export function payment(b, id = "", page = PayPanel.start("en")) {
  if (page.recovery) return sent(id, page);
  const offer = id ? E.byId(b.offers, id) : E.chosen(b);
  const row = offer && E.handoff(b, offer);
  const registry = E.route(b.profile).search;
  const { lang } = page;
  const t = PayWords.language(lang);
  const reminder =
    row?.concerns[0] ??
    (offer?.terms.blankFields
      ? G.TOPICS.find((topic) => topic.key === "blanks").action
      : offer?.terms.cashOnly
        ? G.TOPICS.find((topic) => topic.key === "cash").action
        : row?.gaps[0]);
  const context = html`<h3>${t("office")}</h3>
    ${offer && lang === "es" ? html`<p class="caption">${t("context")}</p>` : null}
    ${
      offer
        ? html`<div lang="en"><strong>${offer.terms.vendor}</strong>
      ${reminder ? U.warning(reminder) : null}
      ${row?.alert ? concernButton(b, row.alert) : null}
      </div>`
        : id
          ? U.warning(t("gone"))
          : null
    }
    ${row?.alert ? html`<p class="caption">${t("record")}</p>` : null}
    ${PayPanel.ask(lang, "verify")}
    <div class="actions">${registry ? link(registry, t("registry"), lang) : null}
      ${button("contacts", t("contacts"), "link", "help", lang)}</div>`;
  return {
    temporary: true,
    paymentHelp: true,
    paymentPath: page,
    payOffer: offer?.id ?? id,
    title: t("before"),
    body: PayPanel.content(page, {
      context,
      change: button("paymentTask", t("switchSent"), "outline", "money"),
    }),
  };
}

// Only public topic inputs belong in the output of the local text check.
export function choices(matches = undefined, checked = [], lang = "en") {
  return PayPanel.choices(matches, checked, lang);
}
export function checkedTopics(fields) {
  return G.TOPICS.filter((t) => fields.has(`topic-${t.key}`)).map((t) => t.key);
}
export function readWords(text, checked, lang = "en") {
  return choices(G.topicsIn(text), checked, lang);
}

export function sent(id = "", page = PayPanel.start("en", true)) {
  const { lang } = page;
  const t = PayWords.language(lang);
  return {
    temporary: true,
    paymentPath: page,
    payOffer: id,
    title: t("after"),
    body: html`${PayPanel.content(page, { change: button("paymentTask", t("switchRequest"), "outline") })}
      <div class="actions">${button("contacts", t("contacts"), "link", "help", lang)}</div>`,
  };
}
