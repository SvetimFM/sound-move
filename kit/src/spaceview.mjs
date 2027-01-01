import * as E from "./engine.mjs";
import * as K from "./equipment.mjs";
import * as Space from "./space.mjs";
import * as TagSearch from "./tagsearch.mjs";
import * as U from "./ui.mjs";

const { html, button } = U;
const size = 12;
const quantity = (n, unit) => `${n.toLocaleString("en-US")} ${unit}${n === 1 ? "" : "s"}`;
const amount = (s) =>
  s.groups === 0 ? "No pieces" : s.gaps ? "Check sizes" : K.range(s.low, s.high, "ft³");
const caption = (s) =>
  `${quantity(s.count, "piece")} · ${quantity(s.groups, "line")} · ${quantity(s.rooms, "room")} listed`;
const description = (r) => `${E.tag(r)} · ${r.room}`;
const group = (r) => `${r.quantity} × ${r.label}`;
const volume = (r) => K.range(r.lowCuFt, r.highCuFt, "ft³");
const homeOptions = {
  "": "Skip for now",
  ...Object.fromEntries(Space.homes.map((label, i) => [`b${i}`, label])),
};
const planOptions = {
  "": "Choose a plan",
  ...Object.fromEntries(Space.destinations.map((k) => [k, E.DISPOSITION[k]])),
};
export function launch(book) {
  if (!Space.available(book)) return null;
  return html`<button id="space-link" type="button" class="link" data-act="spaceStart">${U.icon("items")}Try a smaller load</button>`;
}
export function headline(fit) {
  if (!fit) return "";
  if (fit.over) {
    const [low, high] = fit.over;
    return low === 0
      ? `At capacity or up to ${K.range(high, high, "ft³")} over`
      : `Over by ${K.range(low, high, "ft³")}`;
  }
  return fit.category === "comfortable" ? "Within this estimate" : "Space may be tight";
}
function glance(trial, s) {
  const { before, after, back, out, capacity, fit, planned, boxes } = s;
  const options = trial.reviewing
    ? null
    : U.select(
        "spaceHome",
        "Compare with a home size (optional)",
        trial.rooms === null ? "" : `b${trial.rooms}`,
        homeOptions,
      );
  return html`<div class="space-glance">
   <p class="caption">${trial.count ? "Trial load" : "Current load"}</p>
   <strong>${amount(after)}</strong>
   <p>${after.groups ? caption(after) : "No load to estimate."}</p>
   ${after.rough ? html`<p class="caption">Rough volume for ${quantity(after.rough, "piece")}. Check sizes in Equipment &amp; help.</p>` : null}
   ${after.gaps ? html`<p class="space-caution">Review the group sizes in Belongings.</p>` : null}
   ${
     trial.count
       ? html`<dl>
     <dt>Before</dt><dd>${amount(before)}</dd>
     ${out.groups ? html`<dt>Left out · ${quantity(out.count, "piece")}</dt><dd>${amount(out)}</dd>` : null}
     ${back.groups ? html`<dt>Back in · ${quantity(back.count, "piece")}</dt><dd>${amount(back)}</dd>` : null}</dl>`
       : null
   }
   ${options}
   ${
     capacity
       ? html`<div class="space-band"><p>${Space.homes[trial.rooms]} · ${K.range(...capacity, "ft³")}</p>
      ${
        fit
          ? html`<strong>${headline(fit)}</strong>
      <p class="caption">${fit.percent === 0 ? "Under 1" : `About ${fit.percent}`}% of the home estimate using both midpoints.</p>`
          : null
      }
      <p class="caption">Low confidence. Based only on bedrooms. Measure entrances, turns and usable floor space.</p></div>`
       : null
   }
   ${planned > boxes ? html`<p class="space-caution">An earlier plan lists ${planned} boxes. You have ${boxes} on this moving list. The estimate only includes listed pieces.</p>` : null}
  </div>`;
}
function proposal(trial) {
  const proposed = trial.proposal;
  if (!proposed.length) return null;
  const range = amount(Space.total(proposed));
  return html`<div class="space-idea"><h3>One way to free ${range}</h3>
   <ul>${proposed.map(
     (r) => html`<li><strong>${group(r)}</strong> · ${volume(r)}
     <p class="caption">${description(r)}${r.hints.length ? ` · ${r.hints.join(" · ")}` : null}</p></li>`,
   )}</ul>
   <p class="caption">Sorted by space, with extra weight for garage or storage rooms, similar names, and guest or spare pieces. Only you know what matters.</p>
   ${button("spaceTry", `Try without ${quantity(proposed.length, "line")}`, "outline")}
   </div>`;
}
function intention(r, picked) {
  if (picked) return r.moving ? "Put back in trial" : "Undo return";
  return r.moving ? "Try without" : "Bring back";
}
function entry(trial, r) {
  const picked = trial.picked(r);
  const before = E.DISPOSITION[r.disposition];
  const label = description(r);
  const decision = trial.reviewing
    ? r.moving
      ? U.select(`spacePlan-${r.number}`, `Plan for ${E.tag(r)}`, trial.answer(r), planOptions)
      : html`<strong>Return to moving list</strong>`
    : r.blocked
      ? html`<p class="caption">${r.blocked}</p>`
      : button(
          "spaceToggle",
          html`${intention(r, picked)}<span class="sr"> · ${E.tag(r)} · ${group(r)}</span>`,
          picked ? "outline" : "link",
          null,
          String(r.number),
        );
  return html`<li class="space-line${picked && !trial.reviewing ? " space-pick" : ""}"><div>
  <p class="caption">${label} · ${before}</p><strong>${group(r)}</strong>
  <p>${volume(r)} · ${r.basis}${r.fragile ? " · Fragile" : null}</p>
  ${r.quantity > 1 ? html`<p class="caption">All ${r.quantity} together. Use separate lines for a partial change.</p>` : null}
  ${picked && !trial.reviewing ? html`<p><strong>${r.moving ? "Out in this trial" : "Back in this trial"}</strong></p>` : null}
  </div><div>${decision}</div></li>`;
}
function overview(screen, s) {
  const { trial, query, mode } = screen;
  return html`<p>Try leaving whole lines out or bringing them back. Your list stays the same until you review and update it. This home size only lasts here.</p>
   ${trial.count ? html`<div class="actions">${button("spaceClear", "Reset trial", "link")}</div>` : proposal(trial)}
   ${s.aside.groups ? html`<p>Already set aside · ${quantity(s.aside.count, "piece")} · ${amount(s.aside)}</p>` : null}
   <div class="space-lookup">
   <label class="field"><span>Find a name, room or tag</span>
   <input type="search" name="spaceFind" id="space-find" value="${query}" maxlength="120" autocomplete="off" spellcheck="false" autocorrect="off" enterkeyhint="search"></label>
   ${button("spaceSearch", "Find", "outline", "search")}</div>
   <div class="actions">
    ${query || mode !== "all" ? button("spaceAll", "Show all lines", "link") : null}
    ${mode !== "aside" && s.aside.groups ? button("spaceAside", "See set-aside lines", "link") : null}
    ${mode !== "chosen" && trial.count ? button("spaceChosen", "See trial changes", "link") : null}
   </div>`;
}
function briefing(book) {
  const old = book.offers.length || book.worksheets?.scopes?.length;
  return html`<p>${old ? "Your earlier estimates will keep their original counts. " : ""}Check prices, reservations and box counts again. This update only changes your plan. It arranges no pickup, sale or disposal.</p>`;
}
function question() {
  return html`<details><summary>What to ask the mover</summary>
  <p>My moving list has changed. Can you confirm the revised inventory, box count, services and total price in writing before I agree?</p>
  <p class="caption">Nothing has been sent.</p></details>`;
}
function todo(screen) {
  const { trial, page, more } = screen;
  if (!trial.reviewing)
    return trial.count
      ? button("spaceReview", `Review ${quantity(trial.count, "change")}`, "solid")
      : null;
  if (trial.ready && !more) return button("spaceSave", "Update list", "solid");
  if (!page.some((r) => !trial.answer(r)) && more)
    return button("spaceNext", "Next changes", "solid");
  return button("spaceNeeded", "Find next choice", "outline");
}
function status(trial, s) {
  const answer = trial.reviewing ? ` ${trial.unanswered} left to choose.` : "";
  return `${quantity(trial.count, "change")}. ${amount(s.after)}. ${headline(s.fit)}${answer}`;
}

export function panel(book, trial = new Space.Trial(book), options = {}) {
  if (!trial.current(book)) throw new Error("Reopen the space check in Belongings.");
  const { query = "", mode = "all", offset = 0, reviewOffset = 0, focus = null } = options;
  const filter = query.trim() ? TagSearch.query(query) : null;
  const rows = trial.reviewing
    ? trial.chosen
    : trial.lines.filter(
        (r) =>
          (mode === "all" || (mode === "aside" ? !r.moving : trial.picked(r))) &&
          (!filter ||
            TagSearch.matches(
              {
                number: r.number,
                type: r.type,
                room: TagSearch.fold(r.room),
                label: TagSearch.fold(r.label),
              },
              filter,
            )),
      );
  const start = Math.min(
    trial.reviewing ? reviewOffset : offset,
    Math.max(0, Math.floor((rows.length - 1) / size) * size),
  );
  const page = rows.slice(start, start + size);
  const end = start + page.length;
  const space = {
    trial,
    query,
    mode,
    offset: trial.reviewing ? offset : start,
    reviewOffset: trial.reviewing ? start : 0,
    page,
    more: end < rows.length,
    focus,
  };
  const s = trial.summary;
  const text = trial.reviewing
    ? "Changes"
    : mode === "aside"
      ? "Set aside"
      : mode === "chosen"
        ? "In this trial"
        : filter
          ? "Matches"
          : "All lines";
  const title = trial.reviewing ? "Review changes" : "Try a smaller load";
  const sub = trial.reviewing
    ? html`<p>Choose a plan for each line you left out. ${quantity(trial.unanswered, "choice")} left.</p>
    ${briefing(book)}`
    : overview(space, s);
  const count = rows.length ? `${start + 1}–${end} of ${rows.length}` : "No matches";
  return {
    title,
    space,
    temporary: true,
    update: status(trial, s),
    body: html`<div class="space-check">
       <span class="sr" role="status" aria-atomic="true" id="space-status"></span>
       ${glance(trial, s)}
       ${sub}
       <h3 tabindex="-1" id="space-results">${text} · ${count}</h3>
       ${rows.length ? html`<ul class="space-list">${page.map((r) => entry(trial, r))}</ul>` : html`<p>Try another tag or name. ${button("spaceAll", "Show every line", "link")}</p>`}
       <div class="actions">
       ${start ? button("spacePrev", "Previous lines", "outline") : null}
       ${space.more && !trial.reviewing ? button("spaceNext", "Next lines", "outline") : null}
       ${button("spaceTop", "Back to load", "link", "up")}
       </div>
       ${trial.reviewing ? question() : null}
    </div>`,
    spaceActions: html`${trial.reviewing ? button("spaceBack", "Back to trial", "plain") : button("close", trial.count ? "Cancel" : "Done", "plain")}
       ${todo(space)}`,
  };
}
export function saved(book, summary) {
  return {
    title: "Moving list updated",
    temporary: true,
    space: { receipt: true },
    body: html`<div class="space-check">
       <div class="space-glance"><p class="caption">Now on your list</p><strong>${amount(summary.after)}</strong>
       <p>${summary.after.groups ? caption(summary.after) : "No load to estimate."}</p></div>
       <p>Save a copy to keep your changes. To bring something back, open the trial again or edit its line in Belongings.</p>
       ${briefing(book)}
       ${question()}
     </div>`,
    spaceActions: button("close", "Done", "plain"),
  };
}
export function advance(book, screen, act, id = "", value = "") {
  const { trial, query, mode, page, offset, reviewOffset } = screen;
  if (!trial?.current(book)) return null;
  const options = { query, mode, offset, reviewOffset };
  const again = (opts) => panel(book, trial, { ...options, ...opts });
  const find = (number) => page.find((r) => String(r.number) === number);
  const reset = { query: "", mode: "all", offset: 0, focus: "#space-results" };
  switch (act) {
    case "spaceHome": {
      if (
        !Object.hasOwn(homeOptions, value) ||
        !trial.size(value === "" ? null : Number(value.slice(1)))
      )
        return null;
      return again({ focus: "#f-spaceHome" });
    }
    case "spacePlan": {
      const row = find(id);
      if (!row || !trial.choose(row, value)) return null;
      return again({ focus: `#f-spacePlan-${row.number}` });
    }
    case "spaceToggle": {
      const row = find(id);
      if (!row || !trial.toggle(row)) return null;
      if (mode === "chosen" && !trial.count) return again(reset);
      return again({
        focus:
          mode === "chosen"
            ? "#space-results"
            : `button[data-act="spaceToggle"][data-id="${row.number}"]`,
      });
    }
    case "spaceTry":
      return trial.tryProposal()
        ? again({ ...reset, mode: "chosen", focus: "#sheet-title" })
        : null;
    case "spaceClear":
      trial.clear();
      return again({ ...reset, focus: "#sheet-title" });
    case "spaceSearch":
      return again({ ...reset, query: value.trim().slice(0, 120) });
    case "spaceAll":
      return again(reset);
    case "spaceChosen":
      return again({ ...reset, mode: "chosen" });
    case "spaceAside":
      return again({ ...reset, mode: "aside" });
    case "spaceReview":
    case "spaceBack":
      return trial.review(act === "spaceReview") ? again({ reviewOffset: 0 }) : null;
    case "spaceNeeded": {
      const index = trial.chosen.findIndex((r) => !trial.answer(r));
      if (index < 0) return null;
      return again({
        reviewOffset: Math.floor(index / size) * size,
        focus: `#f-spacePlan-${trial.chosen[index].number}`,
      });
    }
    case "spaceNext":
    case "spacePrev": {
      const step = act === "spaceNext" ? size : -size;
      if (step > 0 && (!screen.more || (trial.reviewing && page.some((r) => !trial.answer(r)))))
        return null;
      const start = (trial.reviewing ? reviewOffset : offset) + step;
      if (start < 0) return null;
      return again({
        [trial.reviewing ? "reviewOffset" : "offset"]: start,
        focus: "#space-results",
      });
    }
    case "spaceTop":
      return again({ focus: "#sheet-title" });
    default:
      return null;
  }
}
export function focus(host, view) {
  const target = view.space.focus;
  const current = (target && host.querySelector(target)) || host.querySelector("#sheet-title");
  current.focus({ preventScroll: true });
  if (!target) return;
  if (target !== "#sheet-title") current.scrollIntoView({ block: "nearest" });
  host.querySelector("#space-status").textContent = view.update;
}

// A new render, even with the same tag number, owns different controls.
// The displayed choices must still be the answers reviewed on this page.
export class Controls {
  #hosts = new WeakMap();
  #issued = new WeakMap();
  release(host) {
    this.#hosts.delete(host);
  }
  attach(host, book, view) {
    this.release(host);
    if (!book || (view ? !view.space : !Space.available(book))) return;
    const sheet = view?.space;
    const stamp = {};
    const selects = [];
    const selector = sheet ? "button[data-act],select,input" : 'button[data-act="spaceStart"]';
    for (const el of host.querySelectorAll(selector)) {
      const { act, id, extra } = el.dataset;
      const { name } = el;
      const issued = { stamp, act, id, extra, name };
      this.#issued.set(el, issued);
      if (name === "spaceHome" || name?.startsWith("spacePlan-")) selects.push([el, el.value]);
    }
    this.#hosts.set(host, { book, view, stamp, selects });
  }
  guards(el, view) {
    return !!view?.space || this.#issued.has(el) || el.dataset.act?.startsWith("space");
  }
  issued(el) {
    return this.#issued.has(el);
  }
  current(host, book, view, el) {
    const owner = this.#hosts.get(host),
      saved = this.#issued.get(el);
    if (
      !owner ||
      !saved ||
      saved.stamp !== owner.stamp ||
      owner.book !== book ||
      owner.view !== view ||
      saved.act !== el.dataset.act ||
      saved.name !== el.name ||
      saved.id !== el.dataset.id ||
      saved.extra !== el.dataset.extra ||
      !host.contains(el)
    )
      return false;
    if (saved.act === "close" || saved.act === "contacts") return true;
    if (view?.space.trial && !view.space.trial.current(book)) return false;
    return owner.selects.every(
      ([field, value]) =>
        host.contains(field) &&
        field.name === this.#issued.get(field)?.name &&
        (el === field || field.value === value),
    );
  }
}
