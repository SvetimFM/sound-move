// The location category and paperwork come only from the resident.
// Neither trip endpoints nor a moving-company check can select local law.
import * as E from "./engine.mjs";
import * as Rental from "./rentaldata.mjs";
import * as RW from "./rentalwords.mjs";

export const text = (key, lang = "en") =>
  (RW.words[key] ?? RW.words.badRecord)[lang === "es" ? 1 : 0];
export const label = (group, value, lang) => text(`${group}_${value}`, lang);
export const begin = (home) => ({
  home,
  region: "unsure",
  deposit: "unsure",
  checklist: "unsure",
  keys: "unsure",
  room: "entry",
  number: 1,
  observedOn: null,
  areas: [],
});
export function guidance({ home, region, deposit, checklist, keys }) {
  const local = region === "seattle" || region === "washington";
  const paid = deposit !== "no";
  const leaving = home === "leaving";
  const returned = leaving && ["exchanged", "receipt"].includes(keys);
  const area = leaving ? (returned ? "afterStep" : "leaveStep") : "enterStep";
  const handoff =
    keys === "exchanged" ? "askReceipt" : keys === "receipt" ? "keepReceipt" : "arrangeKeys";
  const paper =
    checklist === "lost"
      ? paid && local
        ? "needFreeCopy"
        : "needCopy"
      : checklist === "missing"
        ? "askOriginal"
        : checklist === "incomplete"
          ? "correct"
          : checklist === "signed"
            ? "compareSheet"
            : !leaving && paid
              ? "beforeDeposit"
              : "findSheet";
  const steps = checklist === "signed" ? [area, paper, handoff] : [paper, area, handoff];
  const script =
    checklist === "lost"
      ? "askLost"
      : checklist === "incomplete"
        ? "askChange"
        : checklist === "missing"
          ? "askMissing"
          : keys === "exchanged"
            ? "askKeys"
            : !leaving
              ? "askIn"
              : !returned
                ? "askOut"
                : paid
                  ? "askMail"
                  : "askKeep";
  const context = [];
  if (deposit === "unsure") context.push("clarifyDeposit");
  if (!local) context.push("locality");
  else if (paid) context.push("waChecklist");
  if (leaving && paid) {
    context.push("mail");
    if (local) context.push("waReturn", "noClock");
    context.push("disputeStep");
  }
  if (region === "seattle") context.push("helpCity");
  context.push("seek");
  const sources = local ? ["sourceStart", ...(leaving ? ["sourceEnd"] : [])] : [];
  if (region === "seattle") sources.push("sourceCity", "sourceHelp");
  return { steps, script, context, sources };
}

export function roomTitle(w, lang) {
  return `${label("home", w.home, lang)} · ${label("room", w.room, lang)} ${w.number}`;
}
export const titles = ["regionName", "depositName", "checklistName", "keyStatus"];
export const fields = ["region", "deposit", "checklist", "keys"];
export function answers(w, lang) {
  return fields.map((key, i) => [text(titles[i], lang), label(key, w[key], lang)]);
}
export function finding(area, lang, include = false) {
  const pieces = [label("condition", area.condition, lang)];
  if (area.concerns.length)
    pieces.push(area.concerns.map((k) => label("concerns", k, lang)).join(", "));
  if (area.hasPhoto) pieces.push(text("photoMark", lang));
  if (include && area.detail) pieces.push(area.detail);
  return pieces.join(" · ");
}
export function overview(w, lang) {
  const result = Rental.summary(w);
  return `${text("seen", lang)} · ${result.observed}     ${text("concernCount", lang)} · ${result.concerns}`;
}
export function report(w, lang, { include = false, demo = false } = {}) {
  if (Rental.issue(w, E.validDay)) return null;
  const t = (k) => text(k, lang);
  const result = Rental.summary(w);
  const areas = w.areas.map((a) => `${label("part", a.part, lang)} — ${finding(a, lang, include)}`);
  const lines = [
    ...(demo ? [t("demoWarning")] : []),
    t("copyTitle"),
    roomTitle(w, lang),
    w.observedOn ? `${t("dayLabel")} · ${w.observedOn}` : t("noDay"),
    "",
    overview(w, lang),
    ...areas,
    "",
    result.open.length
      ? `${t("leftOpen")} — ${result.open.map((k) => label("part", k, lang)).join(", ")}`
      : t("allSeen"),
    ...(!include && w.areas.some((a) => a.detail) ? [t("omitText")] : []),
    "",
    t("summaryLimit"),
  ];
  return lines.join("\n");
}
