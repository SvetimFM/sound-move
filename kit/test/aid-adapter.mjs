// Mirror the identity and parent disclosure of buttons rendered in a given
// dialog. Replacing its content detaches every previous test control.
import { payFields } from "./pay-fields.mjs";
export function aidAdapter(dialog) {
  let fields = new Map();
  let html = "",
    buttons = [],
    topics = [],
    focus = null,
    scroll = null;
  function marker(label) {
    return {
      focus() {
        focus = label;
      },
      scrollIntoView() {
        scroll = label;
      },
    };
  }
  function button(aid, pick) {
    return buttons.find(
      (el) => el.dataset.aid === aid && (el.dataset.pickup ?? el.dataset.price) === pick,
    );
  }
  Object.defineProperty(dialog, "innerHTML", {
    configurable: true,
    get() {
      return html;
    },
    set(markup) {
      html = markup;
      fields = payFields(markup);
      if (markup.includes('id="aid-download"')) fields.set("#aid-download", { textContent: "" });
      const minuteGroup = markup.includes("pickup-fields") ? { parentElement: dialog } : null;
      for (const [tag, id, key] of markup.matchAll(
        /<textarea\b[^>]*id="(pickup-\w+)" data-minutes="(\w+)"[^>]*>/g,
      )) {
        const name = `#${id}`;
        fields.set(name, {
          ...marker(name),
          dataset: { minutes: key },
          parentElement: minuteGroup,
          invalid: tag.includes('aria-invalid="true"'),
          value: "",
          setAttribute(k, v) {
            if (k === "aria-invalid") this.invalid = v === "true";
          },
        });
        fields.set(`${name}-error`, {
          replaceChildren() {
            html = html.replace(new RegExp(`(id="${id}-error">)[^<]*`), "$1");
          },
        });
      }
      if (minuteGroup)
        fields.set("#pickup-output", {
          replaceChildren() {
            html = html.replace(
              /(<div id="pickup-output">)[\s\S]*?(<\/div>\s*<p class="caption">[^<]*<\/p>\s*<button[^>]+data-aid="pickup-return")/,
              "$1$2",
            );
          },
        });
      focus = null;
      scroll = null;
      topics = [
        ...markup.matchAll(/<details data-aid-topic="(\w+)" (open)?>([\s\S]*?)<\/details>/g),
      ].map((m) => ({
        dataset: { aidTopic: m[1] },
        open: !!m[2],
        start: m.index,
        end: m.index + m[0].length,
      }));
      buttons = [
        ...markup.matchAll(/<button\b[^>]* data-aid="([\w-]+)"(?: data-price="(\w+)")?[^>]*>/g),
      ].map((m) => {
        const parent =
          m[1] === "pay-read"
            ? fields.get(".phrase-check")
            : topics.find((t) => m.index > t.start && m.index < t.end);
        return {
          ...marker(m[1]),
          dataset: { aid: m[1], price: m[2], pickup: /data-pickup="(\w+)"/.exec(m[0])?.[1] },
          parentElement: parent ?? dialog,
          contains(el) {
            return el === this;
          },
          cloneNode() {
            return { ...this, dataset: { ...this.dataset } };
          },
          replaceWith(next) {
            const i = buttons.indexOf(this);
            if (i !== -1) buttons.splice(i, 1, next);
          },
          parent,
          closest(k) {
            return k === "details" ? this.parent : k === "button[data-aid]" ? this : null;
          },
        };
      });
    },
  });
  dialog.querySelectorAll = (k) =>
    k === "button[data-aid]" ? buttons : k === "details[open]" ? topics.filter((t) => t.open) : [];
  dialog.querySelector = (k) => {
    const key = /^button\[data-aid="([\w-]+)"\]$/.exec(k)?.[1];
    return fields.get(k) ?? (key ? button(key) : marker(k));
  };
  dialog.contains = (el) => buttons.includes(el) || [...fields.values()].includes(el);
  return {
    button,
    target(aid, pick) {
      return (
        button(aid, pick) ?? {
          closest() {
            return { dataset: { aid, price: pick } };
          },
        }
      );
    },
    topic(key) {
      return topics.find((x) => x.dataset.aidTopic === key);
    },
    get fields() {
      return fields;
    },
    get focus() {
      return focus;
    },
    get scroll() {
      return scroll;
    },
    tap(aid, pick) {
      return dialog.send("click", this.target(aid, pick));
    },
  };
}
