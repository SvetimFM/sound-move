// Only a call made for the current screen can reuse an explicitly prepared
// page. Browser print shortcuts get a new page from the visible tool.
// In particular, children left in the print area are never a credential.
import * as U from "./ui.mjs";

export class Output {
  #target;
  #launch;
  #request = null;

  constructor(target, launch) {
    this.#target = target;
    this.#launch = launch;
  }

  reset() {
    this.#request = null;
    this.#target.replaceChildren();
  }

  send(page, book, screen) {
    if (this.#request) return;
    this.reset();
    this.#request = { page, book, screen };
    try {
      U.mount(this.#target, page);
      this.#launch();
    } finally {
      // print() can return without a single event, or throw. A later
      // print command must never repeat this one on the resident's behalf.
      this.reset();
    }
  }

  before(book, screen) {
    // Even if the current tool cannot prepare a page, no older job survives.
    this.#target.replaceChildren();
    const job = this.#request;
    if (!job || job.book !== book || job.screen !== screen) {
      this.#request = null;
      return null;
    }
    return job.page;
  }
}

function printButton(button) {
  const { act, id } = button.dataset;
  return (
    act === "print" ||
    act === "blank" ||
    (id === "print" && (act === "visit" || act === "crew" || act === "depositPage"))
  );
}

// The same "Print" button can appear on two copies of a plan, and #modal
// has many unrelated uses. Bind each control to its own rendered surface.
export class Controls {
  #owners = new WeakMap();
  #buttons = new WeakMap();
  #forms = new WeakMap();

  attach(host, book, screen) {
    const owner = { book, screen };
    this.#owners.set(host, owner);
    for (const button of host.querySelectorAll(
      'button[data-act="print"],button[data-act="blank"],button[data-id="print"]',
    )) {
      if (!printButton(button)) continue;
      const { act, id, extra } = button.dataset;
      this.#buttons.set(button, { owner, act, id, extra });
    }
    if (screen?.printReview) {
      const form = host.querySelector("#modal");
      this.#forms.set(form, owner);
    }
  }

  controls(button) {
    return this.#buttons.has(button) || printButton(button);
  }

  current(host, book, screen, button) {
    const saved = this.#buttons.get(button);
    return (
      !!saved &&
      saved.owner === this.#owners.get(host) &&
      saved.owner.book === book &&
      saved.owner.screen === screen &&
      saved.act === button.dataset.act &&
      saved.id === button.dataset.id &&
      saved.extra === button.dataset.extra &&
      host.contains(button)
    );
  }

  review(form) {
    return this.#forms.has(form);
  }

  confirmed(host, book, screen, form) {
    const owner = this.#forms.get(form);
    return (
      !!owner &&
      !!screen?.printReview &&
      owner === this.#owners.get(host) &&
      owner.book === book &&
      owner.screen === screen &&
      form === host.querySelector("#modal") &&
      host.contains(form)
    );
  }
}
