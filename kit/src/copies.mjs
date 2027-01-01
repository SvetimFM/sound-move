import * as E from "./engine.mjs";
import * as FileWords from "./filewords.mjs";
import * as Locked from "./locked.mjs";
import * as U from "./ui.mjs";

const { html, button, warning } = U;
const { screen, failure } = FileWords;

function field(id, label, creating) {
  return html`<label class="field"><span>${label}</span>
    <input type="password" id="${id}" autocomplete="${creating ? "new-password" : "current-password"}"
      enterkeyhint="${creating && id === "copyPass" ? "next" : "go"}" autocorrect="off" autocapitalize="none" spellcheck="false" aria-describedby="password-help">
    </label>`;
}
const status = () => html`<p id="copy-status" role="status" class="caption"></p>`;
const local = (t) => html`<p class="caption">${t("trusted")}</p>`;
function details(b, t) {
  return html`<p>${t("contents")}</p>
    ${b.choices ? html`<p>${t("choices")}</p>` : null}
    ${b.walks ? html`<p>${t("rentalDetails")}</p>` : null}
    ${b.shifts ? html`<p>${t("crew")}</p>` : null}
    ${b.deliveryReports ? html`<p>${t("reports")}</p>` : null}
    ${E.hasResolvedCheck(b) ? warning(t("dispute")) : null}
    ${b.demo ? warning(t("demo")) : null}`;
}
export function save(b, pending, available = Locked.available(), lang = "en") {
  return screen({ copy: available ? "protect" : "unavailable" }, lang, (t) => ({
    title: t("creating"),
    label: available ? t("prepare") : null,
    body: html`${pending ? html`<p>${t("missing")}</p>${button("checkCopy", t("check"), "outline", "tick")}` : null}
    ${
      available
        ? html`<p id="password-help">${t("passwordRules")} <strong>${t("recovery")}</strong></p>
      ${field("copyPass", t("newPassword"), true)}
      ${field("copyAgain", t("again"), true)}
      ${status()}
      ${local(t)}`
        : warning(t("noCrypto"))
    }
      ${details(b, t)}
      ${button("plainCopy", t("plain"), "link", "file")}`,
  }));
}

// Only revisions made through E.update may change the records. A receipt
// therefore stays bound to one immutable object, even across async work.
function seal(value) {
  if (value && typeof value === "object") {
    for (const child of Object.values(value)) seal(child);
    Object.freeze(value);
  }
  return value;
}
const prepared = new WeakMap();

export function plain(b, lang = "en") {
  const step = screen({ copy: "plain" }, lang, (t) => ({
    title: t("plainQuestion"),
    label: t("plainDownload"),
    body: html`${warning(t("plainWarning"))}
      ${details(b, t)}
      <p>${t("nextTime")}</p>
      ${Locked.available() ? button("save", t("back"), "link", "lock") : null}`,
  }));
  prepared.set(step, { book: b, copy: "plain" });
  return step;
}
export async function prepare(book, first, second, lang = "en") {
  const bytes = await Locked.protect(seal(book), first, second);
  const step = screen({ copy: "ready" }, lang, (t) => ({
    title: t("prepared"),
    label: t("download"),
    body: html`<p><strong>${t("notSaved")}</strong></p>
      <p>${t("keep")} <strong>${t("lost")}</strong></p>
      <p>${t("nextTime")} ${t("compatible")}</p>
      <p class="caption">${t("only")}</p>`,
  }));
  prepared.set(step, { book, bytes, copy: "ready" });
  return step;
}
export function unlock(input, available = Locked.available(), lang = "en", current) {
  if (input.phoneList) {
    const problem = current?.demo
      ? "phoneExample"
      : current?.stage === "closed"
        ? "phoneClosed"
        : current?.items.length >= 1000
          ? "phoneFull"
          : null;
    if (problem)
      return screen({ copy: "listBlocked" }, lang, (t) => ({
        title: t("phoneTitle"),
        body: html`<p>${t("phoneScope")}</p>${warning(t(problem))}`,
      }));
  }
  if (!available) throw failure("noCrypto");
  return screen({ copy: "unlock", input }, lang, (t) => ({
    title: t(input.phoneList ? "phoneTitle" : "unlock"),
    label: t("review"),
    body: html`${input.phoneList ? html`<p>${t("phoneScope")}</p>` : null}<p id="password-help">${t("passwordHelp")}</p>
    ${field("copyPass", t("password"), false)}${status()}
    <p>${t(input.phoneList ? "phonePrivate" : "visible")}</p>${local(t)}`,
  }));
}
export function inventory(rows, current, confirm, lang = "en") {
  let loose = 0,
    cartons = 0,
    aside = 0;
  for (const row of rows) {
    if (row.type === "box") cartons++;
    else if (row.disposition === "move") loose += row.quantity;
    else aside += row.quantity;
  }
  return screen({ copy: "list", confirm }, lang, (t) => ({
    title: t("phoneTitle"),
    label: t("phoneContinue"),
    body: html`<p>${t(current ? "phoneActive" : "phoneFresh")}</p>
    <p><strong>${t("phoneLines")} · ${rows.length}</strong><br>
    ${t("phoneItems")} · ${loose}<br>${t("phoneBoxes")} · ${cartons}<br>${t("phoneAside")} · ${aside}</p>
    <p>${t("phoneLabels")}</p><p>${t("phoneReview")}</p>
    <p class="caption">${t("phonePrivate")}</p>`,
  }));
}

export function check(protectedCopy, lang = "en") {
  return screen({ copy: "check" }, lang, (t) => ({
    title: t("verify"),
    body: html`<p>${t(protectedCopy ? "checkProtected" : "checkPlain")} ${t("checkHint")}</p>
    ${button("verifyDownload", t("choose"), "solid", "file")}
    <input type="file" id="verify-copy" accept=".json,application/json" hidden aria-label="${t("picker")}">
    ${status()}
    <p class="caption">${t("canceled")}</p>
    ${button("save", t("newCopy"), "link", "save")}`,
  }));
}
export function verified(protectedCopy, lang = "en") {
  return screen({ copy: "verified" }, lang, (t) => ({
    title: t("verified"),
    body: html`<p>${t("exact")}</p>
      <p>${t("nextTime")}</p>
      ${protectedCopy ? html`<p>${t("separate")}</p>` : warning(t("readable"))}
      <p class="caption">${t("leave")}</p>`,
  }));
}
export function reminder(lang = "en") {
  const t = FileWords.text(lang);
  return html`<div class="frame line" lang="${FileWords.language(lang)}"><span>${t("pending")}</span>
    ${button("checkCopy", t("check"), "link", "tick")}</div>`;
}
export function publicPrint(lang = "en") {
  return html`<p lang="${FileWords.language(lang)}">${FileWords.text(lang)("fallback")}</p>`;
}

export function takePassword(group) {
  const read = (name) => {
    const field = group.querySelector(`#${name}`);
    if (!field) return "";
    const value = field.value;
    field.value = "";
    return value;
  };
  return [read("copyPass"), read("copyAgain")];
}

// The active sheet and the last exact download are independent. A canceled
// operation cannot publish a result. An edit invalidates the receipt even
// when the user subsequently changes the same field back to its old value.
export class Session {
  #active = null;
  #pending = null;
  get busy() {
    return this.#active !== null;
  }
  cancel() {
    this.#active = null;
  }
  clear() {
    this.cancel();
    this.#pending = null;
  }
  pending(book) {
    return !!book && this.#pending?.book === book;
  }
  protectedCopy(book) {
    if (!this.pending(book)) throw failure("stale");
    return this.#pending.protected;
  }
  async run(work) {
    if (this.busy) return null;
    const job = {};
    this.#active = job;
    try {
      const result = await work();
      return job === this.#active ? result : null;
    } catch (error) {
      if (job === this.#active) throw error;
      return null;
    } finally {
      if (job === this.#active) this.#active = null;
    }
  }
  request(book, step, write) {
    const entry = prepared.get(step);
    if (this.busy || !book || entry?.book !== book || entry.copy !== step?.copy)
      throw failure("chooseAgain");
    const protectedCopy = step.copy === "ready";
    const bytes = protectedCopy ? entry.bytes : Locked.plain(seal(book));
    if (!(bytes instanceof Uint8Array) || !bytes.byteLength || bytes.byteLength > Locked.LIMIT)
      throw failure("prepareAgain");
    write(
      `Homer-${book.demo ? "example-" : ""}${protectedCopy ? "protected" : "plain"}.json`,
      bytes.slice(),
      "application/json",
    );
    prepared.delete(step);
    this.#pending = { book, bytes, protected: protectedCopy };
    return check(protectedCopy, step.fileLang);
  }
  async verify(book, file, lang = "en") {
    const pending = this.#pending;
    if (this.busy) return null;
    if (!this.pending(book) || file?.size !== pending.bytes.byteLength) throw failure("mismatch");
    return this.run(async () => {
      let bytes;
      try {
        bytes = new Uint8Array(await file.arrayBuffer());
      } catch {
        throw failure("notRead");
      }
      if (
        pending !== this.#pending ||
        bytes.length !== pending.bytes.length ||
        !bytes.every((byte, i) => byte === pending.bytes[i])
      )
        throw failure("mismatch");
      return verified(pending.protected, lang);
    });
  }
}
