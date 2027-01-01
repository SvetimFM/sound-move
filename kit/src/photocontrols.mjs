import * as PhotoFile from "./photofile.mjs";
import * as PhotoTally from "./phototally.mjs";
import * as PhotoView from "./photoview.mjs";
import * as PhotoWords from "./photowords.mjs";
import * as PickWords from "./pickwords.mjs";
import * as U from "./ui.mjs";

// The outer room form stays mounted. This temporary modal has no form,
// named fields, download or storage access. Only a successful count receipt
// can alter the parent, through the same editor that owns typed counts.
export function controller() {
  let current = null;
  function open(doc, d, host) {
    if (current || doc.hidden || !host.book()) return;
    PhotoTally.validateRoom(d);
    const dialog = doc.createElement("dialog");
    const win = doc.defaultView;
    const t = PhotoWords.text(d.lang);
    const reader = new PhotoFile.Reader();
    const decode = win.createImageBitmap?.bind(win);
    const find = (sel) => dialog.querySelector(sel);
    const control = (name) => find(`[data-photo="${name}"]`);
    dialog.lang = d.lang;
    dialog.className = "photo-tally";
    U.mountDialog(dialog, PhotoView.shell(t), "tally-title");
    const start = find("#tally-start"),
      editor = find("#tally-edit"),
      review = find("#tally-review");
    const scroll = find(".sheet-body"),
      error = find("#tally-error");
    let tally = null;
    let receipt = null;
    let observer = null;
    let phase = start;

    function clearError() {
      error.hidden = true;
      error.textContent = "";
    }
    function explain(code) {
      error.textContent = Object.hasOwn(t, code) ? t[code] : t.stale;
      error.hidden = false;
      error.focus();
    }
    function reveal(next, focus) {
      phase = next;
      for (const part of [start, editor, review]) part.hidden = part !== next;
      clearError();
      scroll.scrollTop = 0;
      focus?.focus({ preventScroll: true });
    }
    function clearFile() {
      const file = find("#tally-file");
      if (file) file.value = "";
    }
    function release() {
      reader.cancel();
      clearFile();
      observer?.disconnect();
      observer = null;
      const canvas = find("canvas");
      if (canvas) canvas.width = canvas.height = 0;
      tally?.end();
      tally = null;
      receipt = null;
      start.replaceChildren();
      editor.replaceChildren();
      review.replaceChildren();
    }
    function leave(reason, added) {
      if (current?.dialog !== dialog) return;
      current = null;
      release();
      win.removeEventListener("resize", align);
      U.clearDialog(dialog);
      dialog.remove();
      host.finished(reason, added);
    }
    const running = () =>
      current?.dialog === dialog && dialog.open && dialog.isConnected && !doc.hidden;
    const permitted = () =>
      !tally || tally.practice || !tally.marks.length || win.confirm(t.discard);

    function intro() {
      release();
      U.mount(start, PhotoView.introduction(d, t, !!decode));
      reveal(start, find("#tally-title"));
    }
    const picture = () => find("#tally-board").querySelector("canvas, .photo-example");
    function align() {
      if (!running() || phase !== editor || !tally) return;
      const pins = find("#tally-pins");
      const { width, height, left, top } = find("#tally-board").getBoundingClientRect();
      const image = picture().getBoundingClientRect();
      if (!(width > 0 && height > 0)) return;
      pins.setAttribute("viewBox", `0 0 ${width} ${height}`);
      U.mount(
        pins,
        PhotoView.pins(tally.marks, image.width, image.height, image.left - left, image.top - top),
      );
    }
    function refresh(prefix = "", mark = null) {
      clearError();
      const marks = tally.marks;
      const change = mark ? `${prefix} ${mark.number} · ${PickWords.name(mark.id, d.lang)}. ` : "";
      find("#tally-total").textContent = `${change}${t.total} · ${marks.length}`;
      control("undo").disabled = control("review").disabled = !marks.length;
      find("#tally-items").hidden = !marks.length;
      U.mount(find("#tally-list"), PhotoView.itemList(marks, d, t));
      align();
    }
    function begin(practice, bitmap = null, size = null) {
      if (!running() || phase !== start || !host.book()) return;
      U.mount(editor, PhotoView.editor(d, t, practice));
      if (!practice) {
        const canvas = find("canvas");
        canvas.width = size.width;
        canvas.height = size.height;
        const ctx = canvas.getContext("2d");
        if (!ctx) throw new Error("surface");
        ctx.drawImage(bitmap, 0, 0, size.width, size.height);
      }
      clearFile();
      start.replaceChildren();
      tally = new PhotoTally.Tally(d, practice);
      reveal(editor, find("#tally-choice"));
      refresh();
      if (win.ResizeObserver) {
        observer = new win.ResizeObserver(align);
        observer.observe(find("#tally-board"));
        observer.observe(picture());
      }
    }
    async function picked(field) {
      if (field !== find("#tally-file") || phase !== start) return;
      const file = field.files?.[0];
      clearFile();
      if (!file || !running() || reader.busy) return;
      clearError();
      find("#tally-progress").textContent = t.reading;
      control("choose").disabled = true;
      const outcome = await reader.read(file, (bitmap, size) => begin(false, bitmap, size), decode);
      if (!outcome || !running() || phase !== start) return;
      // Failed decodes can have created a partial canvas. Drop it too.
      intro();
      explain(outcome === "ready" ? "stale" : outcome);
    }

    function handle(action, element, event) {
      if (["close", "exit"].includes(action)) {
        if (permitted()) leave("cancel");
        return;
      }
      if (action === "help") {
        leave("help");
        return;
      }
      if (phase === start) {
        if (action === "choose" && !reader.busy) find("#tally-file")?.click();
        else if (action === "practice") {
          reader.cancel();
          begin(true);
        }
        return;
      }
      if (action === "restart") {
        if (permitted()) intro();
        return;
      }
      if (phase === review) {
        if (action === "back") {
          tally.back();
          receipt = null;
          review.replaceChildren();
          reveal(editor, find("#tally-choice"));
          align();
        } else if (action === "confirm" && !tally.practice) {
          const book = host.book();
          if (!book) return explain("stale");
          const count = tally.confirm(book, d, receipt);
          leave("confirmed", count);
        }
        return;
      }
      if (phase !== editor) return;
      if (action === "add" || action === "point") {
        const spot =
          action === "point" ? PhotoTally.position(event, picture().getBoundingClientRect()) : null;
        const mark = tally.add(find("#tally-choice").value, spot);
        refresh(t.added, mark);
      } else if (action === "undo" || action === "remove") {
        const mark =
          action === "undo" ? tally.undo() : tally.remove(Number(element.dataset.number));
        refresh(t.removed, mark);
        if (action === "remove" || control("undo").disabled) {
          const following =
            tally.marks.find((item) => item.number > mark.number) ?? tally.marks.at(-1);
          const next =
            action === "remove" && following ? find(`[data-number="${following.number}"]`) : null;
          (next ?? control("add")).focus();
        }
      } else if (action === "review") {
        const book = host.book();
        if (!book) return explain("stale");
        receipt = tally.review(book, d);
        U.mount(review, PhotoView.review(d, t, tally));
        reveal(review, find("#tally-heading"));
      }
    }
    dialog.addEventListener("click", (event) => {
      const element = event.target.closest("button[data-photo], #tally-board");
      if (
        !element ||
        !running() ||
        element.disabled ||
        !dialog.contains(element) ||
        element.closest("[hidden], [inert]") ||
        element.checkVisibility?.() === false
      )
        return;
      event.preventDefault();
      try {
        handle(element.id === "tally-board" ? "point" : element.dataset.photo, element, event);
      } catch (e) {
        explain(e?.code);
      }
    });
    dialog.addEventListener("change", (event) => picked(event.target));
    dialog.addEventListener("cancel", (event) => {
      event.preventDefault();
      if (running() && permitted()) leave("cancel");
    });
    dialog.addEventListener("close", () => leave("cancel"));
    current = {
      dialog,
      leave,
      hasUnconfirmed: () => !!(tally && !tally.practice && tally.marks.length),
      hide: () => {
        // A system file chooser can temporarily hide the tab before the
        // first selection. There is nothing sensitive to clear yet.
        if (phase === start && !reader.busy) clearFile();
        else leave("hidden");
      },
    };
    try {
      doc.body.append(dialog);
      win.addEventListener("resize", align);
      intro();
      dialog.showModal();
      find("#tally-title").focus();
    } catch {
      leave("cancel");
      throw new Error(t.unsupported);
    }
  }
  return {
    open,
    get active() {
      return !!current;
    },
    get pending() {
      return current?.hasUnconfirmed() ?? false;
    },
    hide() {
      current?.hide();
    },
    clear(reason = "replace") {
      current?.leave(reason);
    },
  };
}
