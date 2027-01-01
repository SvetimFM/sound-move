import * as Aid from "./assistance.mjs";
import * as HelpMatch from "./helpmatch.mjs";
import * as Topics from "./helptopics.mjs";
import * as Housing from "./housing.mjs";
import * as HousingView from "./housingview.mjs";
import * as U from "./ui.mjs";

const { html, icon } = U;
const topicList = new Map(Topics.topics.map((x) => [x.key, x]));
const groups = [...new Set(Topics.topics.map((x) => x.group))];
const lang = (mode) => (mode === "es" ? "es" : "en");
const other = (mode) => (mode === "es" ? "en" : "es");
const word = (key, mode) => Topics.words[key][mode === "es" ? 1 : 0];

// Only these fixed destinations can leave the public search. Never build
// an action, an identifier or an argument from the field or button text.
export function route(key, language, concern = null, housing = null) {
  const l = lang(language);
  switch (key) {
    case "urgent":
      return ["contacts", l, Aid.topics.includes(concern) ? concern : ""];
    case "housing":
      return ["rentHelp", l, Housing.topics.some((topic) => topic.key === housing) ? housing : ""];
    case "weight":
      return ["weight", l, ""];
    case "claims":
      return ["claim", l, ""];
    case "company":
      return ["checkMover", l, ""];
    case "math":
      return ["checkMath", l, ""];
    case "rate":
      return ["rate", "", l];
    case "coverage":
      return ["loss", l, ""];
    case "mail":
      return ["mailOpen", "", l];
    case "utility":
      return ["utilities", "old", l];
    case "refund":
      return ["depositHome", l, ""];
    case "inspect":
      return ["walkHome", l, ""];
    case "overnight":
      return ["essentials", "", l];
    case "parking":
      return ["parking", "", l];
    case "packing":
      return ["packReview", l, ""];
    case "cleanout":
      return ["cleanStart", l, ""];
    case "trips":
      return ["drive", l, ""];
    default:
      return null;
  }
}

export function sheet(l) {
  const t = (k) => word(k, l);
  return html`<div class="sheet-top find-top">
   <h2 id="find-heading">${t("title")}</h2>
   <button type="button" class="link" data-find="language" lang="${other(l)}">${t("language")}</button>
   <button type="button" class="plain square" aria-label="${t("exit")}" data-find="exit">${icon("close")}</button>
 </div>
 <div class="sheet-body find-body">
 <div role="search" aria-label="${t("launch")}">
   <label for="find-words">${t("field")}</label>
   <div class="find-input">
    ${icon("search")}
    <input id="find-words" type="text" inputmode="search" enterkeyhint="search" autocomplete="off" autocorrect="off" autocapitalize="off" spellcheck="false" aria-describedby="find-hint find-status" aria-controls="find-list">
    <button type="button" class="link" data-find="clear" hidden>${t("clear")}</button>
   </div>
   <p id="find-hint" class="caption">${t("hint")} ${t("privacy")}</p>
 </div>
 <p id="find-status" aria-live="polite" role="status" aria-atomic="true"></p>
 <div id="find-list"></div>
 <div class="find-about">
   <button type="button" class="link" data-find="about">${icon("help")}${t("tools")}<span>· ${l === "es" ? "Archivos y privacidad" : "Files and privacy"}</span></button>
 </div>
 </div>`;
}
export function status(result, l) {
  switch (result.mode) {
    case "browse":
      return word("topics", l);
    case "limit":
      return word("limit", l);
    case "empty":
      return word("noMatch", l);
    default:
      return result.choices.length === 1
        ? word("one", l)
        : `${word("many", l)} · ${result.choices.length}`;
  }
}
function option(choice, l, context) {
  const x = topicList.get(choice.key);
  const [title, details] = x[l];
  const topic = x.key === "housing" && Housing.topics.find((item) => item.key === choice.housing);
  const uses = x.scope === "both" || x.scope === "web";
  const contextHint = context ? word(uses ? context : "separate", l) : null;
  const english = x.english && l === "es";
  const selected = choice.safety
    ? Aid.words.danger[l === "es" ? 1 : 0]
    : choice.concern && Aid.topics.includes(choice.concern)
      ? word(choice.concern, l)
      : null;
  return html`<button type="button" class="find-option" data-find="topic" data-guide="${x.key}">
   <span>
    <strong>${topic ? HousingView.title(topic.key, l) : (selected ?? title)}</strong>
    <span>${topic ? topic.summary[l === "es" ? 1 : 0] : details}</span>
    ${contextHint || english ? html`<small>${english ? word("onlyEnglish", l) : null}${english && contextHint ? " · " : null}${contextHint}</small>` : null}
   </span>${icon("arrow")}
 </button>`;
}
export function results(result, l, context = null) {
  const options = result.choices;
  const render = (choice) => option(choice, l, context);
  const extra = !options.some((x) => x.key === "urgent");
  return html`${
    result.mode === "browse"
      ? groups.map(
          (name) =>
            html`<section><h3>${word(name, l)}</h3>${options.filter((x) => topicList.get(x.key).group === name).map(render)}</section>`,
        )
      : options.length
        ? options.map(render)
        : html`<p>${word("shorter", l)}</p>`
  }
 ${result.mode !== "browse" ? html`<button type="button" class="link" data-find="browse">${word("browse", l)}</button>` : null}
 ${extra ? html`<div class="find-now"><h3>${word("now", l)}</h3>${render({ key: "urgent" })}</div>` : null}`;
}
// The transient query lives in a single input, outside every form.
// Capture concrete buttons at render time. Detached results, stale
// language controls and edits underneath a covered sheet have no route.
export function controller(dialog, { available, activate, disabled }) {
  let view = null;
  const commands = new Map();
  const field = () => dialog.querySelector("#find-words");
  const scroll = () => dialog.querySelector(".find-body");
  function reset(restore = false) {
    const old = view;
    commands.clear();
    view = null;
    const input = field();
    if (input) input.value = "";
    U.clearDialog(dialog);
    if (restore && old && available(old.launcher)) old.launcher.focus({ preventScroll: true });
  }
  function valid() {
    if (!view || !dialog.open) return false;
    if (!available(view.launcher)) {
      reset();
      return false;
    }
    return true;
  }
  function focus(el) {
    if (!el) return;
    el.focus({ preventScroll: true });
    el.scrollIntoView({ block: "nearest" });
  }
  function paint(result) {
    view.mode = result.mode;
    commands.clear();
    U.mount(dialog.querySelector("#find-list"), results(result, view.lang, view.context));
    // The only live content is a topic count or the fallback message.
    dialog.querySelector("#find-status").textContent = status(result, view.lang);
    dialog.querySelector('[data-find="clear"]').hidden = !field().value.length;
    const choices = new Map(result.choices.map((c) => [c.key, c]));
    if (!choices.has("urgent")) choices.set("urgent", { key: "urgent" });
    for (const control of dialog.querySelectorAll("button[data-find]")) {
      const kind = control.dataset.find;
      if (kind === "topic") {
        const item = choices.get(control.dataset.guide);
        if (item) commands.set(control, { kind, item });
      } else if (["language", "exit", "about", "clear", "browse"].includes(kind))
        commands.set(control, { kind });
    }
  }
  function draw(text = "", limited = false) {
    const old = field();
    if (old) old.value = "";
    dialog.lang = view.lang;
    U.mountDialog(dialog, sheet(view.lang), "find-heading");
    field().value = text;
    paint(limited ? { mode: "limit", choices: [] } : HelpMatch.find(text));
    if (!dialog.open) dialog.showModal();
    scroll().scrollTop = 0;
    focus(field());
  }
  function refresh() {
    const result = HelpMatch.find(field().value);
    if (result.mode === "limit") field().value = "";
    paint(result);
  }
  function launch(route) {
    if (!route || !valid()) return;
    const opener = view.launcher;
    reset(true);
    if (available(opener)) activate(route, opener);
  }
  dialog.addEventListener("input", (event) => {
    if (!valid() || event.target !== field()) return;
    refresh();
    // Typing must not move focus into the changing result list.
    field().scrollIntoView({ block: "nearest" });
  });
  dialog.addEventListener("keydown", (event) => {
    if (event.key !== "Enter" || event.isComposing || event.keyCode === 229 || !valid()) return;
    if (event.repeat) {
      event.preventDefault();
      return;
    }
    if (event.target !== field()) return;
    event.preventDefault();
    event.stopPropagation();
    if (view.mode !== "limit") refresh();
    if (view.mode === "empty" || view.mode === "limit") {
      focus(dialog.querySelector('[data-find="browse"]'));
    } else {
      focus(dialog.querySelector('[data-find="topic"]'));
    }
  });
  dialog.addEventListener("cancel", (event) => {
    event.preventDefault();
    reset(true);
  });
  dialog.addEventListener("close", () => {
    if (!dialog.open && view) reset(true);
  });
  dialog.addEventListener("click", (event) => {
    const control = event.target.closest("button[data-find]");
    if (!control) return;
    event.preventDefault();
    event.stopPropagation();
    if (!valid() || !dialog.contains(control) || disabled(control)) return;
    const command = commands.get(control);
    if (!command || command.kind !== control.dataset.find) return;
    switch (command.kind) {
      case "language":
        view.lang = other(view.lang);
        draw(field().value, view.mode === "limit");
        break;
      case "clear":
      case "browse":
        field().value = "";
        refresh();
        scroll().scrollTop = 0;
        focus(field());
        break;
      case "exit":
        reset(true);
        break;
      case "about":
        launch(["help", view.lang, ""]);
        break;
      case "topic": {
        const { key, concern, housing } = command.item;
        if (control.dataset.guide !== key) return;
        launch(route(key, view.lang, concern, housing));
        break;
      }
    }
  });
  return {
    open(launcher, initial, context = null) {
      if (view || dialog.open || !available(launcher)) return;
      view = { launcher, lang: lang(initial), context };
      draw();
    },
    get active() {
      return view !== null;
    },
    reset() {
      if (view || dialog.open) reset();
    },
  };
}
