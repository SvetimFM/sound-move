import * as PhotoScene from "./photoscene.mjs";
import * as PhotoTally from "./phototally.mjs";
import * as PickWords from "./pickwords.mjs";
import * as U from "./ui.mjs";

const { html, icon } = U;
function button(id, label, kind = "link", symbol = null) {
  return html`<button type="button" class="${kind}" data-photo="${id}">${icon(symbol)}${label}</button>`;
}
function room(d, t) {
  return html`<p class="tally-room">${t.room} · <strong><bdi>${d.room.trim()}</bdi></strong></p>`;
}
export function shell(t) {
  return html`<div class="sheet-top">
    <h2 id="tally-title" tabindex="-1">${t.title}</h2>
    <button type="button" class="plain square" data-photo="help" aria-label="${t.help}" title="${t.help}">${icon("phone")}</button>
    <button type="button" class="plain square" data-photo="close" aria-label="${t.close}" title="${t.close}">${icon("close")}</button>
  </div>
  <div class="sheet-body" tabindex="0">
    <div id="tally-start" class="tally-step"></div>
    <div id="tally-edit" class="tally-step" hidden></div>
    <div id="tally-review" class="tally-step" hidden></div>
    <p id="tally-error" class="error" role="alert" tabindex="-1" hidden></p>
  </div>`;
}
export function introduction(d, t, available) {
  return html`${room(d, t)}
  <p>${t.manual}</p>
  <p class="caption">${t.privacy}</p>
  ${
    available
      ? html`<p class="caption">${t.formats}</p>
     <input type="file" id="tally-file" accept="image/jpeg,image/png,.jpg,.jpeg,.png" aria-label="${t.choose}" hidden>
     ${button("choose", t.choose, "solid", "open")}`
      : html`<p class="warning">${t.unsupported}</p>`
  }
  <div role="status" id="tally-progress"></div>
  <div class="tally-sample">${PhotoScene.picture(t.illustration)}
    <div><strong>${t.example}</strong><p>${t.exercise}</p></div>
  </div>
  <div class="actions">${button("practice", t.practice, "outline", "arrow")}${button("exit", t.exit)}</div>`;
}
function options(d, practice, t) {
  const item = (id) => html`<option value="${id}">${PickWords.name(id, d.lang)}</option>`;
  if (practice) return PhotoTally.practiceNames.map(item);
  const common = PickWords.options(d.kind);
  const other = Object.keys(PickWords.names)
    .filter((id) => !common.includes(id))
    .sort((a, b) => PickWords.name(a, d.lang).localeCompare(PickWords.name(b, d.lang), d.lang));
  return html`<optgroup label="${t.options}">${common.map(item)}</optgroup>
  <optgroup label="${t.more}">${other.map(item)}</optgroup>`;
}
export function editor(d, t, practice) {
  return html`${practice ? html`<p class="tally-room">${t.example}</p>` : room(d, t)}
  <p id="tally-instruction" class="caption">${t.instruction}</p>
  <div class="tally-tools">
    <label class="field" for="tally-choice"><span>${t.item}</span>
      <select id="tally-choice" aria-describedby="tally-instruction">${options(d, practice, t)}</select>
    </label>
    ${button("add", t.add, "outline", "plus")}
  </div>
  <div id="tally-board">
    ${practice ? PhotoScene.picture(t.illustration) : html`<canvas role="img" aria-label="${t.pictureAlt}"></canvas>`}
    <svg id="tally-pins" aria-hidden="true" focusable="false"></svg>
  </div>
  <div class="tally-count">
    <p id="tally-total" role="status" aria-atomic="true"></p>
    ${button("undo", t.undo, "link", "back")}
  </div>
  <div class="actions">
    ${button("review", t.check, "solid", "arrow")}
    ${button("restart", t.chooseOther)}
  </div>
  <details id="tally-items">
    <summary>${t.count}</summary>
    <ol id="tally-list" role="list"></ol>
  </details>`;
}
export function itemList(marks, d, t) {
  return html`${marks.map(({ number, id, point }) => {
    const name = PickWords.name(id, d.lang);
    return html`<li value="${number}" role="listitem">
      <div><strong>${number} · ${name}</strong><small>${point ? t.marked : t.noPoint}</small></div>
      <button type="button" class="link" data-photo="remove" data-number="${number}" aria-label="${t.remove} ${number} · ${name}">${t.remove}</button>
    </li>`;
  })}`;
}

export function pins(marks, width, height, left = 0, top = 0) {
  const edge = (n, bound) => Math.max(14, Math.min(bound - 14, n * bound));
  if (width < 28 || height < 28) return html``;
  return html`${marks
    .filter((m) => m.point)
    .map(({ number, point }) => {
      const x = left + edge(point.x, width),
        y = top + edge(point.y, height);
      return html`<g>
      <circle cx="${x}" cy="${y}" r="12.5" fill="#103d35" stroke="#fffbea" stroke-width="2.5"></circle>
      <text x="${x}" y="${y + 4}" text-anchor="middle" fill="#ffffff" font-family="Arial,sans-serif" font-weight="700" font-size="${number >= 100 ? 10 : 13}">${number}</text>
    </g>`;
    })}`;
}

function goal(rows) {
  const counts = Object.fromEntries(rows.map((r) => [r.id, r.plus]));
  return counts.chair === 2 && counts.table === 1 && counts.carton === 1;
}
export function review(d, t, tally) {
  const rows = tally.checked;
  const practice = tally.practice;
  return html`${practice ? html`<p class="tally-room">${t.example}</p>` : room(d, t)}
    <h3 tabindex="-1" id="tally-heading">${practice ? (goal(rows) ? t.correct : t.again) : t.compare}</h3>
    <p>${practice ? t.goal : t.warning}</p>
    <ul class="tally-results" role="list">
      ${rows.map(
        (row) => html`<li>
         <strong lang="${row.label === PickWords.name(row.id, "es") ? "es" : "en"}">${row.label}</strong>
         ${row.note ? html`<span> · <bdi>${row.note}</bdi></span>` : null}
         <dl>
           ${practice ? null : html`<div><dt>${t.previous}</dt><dd>${row.before}</dd></div>`}
           <div><dt>${t.plus}</dt><dd>${practice ? "" : "+"}${row.plus}</dd></div>
           ${practice ? null : html`<div><dt>${t.after}</dt><dd><strong>${row.after}</strong></dd></div>`}
         </dl>
       </li>`,
      )}
    </ul>
    ${!practice && rows.some((r) => r.id === "carton") ? html`<p class="caption">${t.box}</p>` : null}
    ${practice ? null : html`<p>${t.target}</p>`}
    <div class="actions">
      ${practice ? button("restart", t.chooseOther, "solid") : button("confirm", t.use, "solid", "check")}
      ${button("back", t.back, "link", "back")}
    </div>
    ${button("exit", t.exit)}`;
}
