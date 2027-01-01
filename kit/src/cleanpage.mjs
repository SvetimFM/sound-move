import * as Clean from "./cleanout.mjs";
import * as CleanView from "./cleanview.mjs";
import * as Markup from "./markup.mjs";

const app = document.getElementById("cleanout");
const print = document.getElementById("clean-paper");
const lang = document.documentElement.lang === "es" ? "es" : "en";
let state = Clean.start(lang);
let observedDay = "";
function render(next, focus = true) {
  observedDay = Clean.seattleDay();
  const body = CleanView.page(next, observedDay);
  document.documentElement.lang = next.lang;
  document.title = `${Clean.text("title", next.lang)} · ${Clean.text("place", next.lang)}`;
  Markup.mount(app, body);
  if (focus) {
    const target = next.show ? app.querySelector(".co-reviewtop h3") : app.querySelector("h1");
    target?.setAttribute("tabindex", "-1");
    target?.focus({ preventScroll: true });
    window.scrollTo(0, 0);
  }
}
function sheet() {
  Markup.mount(print, CleanView.paper(state));
}
app.addEventListener("click", (event) => {
  const trigger = event.target.closest("button[data-act=clean]");
  if (!trigger) return;
  const { id, extra } = trigger.dataset;
  if (id === "print" && state.show) {
    sheet();
    try {
      window.print();
    } finally {
      print.replaceChildren();
    }
    return;
  }
  state = CleanView.operate(app, state, id, extra, trigger, render);
});
for (const key of ["input", "change"]) {
  app.addEventListener(key, (event) => {
    state = CleanView.calendar(app, state, event.target);
  });
}
window.addEventListener("beforeprint", sheet);
window.addEventListener("afterprint", () => print.replaceChildren());
window.addEventListener("pagehide", () => {
  state = Clean.start(state.lang);
  print.replaceChildren();
  render(state, false);
});
function refresh() {
  const day = Clean.seattleDay();
  if (!document.hidden && day !== observedDay) {
    observedDay = day;
    CleanView.refreshDay(app, state, day);
  }
}
document.addEventListener("visibilitychange", refresh);
window.addEventListener("pageshow", refresh);
window.addEventListener("focus", refresh);
window.setInterval(refresh, 60_000);
render(state, false);
