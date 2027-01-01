import { compact, P, tokens } from "./quote-numbers";

// A wider net for contradictions than for supporting citations. Never
// return text from this inspection or turn it into a new suggestion.
export type PriceField = "total" | "deposit";
const controls = new RegExp(P.priceControls.source, "gu");
const other = new RegExp(P.otherTotal.source, "gu");
const policies = new RegExp(P.pricePolicy.source, "gu");
const article = new RegExp(P.priceArticle.source, "gu");
const money = new RegExp(P.money.source, "gu");

function headings(s: string) {
  const rest = s.replace(other, " ");
  const total = !P.priceStreet.test(s) && (P.priceHeading.test(rest) || P.maybeTotal.test(rest));
  const deposit = P.depositHeading.test(s) || P.maybeDeposit.test(s);
  return { total, deposit };
}

export function priceRow(lower: string) {
  const shadow = compact(lower.normalize("NFKC").replace(controls, "")).toLowerCase();
  const fields = headings(shadow);
  const signal = P.priceSignal.test(shadow);
  const foreign = !P.priceWeight.test(shadow) && P.foreign.test(shadow.replace(article, " "));
  const excessive = lower.length > 300 && (signal || fields.total || fields.deposit);
  return { shadow, fields, signal, foreign, excessive };
}
type Row = ReturnType<typeof priceRow>;

// Apply a neighboring qualifier to the proposed number. A properly
// separated rate is its own charge. An amount printed above an unrelated
// deposit heading still blocks a deposit, without claiming a new total.
export function priceEvidence(row: Row, lower: string, prior: string, next: string, after: string) {
  const { shadow, fields } = row;
  const digits = /[0-9]/.test(shadow);
  const detached =
    !digits &&
    (P.detached.test(shadow) ||
      P.priceBare.test(shadow) ||
      (P.detachedValue.test(next) && !P.priceQuantity.test(next)) ||
      (P.detachedValue.test(prior) && !P.priceQuantity.test(prior)));
  const doubtful =
    !P.priceMetadata.test(shadow) &&
    (P.pricePending.test(shadow.replace(policies, " ")) ||
      P.priceSpelled.test(shadow) ||
      (!digits && P.priceVersion.test(shadow)));
  const active =
    (fields.total || fields.deposit) &&
    (row.signal ||
      detached ||
      doubtful ||
      (P.priceNumber.test(shadow) && !P.priceDate.test(shadow)));
  const rate = P.priceLine.test(next);
  const otherField = () => {
    const later = headings(after);
    return fields.total !== later.total && fields.deposit !== later.deposit;
  };
  const blocked =
    !digits ||
    lower !== shadow ||
    detached ||
    doubtful ||
    fields.total === fields.deposit ||
    (P.prior.test(prior) && !P.priceParty.test(prior) && !P.priceLine.test(prior)) ||
    (P.following.test(next) &&
      !rate &&
      !(P.detachedValue.test(next) && P.detached.test(after) && otherField())) ||
    P.unsafe.test(lower) ||
    P.question.test(lower) ||
    P.priceVersion.test(lower);
  return { active, blocked };
}

// A repeat with another clear label may agree with an existing
// citation. This permissive vocabulary cannot originate one.
export function repeats(text: string, field: PriceField, expected: number) {
  const expression = field === "total" ? P.priceRecognition : P.depositRecognition;
  const items = tokens(text, true);
  const item = items[0];
  return (
    items.length === 1 &&
    item &&
    item.value === expected &&
    /\$|usd/u.test(item.text) &&
    expression.test(item.template) &&
    [...text.matchAll(money)].length === 1
  );
}

export function validService(text: string, label: string, cents: number) {
  const { fields } = priceRow(text);
  return (
    !fields.total &&
    !fields.deposit &&
    !P.priceHold.test(label) &&
    (cents < 0 || !P.priceCredit.test(label))
  );
}
