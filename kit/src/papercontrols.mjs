import * as PaperWindow from "./paperwindow.mjs";
import * as PhotoFile from "./photofile.mjs";
import * as U from "./ui.mjs";

// The only operation outside this disclosure is to focus the existing
// editor. No form values, list sessions or contacts enter the reader.
export function controller() {
  let session = null;
  function clear() {
    const old = session;
    session = null;
    old?.reset(false);
  }
  function attach(dialog, doc, available, offer = false) {
    clear();
    const panel = dialog.querySelector("#paper-reference");
    if (panel?.tagName !== "DETAILS") return;
    const outer = offer ? panel.closest("#check-paste") : null;
    const field = offer ? "#f-pasted" : "#f-lines";
    const editor = dialog.querySelector(field);
    if ((offer && outer?.tagName !== "DETAILS") || !editor) return;
    const surface = panel.querySelector("#paper-surface");
    const find = (id) => surface.querySelector(`#paper-${id}`);
    const control = (action) => surface.querySelector(`[data-reference="${action}"]`);
    const reader = new PhotoFile.Reader();
    const win = doc.defaultView;
    const decode = win?.createImageBitmap?.bind(win) ?? null;
    let lang = "en",
      message = "",
      source = null,
      picking = null,
      pending = null;
    let turns = 0,
      position = 0,
      whole = false,
      scale = 1;
    const owner = { reset };
    session = owner;
    const current = () =>
      session === owner &&
      panel.isConnected &&
      panel.open &&
      (!outer || outer.open) &&
      !panel.closest("[hidden], [inert]") &&
      editor.isConnected &&
      dialog.querySelector(field) === editor &&
      dialog.open &&
      dialog.querySelector("#paper-reference") === panel &&
      !doc.hidden &&
      available();

    function erase(canvas) {
      if (canvas) {
        canvas.width = 0;
        canvas.height = 0;
      }
    }
    function release() {
      pending = picking = null;
      reader.cancel();
      find("source").value = "";
      erase(find("view"));
      erase(source);
      source = null;
      position = turns = 0;
      scale = 1;
      whole = false;
    }
    function reset(redraw = true) {
      const changed = !!(source || picking || pending);
      release();
      // Also disconnect a chooser that could still return a file.
      if (redraw) {
        if (changed) message = "cleared";
        U.mount(surface, PaperWindow.content(lang, offer));
        refresh();
      }
    }
    function say(key) {
      message = key;
      const t = PaperWindow.words(lang, offer);
      find("status").textContent = key ? t[key] : "";
    }
    function refresh() {
      const t = PaperWindow.words(lang, offer);
      control("choose").textContent = source ? t.replace : t.choose;
      control("choose").hidden = !!pending;
      control("stop").hidden = !pending;
      control("lang").disabled = !!pending;
      control("remove").hidden = !source;
      find("intro").hidden = !!source;
      find("tools").hidden = !source;
      say(message);
      if (source) paint();
    }
    function paint(resetScroll = false) {
      const t = PaperWindow.words(lang, offer);
      const canvas = find("view"),
        port = find("port");
      const size = PaperWindow.frame(source, turns, position, whole);
      try {
        canvas.width = size.width;
        canvas.height = size.height;
        const ctx = canvas.getContext("2d", { alpha: false });
        ctx.setTransform(...size.transform);
        ctx.drawImage(source, 0, 0);
      } catch {
        release();
        message = "picture";
        refresh();
        if (current()) control("choose").focus();
        return;
      }
      const zoom = whole ? 1 : scale;
      port.setAttribute("data-width", String(zoom));
      port.setAttribute("data-whole", String(whole));
      if (zoom > 1 || whole || port.scrollHeight > port.clientHeight)
        port.setAttribute("tabindex", "0");
      else port.removeAttribute("tabindex");
      if (resetScroll) {
        port.scrollLeft = 0;
        port.scrollTop = 0;
      }
      canvas.setAttribute(
        "aria-label",
        `${t.image} · ${turns * 90}°${whole ? "" : ` · ${position}%`}`,
      );
      control("view").textContent = whole ? t.strip : t.all;
      find("strip").hidden = whole;
      find("pan").hidden = zoom === 1;
      for (const n of [1, 2, 3]) control(n).setAttribute("aria-pressed", String(n === scale));
      control("up").disabled = position === 0;
      control("down").disabled = position === 100;
      find("position").value = String(position);
      find("position").setAttribute("aria-valuetext", `${position}%`);
      find("percent").textContent = `${position}%`;
    }
    async function receive(event) {
      event.stopPropagation();
      const input = event.target;
      if (input !== find("source")) return;
      if (input !== picking) {
        input.value = "";
        return;
      }
      picking = null;
      const file = input.files?.length === 1 ? input.files[0] : null;
      input.value = "";
      if (!file || !current()) return;
      release();
      const token = {};
      pending = token;
      message = "loading";
      refresh();
      control("stop").focus();
      const result = await reader.read(
        file,
        (bitmap, size) => {
          if (pending !== token || !current()) return;
          source = doc.createElement("canvas");
          source.width = size.width;
          source.height = size.height;
          const ctx = source.getContext("2d", { alpha: false });
          ctx.fillStyle = "white";
          ctx.fillRect(0, 0, size.width, size.height);
          ctx.drawImage(bitmap, 0, 0, size.width, size.height);
        },
        decode,
      );
      if (pending !== token) return;
      if (!current()) return reset();
      if (!source || result !== "ready") release();
      pending = null;
      message = source ? "ready" : result === "unsupported" ? result : "picture";
      const restore = doc.activeElement === control("stop");
      refresh();
      if (restore) control("choose").focus();
    }
    function move(value) {
      if (!source || whole || !Number.isInteger(value)) return;
      position = Math.max(0, Math.min(100, value));
      paint();
    }
    panel.addEventListener("input", (event) => {
      event.stopPropagation();
      if (current() && event.target === find("position")) move(Number(event.target.value));
    });
    panel.addEventListener("change", receive);
    panel.addEventListener("cancel", (event) => {
      if (event.target !== find("source")) return;
      event.stopPropagation();
      picking = null;
    });
    outer?.addEventListener("toggle", () => {
      if (session === owner && !outer.open) reset();
    });
    panel.addEventListener("toggle", () => {
      if (session === owner && !panel.open) reset();
    });
    panel.addEventListener("click", (event) => {
      const button = event.target.closest("button[data-reference]");
      if (!button) return;
      event.preventDefault();
      const action = button.dataset.reference;
      if (
        !current() ||
        button !== control(action) ||
        button.disabled ||
        button.closest("[hidden], [inert]") ||
        button.checkVisibility?.() === false
      )
        return;
      if (pending && action !== "stop") return;
      if (action === "lang") {
        const left = find("port").scrollLeft,
          top = find("port").scrollTop;
        erase(find("view"));
        lang = lang === "es" ? "en" : "es";
        picking = null;
        U.mount(surface, PaperWindow.content(lang, offer));
        refresh();
        find("port").scrollLeft = left;
        find("port").scrollTop = top;
        return control("lang").focus();
      }
      if (action === "choose") {
        if (!decode) return say("unsupported");
        picking = find("source");
        picking.value = "";
        picking.click();
        return;
      }
      if (action === "stop" || action === "remove") {
        release();
        message = action === "stop" ? "stopped" : "cleared";
        refresh();
        return control("choose").focus();
      }
      if (!source) return;
      if (action === "type") return editor.focus();
      if (action === "up" || action === "down") return move(position + (action === "up" ? -5 : 5));
      if (action === "view") whole = !whole;
      else if (action === "rotate") {
        turns = (turns + 1) % 4;
        position = 0;
        const t = PaperWindow.words(lang, offer);
        find("status").textContent = `${t.direction} ${turns * 90} ${t.degrees}.`;
      } else if (["1", "2", "3"].includes(action) && !whole) scale = Number(action);
      else return;
      paint(true);
    });
  }
  return { attach, clear, hide: () => session?.reset() };
}
