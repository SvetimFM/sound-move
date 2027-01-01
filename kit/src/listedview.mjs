// Only ever mounted inside the recorded check for a specific offer and party.
// Raw clipboard text does not enter the form, the book or the temporary checker.
import * as Identity from "./identity.mjs";
import * as Listed from "./listed.mjs";
import * as Registration from "./registration.mjs";
import * as U from "./ui.mjs";
import * as Verify from "./verify.mjs";

const { html, button, warning } = U;
const phrase = (key) => Identity.words[key][0];
const stops = {
  unsupported: "Confirm which regulator covers the route first.",
  unreadable:
    "Couldn’t separate one complete listing. Some layouts and letters need manual entry. Set the copy aside and check the exact name, number, phone and authority against the original page.",
  inactive: phrase("inactiveAccount"),
  date: phrase("dataInvalid"),
  restricted: phrase("listingBlock"),
  role: phrase("listingRole"),
  row: "Finish or clear the single permit line before using a whole record.",
  name: "The official name you entered differs from the copy.",
  number: "The registration you entered differs from the copy. Check every zero and the prefix.",
  phone: "The listed phone you entered differs from the copy. Check the original page.",
  business:
    "The name on the offer differs from the copied legal name. Check the spelling and any trade name with the office.",
  seller: "That number also appears for the seller. Check the carrier’s own paperwork and listing.",
  paper:
    "The number on the paperwork differs from the copy. Check the type and every digit. A USDOT number cannot stand in for an MC number.",
  compare:
    "The phone on the offer differs. Include the listed phone to record the difference or set this copy aside and check by hand.",
  filled: "These fields are already filled. Compare your entries with the original record.",
};
const cautions = {
  paper: "Get the written number from this party’s paperwork. This copy cannot supply it.",
  temporary: "Temporary permit. Ask UTC about effective dates for your move.",
  mixed: phrase("checkScope"),
  uncertain: "Get the company’s role in writing. Check who will take custody.",
  noPhone: phrase("noOffice"),
  different: "The phone on the offer differs. Check the independent number before paying.",
  partial: "Check the phone on the offer. You’ll need both full numbers to compare.",
};
let sequence = 0;

export function control({ route }) {
  if (!Listed.enabled(route)) return null;
  const wa = route === "washington";
  return html`<div class="verify-listing in-check">
    <details id="directory-control">
      <summary>${phrase(wa ? "pasteWA" : "pasteUS")}</summary>
      <p>${phrase(wa ? "selectWA" : "selectUS")}</p>
      <p class="caption" id="directory-help">Use the English listing you found yourself. You’ll see a preview first. When you save, the check keeps the public name, registration and your answers. The copied block and phone digits stay out of the file.</p>
      <label class="field"><span>${phrase("target")}</span>
      <textarea id="directory-input" rows="2" autocorrect="off" autocapitalize="none" autocomplete="off" spellcheck="false" aria-describedby="directory-help"></textarea></label>
    </details>
    <div id="directory-review" tabindex="-1" role="group" aria-label="Copied record" aria-describedby="directory-hold directory-status"></div>
    <p class="caption" tabindex="-1" id="directory-status" role="status"></p>
  </div>`;
}
function preview({ record, id, includePhone, multiple }) {
  const permit = record?.permit;
  return html`<h3>${record ? phrase("preview") : multiple ? phrase("several") : "Check the original page"}</h3>
    ${record ? html`<p>${phrase(record.kind)}${permit ? html` · ${phrase(permit.status)} · ${phrase(permit.temporary ? "temporary" : "permanent")}` : null}</p>` : null}
    ${Verify.dateMessage(record?.stamp, "en")}
    <div id="directory-hold" role="status"></div>
    ${
      record
        ? html`
    ${U.datalist([["Legal name", record.name], [permit ? "Permit" : "USDOT", record.number], ...(record.phone ? [["Office", record.phone]] : [])])}
    ${record.phone && record.stamp?.kind !== "impossible" ? html`<label class="check" id="directory-option"><input id="directory-phone" type="checkbox" ${includePhone ? "checked" : ""}><span>Use the listed phone for comparison</span></label>` : null}`
        : null
    }
    <div id="directory-verdict" role="status"></div>
    ${button("removeListingFields", "Set copy aside", "plain", null, id)}`;
}
function fieldsOf(form) {
  const values = {};
  for (const key of [
    "permitLine",
    "registeredName",
    "registration",
    "carrierPaper",
    "phoneListed",
    "phoneOffered",
  ])
    values[key] = form.elements[key]?.value;
  return values;
}
function assess(registry, form) {
  const { record, includePhone } = registry.pending;
  return Listed.assess(registry, record, fieldsOf(form), includePhone);
}
export function refresh(registry, form) {
  const status = form.querySelector("#directory-status");
  if (status) status.textContent = "";
  if (!registry.pending) return;
  const { record, id, multiple } = registry.pending;
  if (multiple) {
    // Even a reused form must have no previous command or phone choice.
    form.querySelector("#directory-verdict").replaceChildren();
    const option = form.querySelector("#directory-option");
    if (option) option.hidden = true;
    Verify.updateRows(
      form.querySelector("#directory-hold"),
      multiple,
      Listed.paperNumber(registry, fieldsOf(form)),
      "en",
    );
    return;
  }
  const option = form.querySelector("#directory-option");
  const { stop, notes, values } = assess(registry, form);
  if (option)
    option.hidden =
      !!form.elements.phoneListed.value.trim() ||
      !!(stop && stop !== "compare" && stop !== "filled");
  const count = Object.keys(values).length;
  const label = count === 1 ? "Fill 1 blank" : `Fill ${count} blanks`;
  const names = [
    values.registeredName && "name",
    values.registration && "registration",
    values.phoneListed && "office phone",
  ].filter(Boolean);
  U.mount(
    form.querySelector("#directory-hold"),
    html`${stop ? warning(stops[stop]) : null}
    ${stop && stop !== "date" && record?.stamp?.kind === "impossible" ? warning(stops.date) : null}
    ${stop && record?.permit?.temporary ? warning(cautions.temporary) : null}`,
  );
  U.mount(
    form.querySelector("#directory-verdict"),
    html`
    ${notes.map((key) => warning(cautions[key]))}
    ${
      stop
        ? null
        : html`<p class="caption">Check the live page before filling in ${names.length > 1 ? `${names.slice(0, -1).join(", ")} and ${names.at(-1)}` : names[0]}. A copy can be out of date. Typed entries stay as you wrote them.</p>
    ${button("useListingFields", label, "outline", null, id)}`
    }`,
  );
}
function focus(element) {
  element.focus({ preventScroll: true });
  element.scrollIntoView({ block: "nearest" });
}
function reset(registry, form) {
  const fields = form.elements;
  if (fields.resolveConcerns) fields.resolveConcerns.checked = false;
  form.querySelector("#registrationHint").textContent = Registration.edit(
    registry,
    fields,
    "registeredName",
  );
  form.querySelector("#directory-status").textContent = "";
  form.querySelector(".error").hidden = true;
}
export function review(registry, form) {
  const { stop } = assess(registry, form);
  form.querySelector("#directory-status").textContent = registry.pending.multiple
    ? "Set the copy aside before saving. Check these permits with UTC and enter your findings by hand."
    : stop === "restricted" || stop === "inactive"
      ? "Set this copy aside before saving. If you confirmed a restriction on the original page, record it under authority."
      : stop
        ? "Set this copy aside or correct the entries above before saving."
        : "Use the copied fields or set the copy aside before saving.";
  focus(form.querySelector("#directory-review"));
}
export function paste(registry, dialog, event) {
  const input = event.target;
  if (input.id !== "directory-input") return;
  event.preventDefault();
  input.value = "";
  const form = input.form;
  if (
    !dialog.open ||
    !form ||
    !dialog.contains(input) ||
    registry.pending ||
    !Listed.enabled(registry.route)
  )
    return;
  const control = form.querySelector("#directory-control");
  if (!control?.open || control.hidden || input !== form.querySelector("#directory-input")) return;
  if (event.type !== "paste") {
    form.querySelector("#directory-status").textContent =
      "Paste the listing here, or use the fields below to enter details by hand.";
    return;
  }
  reset(registry, form);
  let selection;
  try {
    selection = Listed.select(registry.route, event.clipboardData?.getData("text/plain"));
  } catch {
    selection = null;
  }
  const record = selection?.record ?? null;
  registry.pending = {
    id: String(++sequence),
    record,
    multiple: selection?.multiple ?? null,
    includePhone: !!(
      record?.phone &&
      record?.stamp?.kind !== "impossible" &&
      form.elements.phoneOffered.value.trim() &&
      !form.elements.phoneListed.value.trim()
    ),
  };
  control.open = false;
  control.hidden = true;
  const submit = form.querySelector('button[type="submit"]');
  if (submit) submit.textContent = "Review copy";
  const target = form.querySelector("#directory-review");
  U.mount(target, preview(registry.pending));
  refresh(registry, form);
  focus(target);
}
export function edit(registry, dialog, event) {
  const field = event.target;
  if (field.id === "directory-input") {
    paste(registry, dialog, event);
    return true;
  }
  if (field.id !== "directory-phone") return false;
  if (
    registry.pending &&
    dialog.open &&
    dialog.contains(field) &&
    field === field.form?.querySelector("#directory-phone")
  ) {
    registry.pending.includePhone = field.checked;
    refresh(registry, field.form);
  }
  return true;
}
export function choose(registry, dialog, trigger, apply) {
  const form = trigger.form;
  if (
    !registry.pending ||
    trigger.dataset.id !== registry.pending.id ||
    !form ||
    !dialog.open ||
    !dialog.contains(trigger) ||
    form !== dialog.querySelector("#modal")
  )
    return false;
  const { stop, values } = assess(registry, form);
  if (apply && stop) {
    refresh(registry, form);
    review(registry, form);
    return false;
  }
  registry.pending = null;
  reset(registry, form);
  form.querySelector("#directory-review").replaceChildren();
  const control = form.querySelector("#directory-control");
  control.hidden = false;
  const submit = form.querySelector('button[type="submit"]');
  if (submit) submit.textContent = "Keep my check";
  const status = form.querySelector("#directory-status");
  if (!apply) {
    status.textContent = "Copy set aside. Enter details by hand or paste another record.";
    focus(control.querySelector("summary"));
    return false;
  }
  const entries = Object.entries(values);
  for (const [key, value] of entries) {
    const field = form.elements[key];
    field.value = value;
    field.dispatchEvent(new Event("input", { bubbles: true }));
  }
  const fields = form.elements;
  const next = Registration.phonePrompt(fields.phoneOffered.value, fields.phoneListed.value);
  const paper =
    fields.carrierPaper && !fields.carrierPaper.value.trim()
      ? "The carrier’s written number still needs its own document."
      : null;
  status.textContent = [
    `${entries.length === 1 ? "1 field" : `${entries.length} fields`} filled.`,
    paper,
    next,
    "Review the details below, check authority and record the office’s answer. Nothing saved yet.",
  ]
    .filter(Boolean)
    .join(" ");
  focus(status);
  return true;
}
