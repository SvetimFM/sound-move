import * as E from "./engine.mjs";
import * as R from "./records.mjs";
import * as Apart from "./separate.mjs";
import * as U from "./ui.mjs";

const { html, button, go, section, warning } = U;

export function placement(b, id) {
  const entry = E.home(b).settled.find((row) => row.item.id === id);
  if (entry?.item.type !== "item")
    throw new Error("Choose a loose piece received or brought home.");
  const { item, latest, room } = entry;
  const basis = JSON.stringify(entry);
  return {
    title: "Where does it live?",
    observationBook: b,
    label: "Save new room",
    body: html`<h3>${item.label}</h3><p>${E.tag(item)} · Started in ${item.room}</p>
     ${U.input("room", "Room in your new home", room, { required: true, max: 80 })}
     ${U.date("careOn", "Home care reminder", latest?.careOn)}
     <p class="caption">Leave the date blank for no reminder. Keep the item name and new room private. Calendar exports use a generic title.</p>
     ${latest ? html`<p class="caption">Earlier rooms and care dates stay in your private copy until you remove the history.</p>` : null}`,
    apply(n, data) {
      if (JSON.stringify(E.home(n).settled.find((row) => row.item.id === id)) !== basis)
        throw new Error("The home record changed. Check this line again.");
      const room = String(data.get("room") ?? "").trim();
      const careOn = String(data.get("careOn") ?? "").trim() || null;
      if (latest && room === latest.room && careOn === latest.careOn)
        throw new Error("Nothing has changed. Choose another room or care date, or cancel.");
      R.use(n).placements.push(E.make({ itemId: id, room, careOn }));
      return {
        page: "items",
        anchor: `home-${id}`,
        message: "Home record updated. Your original manifest stays intact.",
      };
    },
  };
}
export function erase(b, id) {
  const item = E.byId(b.items, id);
  const previous = b.worksheets?.placements.filter((p) => p.itemId === id);
  if (!previous?.length) throw new Error("No recorded room history for this piece.");
  return {
    title: "Remove room history?",
    label: "Remove home details",
    danger: true,
    body: html`<p>${E.tag(item)} · ${item.label}</p><p>This removes every new room and care date for this piece. Its move and delivery records stay.</p>
    ${warning("Earlier downloads, printouts and calendar entries are separate copies.")}`,
    apply(n) {
      n.worksheets.placements = n.worksheets.placements.filter((r) => r.itemId !== id);
      return { message: "Home details removed from this file." };
    },
  };
}
export function care(b) {
  const { care } = E.home(b);
  if (!care.length) return null;
  return html`<section><h2>Home care</h2>
   ${care.map(
     ({ item, latest }) => html`<div class="reserve"><small>${E.dayName(latest.careOn)}</small>
       ${button("placement", html`${item.label} · ${latest.room}`, "link", "edit", item.id)}</div>`,
   )}
   <p class="caption">Change the day or clear the date after you finish. Export a calendar for generic reminders.</p>${button("calendar", "Export calendar", "link", "save")}</section>`;
}
function line({ item, line, latest, history }, canCheck) {
  const older = history.slice(0, -1);
  return html`<li class="piece home-line" id="home-${item.id}" tabindex="-1">
   <div class="piece-text"><small>${E.tag(item)} · ${line.personal ? Apart.labels.here : E.observation(line.delivery)}</small><strong>${item.label}</strong>
   ${
     latest
       ? html`<small>From ${item.room}${latest.careOn ? ` · Care ${E.dayName(latest.careOn)}` : null}</small>`
       : html`<small>Original room label</small>`
   }
   ${older.length ? html`<details><summary>Earlier rooms (${older.length})</summary>${older.reverse().map((p) => html`<p>${p.room} · ${E.instant(p.occurredAt)}${p.careOn ? ` · Care ${E.dayName(p.careOn)}` : null}</p>`)}</details>` : null}</div>
   <div class="actions tight">
    ${canCheck ? (line.reviewSeparate ? button("separate", `Review ${E.tag(item)}`, "link", null, item.id, "items") : button("unpack", `Review ${E.tag(item)}`, "link", null, item.id)) : null}
    ${item.type === "item" ? button("placement", latest ? "Update home details" : "Set room & care", "link", "edit", item.id) : null}
    ${latest ? U.iconBtn("erasePlacement", `Remove room history for ${E.tag(item)}`, "bin", item.id) : null}
   </div></li>`;
}
const batch = { pending: 8, confirmed: 18 };
function amount(n, singular, plural = `${singular}s`) {
  return `${n} ${n === 1 ? singular : plural}`;
}
function breakdown(boxes, items) {
  return [boxes ? amount(boxes, "box", "boxes") : "", items ? amount(items, "piece") : ""]
    .filter(Boolean)
    .join(" · ");
}
function previousAndNext(key, total, offset) {
  const limit = batch[key];
  if (total <= limit) return null;
  const label = key === "pending" ? "checks" : "arrivals";
  return html`<div class="actions tight home-pages">
   ${offset > 0 ? button("homePage", `Previous ${label}`, "link", null, key, "-1") : null}
   <span class="caption">${offset + 1}–${Math.min(offset + limit, total)} of ${total}</span>
   ${offset + limit < total ? button("homePage", `Next ${label}`, "link", null, key, "1") : null}
 </div>`;
}
function checking({ item, line, unchecked }) {
  const action = line.issue
    ? "Review report"
    : line.quantity > 1
      ? "Count pieces"
      : "Check delivery";
  const prior = line.separateConflict
    ? Apart.conflict
    : line.withheld
      ? Apart.kept
      : line.delivery
        ? E.observation(line.delivery)
        : amount(unchecked, "piece unchecked", "pieces unchecked");
  return html`<li class="piece home-line" tabindex="-1" id="unpack-${item.id}">
   <div class="piece-text">
    <small>${E.tag(item)} · ${item.room}${item.fragile ? " · Fragile" : null}</small>
    <strong>${item.label}${line.quantity > 1 ? ` × ${line.quantity}` : null}</strong>
    <small>${prior}</small>
    ${line.partial ? html`<small class="concern">Confirm the whole group before assigning a room.</small>` : null}
   </div>
   ${line.reviewSeparate ? button("separate", `Review ${E.tag(item)}`, "link", null, item.id, "items") : button("unpack", `${action} · ${E.tag(item)}`, "link", null, item.id)}
 </li>`;
}
function rooms(view, offset) {
  const shown = [];
  let total = 0;
  for (const group of view.groups) {
    const start = Math.max(0, offset - total);
    const end = Math.min(group.items.length, offset + batch.confirmed - total);
    if (start < end) {
      const entries = group.items.slice(start, end);
      shown.push(html`<div class="room"><h4>${group.room}</h4>
     <ul class="rows">${entries.map((row) => line(row, view.canCheck))}</ul></div>`);
    }
    total += group.items.length;
  }
  return html`${shown}${previousAndNext("confirmed", total, offset)}`;
}
// This projection contains confirmed room records only. Search results
// for unsettled belongings are rendered separately, without placement.
export function results(b, text = "") {
  const view = E.home(b, text);
  return html`<p role="status" class="caption">${view.found ? `${breakdown(view.boxes, view.pieces)} ${view.personal ? "confirmed at home" : "received"}` : "No matching received pieces"}</p>${rooms(view, 0)}`;
}
function display(view, offset = { pending: 0, confirmed: 0 }) {
  const waiting = view.canCheck ? view.pending.length : 0;
  const status =
    view.message ??
    (!view.found && !waiting
      ? "No matches. Check the label, room or tag, or clear this search."
      : [
          waiting ? amount(waiting, "line to review", "lines to review") : null,
          view.found
            ? `${breakdown(view.boxes, view.pieces)} ${view.personal ? "confirmed at home" : "received"}`
            : null,
        ]
          .filter(Boolean)
          .join(" · "));
  const summary = [];
  for (const [title, counts] of [
    ["Unchecked", view.remaining],
    ["Missing", view.absent],
    [Apart.kept, view.keptAside],
  ]) {
    const what = breakdown(counts.box, counts.item);
    if (what) summary.push(`${title} · ${what}`);
  }
  return html`<p role="status" class="caption">${status}</p>
 ${
   waiting
     ? html`<div class="unpack-section">
  <h3 tabindex="-1" id="home-pending">Still checking</h3>
  ${summary.map((text) => html`<p class="caption">${text}</p>`)}
  <ul class="rows">${view.pending.slice(offset.pending, offset.pending + batch.pending).map(checking)}</ul>
  ${previousAndNext("pending", waiting, offset.pending)}
 </div>`
     : null
 }
 ${
   view.found
     ? html`<div class="unpack-section">
  <h3 tabindex="-1" id="home-confirmed">In your rooms</h3>
  ${view.pieces ? html`<p class="caption">Changing a room keeps the original label.</p>` : null}
  ${rooms(view, offset.confirmed)}
 </div>`
     : null
 }`;
}

export function panel(b) {
  const h = E.home(b);
  if (!h.settled.length && !h.hidden.length && !h.partial && !h.canCheck) return null;
  return html`<section id="home-list">
    ${section("Find what arrived", h.canCheck ? button("homeTruck", "Review delivery", "link", "arrow") : go("truck", "Review truck list"))}
    ${h.separateConflicts ? warning("A pickup record disagrees with delivery. Check the line before relying on those counts.") : null}
    ${!h.canCheck && h.partial ? warning(`${h.partial} received in incomplete groups. Review delivery at the truck.`) : null}
    ${
      h.total
        ? html`<div class="home-lookup">
     <label class="field"><span id="home-prompt">Search names, rooms or tags</span>
     <input type="search" id="home-search" autocomplete="off" spellcheck="false" maxlength="120" placeholder="Lamp, kitchen, Box 02" aria-controls="home-results"></label>
     ${button("homeClear", "Clear", "link")}
     </div>
     ${h.hasStickers ? html`<label class="check"><input type="checkbox" id="home-sticker"><span>Find an exact mover sticker</span></label>` : null}
     ${h.canCheck && (h.kept || h.separateConflicts) ? html`<label class="check"><input type="checkbox" id="home-offload" aria-controls="home-results"><span>Off the load or pickup conflict</span></label>` : null}
     <div id="home-results">${display(h)}</div>`
        : html`<p>Start with the moving list, then check each item as it arrives.</p>`
    }
    ${
      h.hidden.length
        ? html`<details><summary>Earlier records for unconfirmed pieces</summary>
       <p>These are hidden from room search and care reminders until you confirm they are home.</p>
       ${h.hidden.map(
         (item) => html`<div class="line"><span>${E.tag(item)} · ${item.label}</span>
       ${button("erasePlacement", "Remove home details", "link", "bin", item.id)}</div>`,
       )}
    </details>`
        : null
    }
   </section>`;
}

// After saving, prefer the exact result and keep every compatible filter.
// Never reinterpret a sticker as a household number. An unknown target
// leaves the whole lookup alone.
function follow(search, anchor, text, sticker, offLoad) {
  const look = (query, code, kept) => ({
    text: query,
    sticker: code,
    offLoad: kept,
    view: search(query, code, kept),
  });
  const original = look(text, sticker, offLoad);
  if (!/^(?:home|unpack)-[a-f0-9-]{36}$/u.test(anchor ?? "")) return original;
  const visible = ({ view }) =>
    view.pending.some((r) => anchor === `unpack-${r.item.id}`) ||
    view.groups.some((g) => g.items.some((r) => anchor === `home-${r.item.id}`));
  if (visible(original)) return original;
  if (offLoad) {
    const withLoad = look(text, sticker, false);
    if (visible(withLoad)) return withLoad;
  }
  if (!text && !sticker) return original;
  const clearText = look("", false, offLoad);
  if (visible(clearText)) return clearText;
  if (offLoad) {
    const all = look("", false, false);
    if (visible(all)) return all;
  }
  return original;
}

export class Session {
  #field;
  #result;
  #mode;
  #offLoad;
  #prompt;
  #search;
  #offset = { pending: 0, confirmed: 0 };

  forget() {
    this.#field =
      this.#result =
      this.#mode =
      this.#offLoad =
      this.#prompt =
      this.#search =
        undefined;
    this.#offset = { pending: 0, confirmed: 0 };
  }
  mount(root, book, tab, anchor) {
    if (anchor === "home-search") this.forget();
    const text = this.#field?.value ?? "";
    const sticker = !!this.#mode?.checked;
    const kept = !!this.#offLoad?.checked;
    const offset = this.#offset;
    this.forget();
    if (!book || tab !== "items") return;
    const field = root.querySelector("#home-search");
    if (!field) return;
    this.#field = field;
    this.#mode = root.querySelector("#home-sticker");
    this.#offLoad = root.querySelector("#home-offload");
    if (this.#offLoad) this.#offLoad.checked = kept;
    this.#result = root.querySelector("#home-results");
    this.#prompt = root.querySelector("#home-prompt");
    this.#search = E.homeIndex(book);
    this.#offset = offset;
    // A removed last sticker cannot turn a sticker query into a
    // household tag search with the same spelling.
    if (!sticker || this.#mode) field.value = text;
    if (this.#mode) this.#mode.checked = sticker;
    if (text || sticker || kept || offset.pending || offset.confirmed || anchor) this.#draw(anchor);
  }
  #draw(anchor = null) {
    if (!this.#field) return;
    const { text, sticker, offLoad, view } = follow(
      this.#search,
      anchor,
      this.#field.value,
      !!this.#mode?.checked,
      !!this.#offLoad?.checked,
    );
    if (this.#field.value !== text) this.#field.value = text;
    if (this.#mode) this.#mode.checked = sticker;
    if (this.#offLoad) this.#offLoad.checked = offLoad;
    this.#prompt.textContent = sticker
      ? "Mover sticker with leading zeros"
      : "Search names, rooms or tags";
    this.#field.placeholder = sticker ? "B-003" : "Lamp, kitchen, Box 02";
    for (const [key, rows] of [
      ["pending", view.pending],
      ["confirmed", view.groups.flatMap((g) => g.items)],
    ]) {
      const prefix = key === "pending" ? "unpack-" : "home-";
      const focus = anchor?.startsWith(prefix)
        ? rows.findIndex((r) => prefix + r.item.id === anchor)
        : -1;
      const max = Math.max(0, rows.length - 1);
      this.#offset[key] =
        Math.floor(
          Math.min(max, Math.max(0, focus >= 0 ? focus : this.#offset[key])) / batch[key],
        ) * batch[key];
    }
    U.mount(this.#result, display(view, this.#offset));
  }
  filter(el) {
    if (!this.#field || (el !== this.#field && el !== this.#mode && el !== this.#offLoad)) return;
    this.#offset = { pending: 0, confirmed: 0 };
    if (el === this.#mode) this.#field.value = "";
    this.#draw();
    if (el === this.#mode) this.#field.focus();
  }
  clear(focus = true) {
    if (!this.#field) return;
    if (this.#mode) this.#mode.checked = false;
    if (this.#offLoad) this.#offLoad.checked = false;
    this.#field.value = "";
    this.filter(this.#field);
    if (focus) this.#field.focus();
  }
  page(key, direction) {
    if (!this.#field || !Object.hasOwn(batch, key) || !["1", "-1"].includes(direction)) return;
    this.#offset[key] += Number(direction) * batch[key];
    this.#draw();
    const heading = this.#result.querySelector(`#home-${key}`);
    heading?.focus({ preventScroll: true });
    heading?.scrollIntoView({ block: "start" });
  }
}

export function moveHistory(b) {
  const open = E.issues(b).filter((i) => i.state !== "resolved");
  return html`<section><h2>Move records</h2>
   <p>${open.length ? `${open.length} issue${open.length === 1 ? "" : "s"} still open.` : "You can revisit the original list, delivery status or receipts."}</p>
   <div class="actions">${go("issues", "Review issues")}${go("money", "See ledger")}${button("stage", b.stage === "closed" ? "Reopen move" : "Review move stage", "link", "edit")}</div></section>`;
}
