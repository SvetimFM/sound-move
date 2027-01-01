import * as AgencyView from "./agencyview.mjs";
import * as Agreement from "./agreement.mjs";
import * as BidView from "./bidview.mjs";
import * as J from "./bills.mjs";
import * as D from "./bookings.mjs";
import * as Cal from "./calendar.mjs";
import * as ClaimView from "./claimview.mjs";
import * as Clean from "./cleanout.mjs";
import * as CleanView from "./cleanview.mjs";
import * as Clock from "./clockbook.mjs";
import * as N from "./companies.mjs";
import * as Q from "./compare.mjs";
import * as Copies from "./copies.mjs";
import * as Y from "./costs.mjs";
import * as Match from "./countreview.mjs";
import * as Decide from "./decide.mjs";
import * as DepositView from "./depositview.mjs";
import * as Drive from "./drive.mjs";
import * as E from "./engine.mjs";
import * as FileView from "./fileview.mjs";
import * as FileWords from "./filewords.mjs";
import * as Finder from "./finder.mjs";
import * as F from "./forms.mjs";
import * as Handout from "./handout.mjs";
import * as HelpView from "./helpview.mjs";
import * as H from "./home.mjs";
import * as HousingView from "./housingview.mjs";
import * as Incident from "./incident.mjs";
import * as Itemized from "./itemized.mjs";
import * as L from "./labels.mjs";
import * as ListedView from "./listedview.mjs";
import * as Locality from "./locality.mjs";
import * as Locked from "./locked.mjs";
import * as Loss from "./loss.mjs";
import * as Mail from "./mail.mjs";
import * as MailView from "./mailview.mjs";
import * as NightView from "./nightview.mjs";
import * as OfferDesk from "./offerdesk.mjs";
import * as Opener from "./opener.mjs";
import * as Overnight from "./overnight.mjs";
import * as Pack from "./packcheck.mjs";
import * as PackView from "./packview.mjs";
import * as P from "./pages.mjs";
import * as PaperControls from "./papercontrols.mjs";
import * as Parking from "./parking.mjs";
import * as B from "./payment.mjs";
import * as PayPanel from "./paypanel.mjs";
import * as PhotoControls from "./photocontrols.mjs";
import * as PickRoom from "./pickroom.mjs";
import * as X from "./planning.mjs";
import * as Printing from "./printing.mjs";
import * as V from "./proof.mjs";
import * as R from "./records.mjs";
import * as Registration from "./registration.mjs";
import * as Roster from "./roster.mjs";
import * as SpaceView from "./spaceview.mjs";
import * as Three from "./three.mjs";
import * as ThreeView from "./threeview.mjs";
import * as T from "./transport.mjs";
import * as AtDoor from "./truckview.mjs";
import * as U from "./ui.mjs";
import * as Urgent from "./urgent.mjs";
import * as Utilities from "./utilities.mjs";
import * as Verify from "./verify.mjs";
import * as RoomView from "./walkview.mjs";
import * as WeightFlow from "./weightflow.mjs";
import * as WeightView from "./weightview.mjs";
import * as Wt from "./weightwords.mjs";

const { html } = U;
const packets = Object.freeze(/* %PACKETS% */);
const samples = Object.freeze(/* %EXAMPLES% */);
const root = document.querySelector("#app");
const dialog = document.querySelector("#sheet");
const itemized = Itemized.controller(document.querySelector("#quote-math"));
const loss = Loss.controller(document.querySelector("#loss-help"));
const urgent = Urgent.controller(document.querySelector("#truck-help"), {
  weight: (lang) => {
    if (!dialog.open) {
      lookupTrigger = document.activeElement;
      printer.replaceChildren();
      show(WeightView.start(null, lang, "", true));
    }
  },
  truck: (lang) => {
    if (!dialog.open) show(AtDoor.start(null, lang));
  },
  more: () => {
    if (!dialog.open) action("detailsHelp", "", "", null);
  },
  phone: phoneGuide,
  packet: (id) => worksheet(id),
  print: sendToPrinter,
});
const photo = PhotoControls.controller();
const reference = PaperControls.controller();
const listFile = new Roster.FileSelection();
const finder = new Finder.Session();
const homeSearch = new H.Session();
const copies = new Copies.Session();
const picker = document.querySelector("#open-copy");
let openAttempt = 0;
function cancelOpen() {
  openAttempt++;
  picker.value = "";
}
const notice = document.querySelector("#notice");
const printer = document.querySelector("#print");
const printOutput = new Printing.Output(printer, () => window.print());
const incident = new Incident.Route();
const agencyControls = new AgencyView.Controls();
const printControls = new Printing.Controls();
const depositControls = new DepositView.Controls();
const threeControls = new ThreeView.Controls();
const spaceControls = new SpaceView.Controls();
const offerSections = new OfferDesk.Sections(P.earlierVersion, P.comparison);
root.addEventListener("toggle", (event) => offerSections.update(book, event.target), true);
function expandPanel(panel) {
  if (!panel) return;
  panel.open = true;
  offerSections.update(book, panel);
}
function sendToPrinter(page) {
  printOutput.send(page, book, view);
}
let book = null,
  chronological = false,
  tab = "plan",
  mode = "pickup",
  comparing = null,
  dirty = false,
  view = null,
  timer,
  formChanged = false,
  lookupTrigger = null,
  termsReceipt = null;
const starter = new Opener.Draft();
let setupRevision = 0;
const helpDialog = document.querySelector("#find-help");
function canSearch(launcher) {
  return (
    !!launcher &&
    launcher.dataset.act === "findHelp" &&
    root.contains(launcher) &&
    !inactiveControl(launcher) &&
    !dialog.open &&
    !document.querySelector("#truck-help").open &&
    !document.querySelector("#loss-help").open &&
    !document.querySelector("#quote-math").open
  );
}
const help = HelpView.controller(helpDialog, {
  available: canSearch,
  disabled: inactiveControl,
  activate([name, id, extra], launch) {
    if (!canSearch(launch) || help.active) return;
    printer.replaceChildren();
    try {
      action(name, id, extra, launch);
    } catch (error) {
      problem(error);
    }
  },
});

function announce(text, problem = false) {
  clearTimeout(timer);
  notice.lang = "en";
  notice.textContent = text;
  notice.classList.toggle("problem", problem);
  timer = setTimeout(
    () => {
      notice.textContent = "";
    },
    problem ? 8000 : 4200,
  );
}
function problem(error) {
  if (view?.picks && PickRoom.explain(view.picks, dialog.querySelector("#modal"), error)) return;
  if (view?.fileLang) {
    const fallback = {
      ready: "downloadFailed",
      plain: "downloadFailed",
      unlock: "format",
      protect: "protection",
      check: "notRead",
    };
    view.fileIssue = FileWords.issue(error, fallback[view.copy]);
  }
  const msg = view?.fileLang
    ? fileText(view.fileIssue)
    : error instanceof Error
      ? error.message
      : "Couldn’t complete this action. Check your entries.";
  const target = (dialog.open ? dialog : root).querySelector(".error");
  if (target) {
    if (!dialog.open && target.closest("form")?.id === "setup")
      root.querySelector("#places").open = true;
    target.hidden = false;
    if (view?.roster) target.lang = error?.copyLanguage === "es" ? "es" : "en";
    target.textContent = msg;
    if (view?.worksheet) correction(error?.entry);
    if (view?.roster === "entry" && Number.isSafeInteger(error.line) && error.line > 0) {
      const go = document.createElement("button");
      go.type = "button";
      go.dataset.act = "listCorrect";
      go.dataset.id = String(error.line);
      go.textContent =
        error.copyLanguage === "es" ? `Ir a la línea ${error.line}` : `Go to line ${error.line}`;
      go.className = "link";
      target.append(" ", go);
    }
    if (view?.copied && error?.field) {
      const go = document.createElement("button");
      go.type = "button";
      go.dataset.act = "fixCopied";
      go.dataset.id = error.field;
      go.textContent = view.copied.lang === "es" ? "Ir al campo" : "Go to field";
      go.className = "link";
      target.append(" ", go);
    }
    target.focus();
  } else announce(msg, true);
}
function scrollToId(id) {
  const el =
    document.getElementById(id) ??
    (id?.startsWith("home-") || id?.startsWith("unpack-")
      ? document.getElementById("home-search")
      : null);
  if (!el && /^piece-[a-f0-9-]{36}$/iu.test(id)) {
    if (!finder.afterMark(null)) root.querySelector("h1")?.focus();
    return;
  }
  if (el) {
    if (el.hasAttribute("data-find-id") && finder.afterMark(el)) return;
    if (id.startsWith("offer-")) {
      expandPanel(document.getElementById(`open-${id.slice(6)}`));
    }
    if (id === "compare") expandPanel(document.getElementById("all-terms"));
    el.focus({ preventScroll: true });
    el.scrollIntoView({ block: "start" });
  }
}
function render({ anchor = null, near = null, top = false, focus = false } = {}) {
  cancelOpen();
  help.reset();
  const y = window.scrollY;
  const completed = document.getElementById("done")?.open;
  const opened = top
    ? []
    : Array.from(root.querySelectorAll(".work-tools[open]"), (panel) => panel.id);
  printOutput.reset();
  const pieces = P.pieceList(book, tab, mode);
  U.mount(
    root,
    P.view(
      book,
      tab,
      mode,
      dirty,
      starter.profile,
      chronological,
      pieces,
      incident.selected,
      incident.state,
    ),
  );
  incident.attach(root, book, tab);
  agencyControls.attach(root, book, null);
  printControls.attach(root, book, null);
  offerSections.attach(root, book, tab);
  spaceControls.attach(root, tab === "items" ? book : null, null);
  threeControls.attach(root, tab === "movers" ? book : null, null);
  finder.mount(root, book, tab, mode, pieces, anchor, near);
  if (anchor === "piece-search") finder.clear();
  homeSearch.mount(root, book, tab, anchor);
  for (const id of opened) expandPanel(document.getElementById(id));
  useFileLanguage(fileLang);
  const scene = document.querySelector("#scene");
  if (scene) scene.append(document.querySelector("#illustration").content.cloneNode(true));
  if (completed && !top && document.getElementById("done"))
    document.getElementById("done").open = true;
  document.title = `${book ? `${U.TABS[tab] ?? (tab === "costs" ? "Moving costs" : tab === "companies" ? "Company shortlist" : "Equipment & help")} · ` : ""}Homer · Seattle moving guide`;
  if (top) window.scrollTo(0, 0);
  else window.scrollTo(0, y);
  if (anchor) scrollToId(anchor);
  else if (focus) root.querySelector("h1")?.focus({ preventScroll: true });
}
function close() {
  reference.clear();
  photo.clear();
  view?.agency?.session.call.conceal();
  agencyControls.release(dialog);
  spaceControls.release(dialog);
  threeControls.release(dialog);
  printOutput.reset();
  if (view?.deposit) DepositView.erase(dialog);
  if (view?.paymentPath) PayPanel.clearText(dialog);
  clearFileFields();
  if (view?.weight) WeightFlow.clear(view.weight);
  copies.cancel();
  listFile.cancel();
  U.clearDialog(dialog);
  view = null;
  termsReceipt = null;
  formChanged = false;
  if (lookupTrigger) {
    printer.replaceChildren();
    if (lookupTrigger.isConnected) lookupTrigger.focus({ preventScroll: true });
    lookupTrigger = null;
  }
}
// A dated renter handout never needs to read or change a move. Keep
// hidden and previously rendered controls from doing work under it.
const rentControls = new WeakMap();
// A form that began as a scratch calculation can never submit to the
// saved cost editor, even if a delayed event arrives after another opens.
const scratchForms = new WeakSet();
const copiedForms = new WeakSet();
const rentCommand = (element) =>
  JSON.stringify([element.dataset.act, element.dataset.id, element.dataset.extra]);
function validRentControl(element) {
  const issued = rentControls.get(element);
  return (
    !!issued &&
    !!view?.housing &&
    issued.screen === view.housing &&
    issued.command === rentCommand(element) &&
    dialog.open &&
    dialog.contains(element) &&
    !inactiveControl(element) &&
    !document.querySelector("#truck-help").open &&
    !document.querySelector("#loss-help").open &&
    !document.querySelector("#quote-math").open
  );
}
// A re-rendered checklist has fresh controls even if all visible words
// happen to be identical. Never process an old event against a new offer.
const payControls = new WeakMap();
function issuedPaymentControl(trigger) {
  const issued = payControls.get(trigger);
  return !!(
    issued &&
    view?.paymentPath &&
    issued.page === view.paymentPath &&
    issued.action === rentCommand(trigger) &&
    issued.book === book &&
    dialog.open &&
    dialog.contains(trigger) &&
    !inactiveControl(trigger)
  );
}
function show(descriptor) {
  reference.clear();
  photo.clear();
  if (view?.deposit) DepositView.erase(dialog);
  if (view?.paymentPath) PayPanel.clearText(dialog);
  printOutput.reset();
  cancelOpen();
  if (descriptor !== view) clearFileFields();
  if (descriptor.fileLang) {
    printer.replaceChildren();
    useFileLanguage(descriptor.fileLang);
  }
  help.reset();
  copies.cancel();
  listFile.cancel();
  if (descriptor.roster && !book && !descriptor.base) descriptor.base = view?.base;
  if (
    !book &&
    descriptor.base &&
    descriptor.base === view?.base &&
    view.firstStops &&
    !Object.hasOwn(descriptor, "firstStops")
  ) {
    descriptor.firstStops = view.firstStops;
  }
  view = descriptor;
  termsReceipt = null;
  formChanged =
    (view.weight && WeightFlow.changed(view.weight)) ||
    (view.mail && Mail.changed(view.mail)) ||
    !!view.claim?.changed ||
    !!view.visit?.changed ||
    !!view.depositBack?.changed ||
    !!view.deposit?.changed ||
    !!view.reading ||
    view.roster === "review" ||
    view.roster === "edit" ||
    !!view.entered;
  dialog.lang =
    view.copied?.lang ??
    view.agency?.lang ??
    view.paymentPath?.lang ??
    view.fileLang ??
    view.worksheet ??
    view.housing?.lang ??
    view.weight?.lang ??
    view.claim?.lang ??
    view.briefing?.lang ??
    view.packingCheck?.lang ??
    view.cleanout?.lang ??
    view.deposit?.lang ??
    view.visit?.lang ??
    view.arrival?.lang ??
    view.verify?.lang ??
    view.parking?.lang ??
    view.services?.lang ??
    view.mail?.lang ??
    view.night?.lang ??
    "en";
  const opening =
    view.firstStops && !view.intake && view.crew !== "wall"
      ? Opener.quickChoice(view.firstStops)
      : !book && !view.intake
        ? Opener.quickDates(view.base?.profile)
        : null;
  const screen = opening ? { ...view, body: html`${opening}${view.body}` } : view;
  U.mountDialog(dialog, F.sheet(screen), "sheet-title");
  if (view.copied) copiedForms.add(dialog.querySelector("#modal"));
  if (view.roster === "entry" || view.countSheet) {
    const move = book ?? view.base;
    reference.attach(
      dialog,
      document,
      () =>
        view === descriptor &&
        !view.bidReview &&
        move === (book ?? view.base) &&
        !help.active &&
        !urgent.active &&
        !photo.active &&
        !helpDialog.open &&
        !document.querySelector("#loss-help").open &&
        !document.querySelector("#quote-math").open,
      !!view.countSheet,
    );
  }
  if (view.paymentPath) {
    for (const button of dialog.querySelectorAll("button[data-act]")) {
      payControls.set(button, { page: view.paymentPath, action: rentCommand(button), book });
    }
  }
  if (view.fileLang) rememberFileButtons();
  agencyControls.attach(dialog, book, view);
  printControls.attach(dialog, book, view);
  depositControls.attach(dialog, view);
  spaceControls.attach(dialog, book, view);
  threeControls.attach(dialog, book, view);
  if (view.worksheet) scratchForms.add(dialog.querySelector("#modal"));
  if (view.housing)
    for (const button of dialog.querySelectorAll("button[data-act]")) {
      if (["close", "rentPage"].includes(button.dataset.act))
        rentControls.set(button, { screen: view.housing, command: rentCommand(button) });
    }
  if (!dialog.open) dialog.showModal();
  dialog.scrollTop = 0;
  dialog.querySelector(".sheet-body").scrollTop = 0;
  if (view.agency) return AgencyView.focus(dialog, view);
  if (view.space) return SpaceView.focus(dialog, view);
  if (view.trio && view.focusLetter) {
    const options = dialog.querySelector("#three-options");
    options.open = true;
    const field = dialog.querySelector(`#f-three${view.focusLetter}`);
    field.focus({ preventScroll: true });
    field.scrollIntoView({ block: "nearest" });
    dialog.querySelector("#three-status").textContent = view.update;
    return;
  }
  if (view.offerSearch) {
    dialog.querySelector("#offer-query").focus({ preventScroll: true });
    return;
  }
  dialog
    .querySelector(
      view.worksheet ||
        view.copied ||
        view.printReview ||
        view.paymentPath ||
        view.fileLang ||
        view.housing ||
        view.verify ||
        view.parking ||
        view.services ||
        view.mail ||
        view.night ||
        view.arrival ||
        view.deposit ||
        view.visit ||
        view.cleanout ||
        view.packingCheck ||
        view.briefing ||
        view.claim ||
        view.weight ||
        view.trio ||
        view.concern ||
        view.recheck
        ? "#sheet-title"
        : view.calendar
          ? ".sheet-body"
          : '.sheet-top button[data-act="close"]',
    )
    .focus({ preventScroll: true });
}
function dismiss() {
  if (view?.deposit) {
    if (!view.deposit.permitClose((message) => window.confirm(message))) return;
    const previous = view.depositBack;
    if (!previous) {
      close();
      return;
    }
    show(RoomView.page(previous));
    DepositView.focus(dialog, "deposit-open", true);
    return;
  }
  if (view?.mail) {
    if (MailView.permitClose(view.mail, (message) => window.confirm(message))) close();
    return;
  }
  if (view?.weight) {
    const s = view.weight;
    if (!WeightFlow.changed(s) || window.confirm(Wt.language(s.lang)("dismiss"))) close();
    return;
  }
  if (view?.claim) {
    if (ClaimView.permitClose(view.claim, (message) => window.confirm(message))) close();
    return;
  }
  if (view?.backCheck) {
    const back = view.backCheck;
    show(PackView.sheet(book, view.cleanout.lang, back.id));
    PackView.restore(dialog, back, true);
    return;
  }
  if (view?.visit) {
    if (view.visit.permitClose((message) => window.confirm(message))) close();
    return;
  }
  if (view?.bidReview) return Match.dismiss(view, dialog.querySelector("#modal"));
  if (view?.picks?.previous) {
    if (formChanged && !window.confirm("Return to your list without these new counts?")) return;
    presentList(view.picks.previous);
    return;
  }
  if (view?.copied) {
    if (
      view.modified &&
      !window.confirm(
        view.copied.lang === "es"
          ? "¿Volver al texto sin conservar estos cambios?"
          : "Go back to your original text without these changes?",
      )
    )
      return;
    show(Roster.entry(book ?? view.base, view.copied.source));
    scrollToId("f-lines");
    return;
  }
  if (view?.roster === "edit") {
    if (view.modified && !window.confirm("Return to the list without this edit?")) return;
    presentList(view.draft, view.line);
    return;
  }
  if (formChanged && !window.confirm("Discard changes in this form?")) return;
  if (view?.returnPair) return compareOffers(view.returnPair);
  if (view?.returnTrio) return compareThree(view.returnTrio.choice, view.returnTrio.parent);
  if (view?.crew === "wall" && !view.row) return show(Clock.start(view, view.opening));
  if (view?.crew && view.row && view.crew !== "log") return show(Clock.details(book, view.row));
  close();
}
// A delayed keyboard or form action underneath public help must not
// change the covered draft. Its own controls live on a different dialog.
function editorEvent(name, handler) {
  dialog.addEventListener(name, (event) => {
    if (urgent.active || photo.active) {
      event.preventDefault();
      return;
    }
    return handler(event);
  });
}
editorEvent("cancel", (event) => {
  event.preventDefault();
  dismiss();
});
function forgetBill() {
  view.reset();
  dialog.querySelector("#bill-result").replaceChildren();
  dialog.querySelector(".error").hidden = true;
}
function checkCleanoutDay() {
  if (!view?.cleanout?.show || document.hidden) return;
  const today = Clean.seattleDay();
  if (view.checkedToday === today) return;
  view.checkedToday = today;
  CleanView.refreshDay(dialog, view.cleanout, today);
}
window.addEventListener("focus", checkCleanoutDay);
document.addEventListener("visibilitychange", checkCleanoutDay);
window.setInterval?.(checkCleanoutDay, 60_000);
// Release an image independently of other sheets' password cleanup.
document.addEventListener("visibilitychange", () => {
  if (document.hidden) {
    photo.hide();
    reference.hide();
  }
});
document.addEventListener("visibilitychange", () => {
  if (document.hidden) {
    forgetPassword();
    urgent.clearText();
  }
  if (document.hidden && view?.agency) {
    printer.replaceChildren();
    const next = AgencyView.conceal(view.agency, book);
    if (next) show(next);
    else close();
    return;
  }
  if (document.hidden && view?.weight) {
    const s = view.weight;
    printer.replaceChildren();
    if (WeightFlow.suspend(s).redraw) show(WeightView.sheet(s, book));
    return;
  }
  if (!document.hidden || !view?.temporary) return;
  if (view.bill) forgetBill();
  if (view.paymentPath) PayPanel.clearText(dialog);
});
window.addEventListener("pagehide", () => {
  reference.hide();
  photo.clear();
  printOutput.reset();
  help.reset();
  finder.clear();
  root.querySelector("#find-sticker")?.reset();
  homeSearch.clear(false);
  urgent.reset();
  loss.reset();
  itemized.reset();
  openAttempt++;
  if (
    view?.copy ||
    view?.housing ||
    view?.temporary ||
    view?.intake ||
    view?.reading ||
    view?.roster ||
    view?.registry
  )
    close();
});
function resetReview() {
  termsReceipt = null;
  const output = dialog.querySelector("#term-review");
  output.replaceChildren();
  output.hidden = true;
  const submit = dialog.querySelector('button[type="submit"]');
  submit.textContent = view.label;
  submit.disabled = false;
  dialog.querySelector(".error").hidden = true;
}

function pendingTerms(fd) {
  const base = book ?? view.base;
  if (termsReceipt) {
    try {
      termsReceipt.verify(view, base, fd);
    } catch (error) {
      resetReview();
      throw error;
    }
    return false;
  }
  const result = Agreement.stage(view, base, fd);
  dialog.querySelector("#first-pass")?.remove();
  const output = dialog.querySelector("#term-review");
  U.mount(output, result.panel);
  termsReceipt = result;
  dialog.querySelector(".error").hidden = true;
  const submit = dialog.querySelector('button[type="submit"]');
  submit.textContent = view.saveLabel;
  submit.disabled = true;
  output.hidden = false;
  scrollToId("term-review");
  return true;
}

function dayField(form, kind, value) {
  U.setOptionalDate(form.elements.namedItem(kind), value);
}
function refreshDates(form, review) {
  const data = new FormData(form);
  const next = review.focused ? F.dateProfile(data, book.profile) : F.profile(data, book.profile);
  const target = form.querySelector("#date-suggestions"),
    options = D.suggested(book, form.elements.proposedDates.value, next, review.used);
  if (options) U.mount(target, options);
  else target.replaceChildren();
  const preview = D.reviewDates(book, next, review.used);
  const release = form.querySelector("#clear-selection");
  if (release) {
    release.hidden = next.method === "professional";
    form.elements.release.checked = false;
  }
  U.mount(form.querySelector("#date-review"), preview.body);
  form.querySelector("#clear-history").hidden = !preview.clearing;
  form.elements.confirmed.checked = false;
  form.querySelector("#accept-days").hidden = !review.needsReview || !preview.changed;
  form.elements.acceptDates.checked = false;
  form.querySelector('button[type="submit"]').disabled = review.needsReview;
}
function changeDates(el, review) {
  const form = el.form;
  const submit = form.querySelector('button[type="submit"]');
  if (el.name === "acceptDates") {
    const data = new FormData(form);
    const next = review.focused ? F.dateProfile(data, book.profile) : F.profile(data, book.profile);
    try {
      review.approve(book, next, el.checked);
      submit.disabled = !el.checked;
    } catch (error) {
      el.checked = false;
      submit.disabled = true;
      problem(error);
    }
    return;
  }
  if (!["pickup", "delivery", "method", "proposedDates"].includes(el.name)) return;
  const current = F.dateProfile(new FormData(form), book.profile);
  const restore = review.change(el.name, current);
  for (const [key, day] of Object.entries(restore)) dayField(form, key, day);
  refreshDates(form, review);
}

function chooseDay(form, kind, choice, review) {
  if (!review || !["pickup", "delivery"].includes(kind)) return;
  const data = new FormData(form),
    current = F.dateProfile(data, book.profile);
  const revised = choice
    ? review.choose(book, form.elements.proposedDates.value, current, kind, choice)
    : review.undo(kind, current[`${kind}On`]);
  dayField(form, kind, revised);
  formChanged = true;
  form.querySelector(".error").hidden = true;
  refreshDates(form, review);
  scrollToId("date-review");
}

function showDeposit(focus, keep = false) {
  const scroll = dialog.querySelector(".sheet-body").scrollTop;
  show({ ...DepositView.page(view.deposit), depositBack: view.depositBack });
  if (keep) dialog.querySelector(".sheet-body").scrollTop = scroll;
  if (focus) DepositView.focus(dialog, focus, keep);
}
function depositInput(field) {
  if (
    !depositControls.current(dialog, view, field) ||
    inactiveControl(field) ||
    help.active ||
    document.querySelector("#loss-help").open ||
    document.querySelector("#quote-math").open
  )
    return;
  const refresh = DepositView.update(dialog, view.deposit, field);
  formChanged = view.deposit.changed || !!view.depositBack?.changed;
  if (refresh) showDeposit(field.id, true);
}
editorEvent("change", (event) => {
  if (view?.deposit) {
    if (event.target.type !== "textarea") depositInput(event.target);
    return;
  }
  if (view?.mail) {
    MailView.input(view.mail, event.target, dialog);
    formChanged = Mail.changed(view.mail);
    return;
  }
  if (view?.night) return NightView.input(view.night, event.target, dialog, show);
  if (view?.weight) {
    WeightView.input(view.weight, event.target, dialog, book);
    formChanged = WeightFlow.changed(view.weight);
    return;
  }
  if (view?.claim) {
    ClaimView.input(view.claim, event.target, dialog, book);
    formChanged = view.claim.changed;
    return;
  }
  const s = view?.briefing;
  if (!s || !event.target.dataset?.helper) return;
  if (Handout.input(dialog, s, event.target, book)) {
    const previous = dialog.querySelector(".sheet-body").scrollTop;
    show(Handout.sheet(s, book));
    dialog.querySelector(".sheet-body").scrollTop = previous;
    dialog.querySelector("#helper-area")?.focus({ preventScroll: true });
  }
});
editorEvent("input", (event) => {
  if ((view?.countSheet || view?.roster) && event.target.closest?.("#paper-reference")) return;
  if (view?.agency || event.target.dataset?.paper) {
    if (
      view?.agency &&
      !document.hidden &&
      dialog.open &&
      !inactiveControl(event.target) &&
      !help.active &&
      !document.querySelector("#loss-help").open &&
      !document.querySelector("#quote-math").open
    )
      agencyControls.input(dialog, book, view, event.target);
    return;
  }
  if (view?.deposit) {
    if (event.target.type === "textarea") depositInput(event.target);
    return;
  }
  if (
    view?.worksheet &&
    (!scratchForms.has(event.target.form) || event.target.form !== dialog.querySelector("#modal"))
  )
    return;
  if (view?.night || view?.mail || view?.paymentPath || view?.printReview) return;
  if (view?.registry && ListedView.edit(view.registry, dialog, event)) return;
  if (view?.offerSearch) {
    if (event.target === dialog.querySelector("#offer-query"))
      OfferDesk.refresh(dialog, book, view.offerSearch);
    return;
  }
  if (view?.weight) {
    WeightView.input(view.weight, event.target, dialog, book);
    formChanged = WeightFlow.changed(view.weight);
    return;
  }
  if (view?.claim) {
    ClaimView.input(view.claim, event.target, dialog, book);
    formChanged = view.claim.changed;
    return;
  }
  if (view?.briefing) return;
  if (view?.cleanout) {
    view.cleanout = CleanView.calendar(dialog, view.cleanout, event.target);
    return;
  }
  if (view?.visit) {
    RoomView.input(view.visit, event.target, dialog);
    formChanged = view.visit.changed;
    return;
  }
  if (view?.arrival) return AtDoor.input(view.arrival, event.target);
  if (view?.calendar) return Cal.choose(dialog, view.calendar, event.target);
  if (view?.firstStops && event.target.name === "firstStops") {
    view.firstStops.selected = event.target.checked ? event.target.value : null;
    dialog.querySelector("#quick-stops-error").hidden = true;
    if (termsReceipt) resetReview();
    return;
  }
  if (view?.crew) {
    if (["terms", "wall"].includes(view.crew)) formChanged = true;
    return Clock.update(dialog, view, event.target);
  }
  if (view?.copy) {
    view.fileIssue = null;
    dialog.querySelector(".error").hidden = true;
    if (!copies.busy) setCopyBusy(false);
    return;
  }
  if (view?.roster) {
    const field = event.target;
    if (field.id === "list-file") return;
    formChanged = true;
    dialog.querySelector(".error").hidden = true;
    if (listFile.busy) {
      listFile.cancel();
      listBusy(false, "Using your edit. Choose the file again to replace it.");
    }
    if (view.picks) {
      try {
        PickRoom.inputChanged(view.picks, field);
      } catch (error) {
        problem(error);
      }
      return;
    }
    if (view.roster === "edit" || view.copied) view.modified = true;
    if (view.roster === "review")
      dialog.querySelector('button[type="submit"]').disabled = !Roster.approval(
        view,
        new FormData(field.form),
      );
    return;
  }
  if (view?.reviewTerms) {
    if (event.target.name === "checkedTerms") {
      dialog.querySelector('button[type="submit"]').disabled =
        !termsReceipt || !event.target.checked;
      return;
    }
    dialog.querySelector("#first-pass")?.remove();
    if (termsReceipt) resetReview();
    else dialog.querySelector(".error").hidden = true;
  }
  if (view?.services) {
    dialog.querySelector(".error").hidden = true;
    return;
  }
  if (view?.parking) return Parking.update(dialog, event.target);
  if (view?.verify) return Verify.input(view.verify, event.target);
  if (view?.worksheet && !["rateRoute", "distance"].includes(event.target.name)) correction();
  if (view?.drive) {
    view.calculated = false;
    const { back, separate } = Drive.visibility(new FormData(event.target.form));
    dialog.querySelector("#drive-back").hidden = !back;
    dialog.querySelector("#drive-separate").hidden = !separate;
    dialog.querySelector("#drive-result").replaceChildren();
    dialog.querySelector(".error").hidden = true;
    return;
  }
  if (view?.rate) {
    const el = event.target;
    if (!view.temporary) formChanged = true;
    if (el.name === "basis")
      U.mount(dialog.querySelector("#rate-fields"), Y.rateFields(el.value, null, view.worksheet));
    if (el.name === "recording")
      U.mount(dialog.querySelector("#time-rule"), Y.timeRule(el.value, null, view.worksheet));
    if (["rateRoute", "distance"].includes(el.name)) {
      const fields = el.form.elements,
        route = fields.rateRoute.value;
      dialog.querySelector("#rate-distance").hidden = route !== "washington";
      U.mount(
        dialog.querySelector("#rate-guide"),
        Y.guidance(route, fields.distance.value, view.worksheet),
      );
    } else {
      view.calculated = false;
      dialog.querySelector("#rate-result").replaceChildren();
      dialog.querySelector(".error").hidden = true;
    }
    return;
  }
  if (view?.bill) {
    const el = event.target;
    if (el.name.startsWith("confirm-")) {
      const target = dialog.querySelector("#bill-example");
      U.mount(target, view.example(new FormData(el.form), book ?? undefined));
    } else forgetBill();
    return;
  }
  if (view?.temporary) return;
  formChanged = true;
  // An earlier validation message describes the last submitted values.
  // As soon as a resident edits the form, validate their next attempt afresh.
  const error = dialog.querySelector(".error");
  if (error && !error.hidden) {
    error.hidden = true;
    error.replaceChildren();
  }
  const el = event.target;
  if (view?.countSheet) {
    if (el.id === "bid-file") return;
    if (listFile.busy) {
      listFile.cancel();
      dialog.querySelector("#list-message").textContent =
        "Keeping your edit. Choose the file again to replace it.";
    }
    Match.inputChanged(view, el.form, el);
  }
  if (view?.ways) {
    dialog.querySelector(".error").hidden = true;
    if (el.name === "release") return;
    el.form.elements.release.checked = false;
    const status = dialog.querySelector("#ways-status"),
      rows = dialog.querySelector("#ways-rows"),
      change = dialog.querySelector("#ways-change"),
      release = dialog.querySelector("#ways-release");
    try {
      const result = view.ways(new FormData(el.form));
      U.mount(status, result.status);
      U.mount(rows, result.rows);
      U.mount(change, result.consequence);
      release.hidden = !result.drops;
    } catch (error) {
      status.textContent = error.message;
      rows.replaceChildren();
      change.replaceChildren();
      release.hidden = true;
    }
    return;
  }
  if (view?.separate && ["choice", "count"].includes(el.name)) {
    el.form.elements.confirmed.checked = false;
    const count = el.form.querySelector("#personal-count");
    if (count && el.name === "choice") count.hidden = el.value !== "here";
  }
  if (view?.observationBook && el.name === "status" && el.form?.elements.reviewedLoss)
    el.form.elements.reviewedLoss.checked = false;
  if (view?.count && ["kept", "present", "missing", "damaged"].includes(el.name)) {
    const row = dialog.querySelector("#count-review");
    if (el.name === "kept") dialog.querySelector("#group-values").hidden = el.checked;
    if (el.form.elements.reviewedLoss) el.form.elements.reviewedLoss.checked = false;
    try {
      const c = F.groupCount(new FormData(el.form), view.count.quantity, view.count.mode);
      row.textContent = c ? X.summary(c) : E.STATUS.withheld;
    } catch (e) {
      row.textContent = e.message;
    }
  }
  if (view?.registry && el.form) {
    const fields = el.form.elements;
    const msg = Registration.edit(view.registry, fields, el.name);
    ListedView.refresh(view.registry, el.form);
    const hint = dialog.querySelector("#registrationHint");
    if (hint) hint.textContent = msg;
  }
  if (el.form?.elements.resolveConcerns) {
    if (el.name !== "resolveConcerns") el.form.elements.resolveConcerns.checked = false;
    dialog.querySelector(".error").hidden = true;
  }
  if (el.name === "codes") el.form.elements.confirmed.checked = false;
  if (el.name === "type" && dialog.querySelector("#quantity")) {
    dialog.querySelector("#quantity").hidden = el.value !== "item";
    if (el.value === "box") el.form.elements.quantity.value = "1";
  }
  if (el.name === "sizeBasis") {
    for (const key of ["lowCuFt", "highCuFt", "lowLb", "highLb"])
      el.form.elements.namedItem(key).value = "";
  }
  if (el.name === "kind" && dialog.querySelector("#survey-date")) {
    const survey = el.value === "survey",
      stopped = X.paused(el.value);
    dialog.querySelector("#survey-date").hidden = !survey;
    dialog.querySelector("#follow-date").hidden = stopped;
    for (const field of [!survey ? "surveyOn" : null, stopped ? "followUpOn" : null].filter(
      Boolean,
    )) {
      const input = el.form.elements.namedItem(field);
      U.setOptionalDate(input, null);
    }
    if (el.form.elements.replace) el.form.elements.replace.checked = false;
  }
  if (el.name === "kind" && dialog.querySelector("#start-label")) {
    const [start, end] = T.serviceNames[el.value];
    dialog.querySelector("#start-label").textContent = start;
    dialog.querySelector("#end-label").textContent = end;
  }
  if (view?.dayReview) changeDates(el, view.dayReview);
  if (view?.preview) {
    if (el.name === "equipment")
      dialog.querySelector("#custom-limits").hidden = el.value !== "custom";
    if (el.name === "load") {
      dialog.querySelector("#manual-load").hidden = el.value !== "manual";
      dialog.querySelector("#list-load").hidden = el.value !== "inventory";
    }
    dialog.querySelector("#load-result").replaceChildren();
    dialog.querySelector(".error").hidden = true;
    formChanged = false;
  }
  if (el.name === "phoneOffered" || el.name === "phoneListed") {
    const inputs = el.form.elements;
    const result = E.comparePhone(inputs.phoneOffered.value, inputs.phoneListed.value);
    const label = dialog.querySelector("#phoneHint");
    label.textContent =
      Registration.phonePrompt(inputs.phoneOffered.value, inputs.phoneListed.value) ??
      R.PHONE[result];
    label.classList.toggle("concern", result === "different");
  }
  if (el.name === "kind" && dialog.querySelector("#extra-figures")) {
    const figures = dialog.querySelector("#extra-figures");
    const fd = new FormData(el.form);
    figures.hidden = el.value !== "extra_requested" && !fd.get("volumeCuFt") && !fd.get("weightLb");
  }
  if (el.name === "draft") el.dataset.edited = "true";
  if (el.name === "draft" || el.name === "reply") dialog.querySelector(".error").hidden = true;
  const review = el.closest("[data-review], [data-request]");
  if (review && el.type === "checkbox") {
    const field = el.form.elements.draft;
    if (
      field.dataset.edited === "true" &&
      !window.confirm("Replace your edits with a new draft using these choices?")
    ) {
      el.checked = !el.checked;
      return;
    }
    field.value = review.hasAttribute("data-request")
      ? N.request(book, review.dataset.request, new FormData(el.form))
      : V.rebuild(book, review.dataset.review, new FormData(el.form));
    field.dataset.edited = "false";
    // The choices only rebuild an unsaved preview. Prompt on actual text edits.
    formChanged = false;
    field.dispatchEvent(new Event("change", { bubbles: true }));
    announce("Draft updated. Review before sharing.");
  }
  if (el.name === "boxBasis") dialog.querySelector("#manual-total").hidden = el.value !== "manual";
  if (el.name.startsWith("answer-") || el.name.startsWith("low-") || el.name.startsWith("high-")) {
    const key = el.name.slice(el.name.indexOf("-") + 1);
    const prices = document.getElementById(`prices-${key}`);
    if (prices) {
      const fields = el.form.elements;
      prices.hidden =
        fields[`answer-${key}`].value !== "extra" &&
        !fields[`low-${key}`].value &&
        !fields[`high-${key}`].value;
    }
  }
  if (el.name === "permitLine") {
    const row = E.permitRow(el.value);
    dialog.querySelector("#permitHint").textContent = row
      ? `${row.permit} · ${row.status} · ${row.temporary ? "Temporary · check effective dates" : "Permanent"}`
      : el.value.trim()
        ? "Use one 207 Household Goods Carriers detail row with a status and permit."
        : "";
  }
});
function begin(
  next,
  { page = "plan", saved = false, anchor = null, message = null, trying = false } = {},
) {
  const data = E.validate(next);
  if (dialog.open) close();
  copies.clear();
  if (!trying) starter.clear();
  finder.forget();
  homeSearch.forget();
  incident.clear();
  book = data;
  chronological = false;
  comparing = null;
  tab = page;
  dirty = !saved;
  mode = ["delivery", "closed"].includes(book.stage) ? "delivery" : "pickup";
  render({ top: true, focus: true, anchor });
  if (message) announce(message);
}
function readStart() {
  const form = root.querySelector("#setup");
  const data = new FormData(form);
  return Opener.dates(
    F.profile(data, E.blank().profile),
    data.get("sameDay"),
    form.elements.namedItem("pickup").validity.badInput,
  );
}
function currentStart() {
  return Opener.make(readStart());
}
function setupPending() {
  return book ? starter.pending : Opener.changed(readStart());
}
function refreshSetup(form) {
  setupRevision++;
  const p = readStart();
  const current = Opener.preview(p);
  // Avoid replacing a focused checkbox as its own input event bubbles.
  const delivery = form.querySelector("#opening-delivery");
  if (delivery.dataset.day !== (p.pickupOn ?? "")) {
    delivery.dataset.day = p.pickupOn ?? "";
    U.mount(delivery, Opener.deliveryChoice(p));
  }
  form.querySelector(".error").hidden = true;
  form.querySelector("#stops-summary").textContent = current.summary;
  U.mount(form.querySelector("#route-result"), current.content);
}
function openMath(trigger, lang) {
  const original = view,
    plan = book,
    revision = setupRevision;
  const editor = view?.reviewTerms === "offer" && dialog.open ? trigger.form : null;
  if (dialog.open && (!editor || !dialog.contains(editor))) return;
  const names = ["total", "deposit"];
  const fields = (form) => names.map((k) => form.elements.namedItem(k));
  const initial = editor ? fields(editor).map((field) => field.value) : null;
  const existing =
    initial &&
    Object.fromEntries(
      names.map((name, i) => {
        try {
          return [name, E.readUSD(initial[i])?.amountCents ?? null];
        } catch {
          return [name, "invalid"];
        }
      }),
    );
  trigger.focus({ preventScroll: true });
  itemized.open({ lang, existing, prices: original?.reading?.prices }, (prices) => {
    if (view !== original || book !== plan || setupRevision !== revision) return false;
    if (editor) {
      if (
        !dialog.open ||
        !dialog.contains(editor) ||
        fields(editor).some((field, i) => field.value !== initial[i])
      )
        return false;
    } else {
      if (dialog.open) return false;
      if (book) show(F.record("offer", book, ""));
      else quickRecord("offer", "");
    }
    const form = editor ?? dialog.querySelector("#modal");
    const affected = fields(form).filter((input) => Object.hasOwn(prices, input.name));
    if (!affected.length) return false;
    for (const input of affected) input.value = prices[input.name];
    for (const input of affected) input.dispatchEvent(new Event("input", { bubbles: true }));
    const first = !editor && view?.firstStops ? dialog.querySelector("#quick-stops") : affected[0];
    window.requestAnimationFrame(() => {
      if (!dialog.open || !dialog.contains(first)) return;
      first.focus({ preventScroll: true });
      first.scrollIntoView({ block: "center" });
    });
    return true;
  });
}
function reviewStops(form) {
  if (book || !view?.firstStops || view.intake || view.crew === "wall") return true;
  const value = new FormData(form).get("firstStops");
  const base = Opener.chosenBase(view.firstStops, value);
  if (!base) {
    const message = dialog.querySelector("#quick-stops-error");
    message.hidden = false;
    dialog.querySelector("#quick-stops").scrollIntoView({ block: "center" });
    message.focus({ preventScroll: true });
    return false;
  }
  view.base = base;
  view.firstStops.selected = value;
  return true;
}
// The inventory review binds its draft to the chosen route and dates.
// Resolve a partial setup before a resident starts entering or counting items.
function startList(which, room = "", confirmed = null, transfer = null) {
  if (transfer) transfer.ensureCurrent();
  const selected = book ?? confirmed;
  const { base, firstStops } = selected
    ? { base: selected, firstStops: null }
    : Opener.shortcut(readStart());
  const picks = which === "quickPicks";
  if (firstStops) {
    show({
      base,
      firstStops,
      openingList: which,
      transfer,
      room,
      title: picks ? "Count a room" : "Bring in a list",
      label: "Continue",
      body: html`<p>Check these details before you add your belongings.</p>`,
    });
    return;
  }
  const panel = transfer
    ? Roster.phone(base, transfer)
    : picks
      ? PickRoom.page(base, undefined, room)
      : Roster.entry(base);
  show(book ? panel : { ...panel, base, firstStops: null });
}
function quickRecord(action, kind) {
  const { base, firstStops } = Opener.shortcut(readStart());
  const sheet = F.record(action, base, kind, "");
  show({ ...sheet, base, firstStops });
}
function edit(fn) {
  const base = book ?? view?.base ?? currentStart();
  let result = {};
  const next = E.update(base, (b) => {
    result = fn(b) ?? {};
  });
  finishEdit(next, result);
}
function finishEdit(next, result) {
  const initial = !book;
  if (dialog.open) close();
  const different = result.page && result.page !== tab;
  if (result.page) tab = result.page;
  if (result.mode) mode = result.mode;
  copies.clear();
  if (initial) starter.clear();
  book = next;
  dirty = true;
  render({
    anchor:
      tab === "issues"
        ? incident.afterEdit(next, result.anchor, result.removedContact)
        : result.anchor,
    near: result.near,
    top: initial || different,
    focus: initial || different,
  });
  if (result.message) announce(result.message);
}
function publicPDF(filename, data) {
  if (!data) throw new Error("This build is missing a handout. Try Print blank checklist.");
  const bytes = Uint8Array.from(atob(data), (character) => character.charCodeAt(0));
  download(filename, bytes, "application/pdf");
}
function phoneGuide() {
  publicPDF(Urgent.phoneFile, packets?.phone);
}
function worksheet(id) {
  if (!["EN", "ES"].includes(id)) throw new Error("Choose English or Spanish.");
  publicPDF(`Homer Seattle - ${id}.pdf`, packets?.[id]);
}
function download(filename, contents, mime) {
  const blob = new Blob([contents], { type: mime });
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = filename;
  a.hidden = true;
  try {
    document.body.append(a);
    a.click();
  } finally {
    a.remove();
    setTimeout(() => URL.revokeObjectURL(url), 30000);
  }
}
// File language lives in this open tab alone. It never joins a plan,
// a password, an export or the downloaded file.
let fileLang = "en";
const verifiedCopies = new WeakSet();
let fileGeneration = 0;
const fileCommands = new WeakMap();
const fileText = (key) => FileWords.text(fileLang)(key);
function fileState() {
  return {
    active: !!book,
    dirty,
    pending: !!book && copies.pending(book),
    matched: !!book && verifiedCopies.has(book),
    demo: !!book?.demo,
    setup: setupPending(),
  };
}
function fileConfirmation(action) {
  const previous = book,
    revision = setupRevision,
    wasDirty = dirty;
  const receipt = !!book && copies.pending(book);
  return () => {
    if (
      previous !== book ||
      setupRevision !== revision ||
      dirty !== wasDirty ||
      receipt !== (!!book && copies.pending(book))
    )
      throw FileWords.failure("changedTab");
    action();
  };
}
function rememberFileButtons() {
  fileGeneration++;
  for (const element of dialog.querySelectorAll("button[data-act]"))
    fileCommands.set(element, { generation: fileGeneration, command: rentCommand(element) });
}
function currentFileButton(trigger) {
  const entry = fileCommands.get(trigger);
  return (
    !!entry &&
    !!view?.fileLang &&
    dialog.open &&
    entry.generation === fileGeneration &&
    entry.command === rentCommand(trigger) &&
    !inactiveControl(trigger) &&
    !document.querySelector("#truck-help").open &&
    !document.querySelector("#loss-help").open &&
    !document.querySelector("#quote-math").open
  );
}
function clearFileFields() {
  if (!view?.fileLang) return;
  for (const el of dialog.querySelectorAll('input[type="password"]')) el.value = "";
}
function useFileLanguage(next) {
  fileLang = FileWords.language(next);
  for (const label of root.querySelectorAll("[data-file-label]")) {
    label.lang = fileLang;
    label.textContent = fileText(label.dataset.fileLabel);
  }
  picker.lang = fileLang;
  picker.ariaLabel = fileText("open");
  updateDownloadReminder();
}
function fileLanguage() {
  if (!view?.fileLang || copies.busy) return;
  const next = fileLang === "es" ? "en" : "es";
  // Retain the input elements themselves. Don't read their values back
  // into script or put them in template markup during a language change.
  const fields = [...dialog.querySelectorAll('input[type="password"]')];
  const issue = view.fileIssue;
  const status = view.fileStatus;
  useFileLanguage(next);
  show(FileWords.translate(view, next));
  for (const field of fields) {
    const replacement = dialog.querySelector(`#${field.id}`);
    if (replacement && replacement !== field) replacement.replaceWith(field);
  }
  if (status) setCopyBusy(false, status);
  if (issue) problem(FileWords.failure(issue));
  else dialog.querySelector('[data-act="fileLanguage"]').focus();
}
function save() {
  if (book) show(Copies.save(book, copies.pending(book), Locked.available(), fileLang));
}
function updateDownloadReminder() {
  const target = root.querySelector("#download-review");
  if (!target) return;
  target.hidden = !copies.pending(book);
  if (target.hidden) target.replaceChildren();
  else U.mount(target, Copies.reminder(fileLang));
}
function setCopyBusy(busy, status = "") {
  if (view?.fileLang) view.fileStatus = status;
  const note = dialog.querySelector("#copy-status");
  if (note) note.textContent = status ? fileText(status) : "";
  for (const control of dialog.querySelectorAll(
    'input[type="password"],[data-act="copyNext"],[data-act="verifyDownload"],[data-act="plainCopy"],[data-act="fileLanguage"]',
  ))
    control.disabled = busy;
}
function forgetPassword() {
  if (view?.copy === "check" && copies.busy) {
    // Another task is now in front. Keep the outstanding download
    // pending. Returning should never count as verification.
    copies.cancel();
    setCopyBusy(false, "retryCheck");
    return;
  }
  if (!["protect", "unlock"].includes(view?.copy)) return;
  const hadInput = Copies.takePassword(dialog).some(Boolean);
  if (!hadInput && !copies.busy) return;
  copies.cancel();
  setCopyBusy(false, "againToContinue");
}
function offerCopy(incoming, protectedCopy) {
  const confirm = fileConfirmation(() => {
    begin(incoming, { saved: true, message: fileText("opened") });
    notice.lang = fileLang;
  });
  show(FileView.preview(incoming, protectedCopy, book, fileState(), confirm, fileLang));
}
async function advanceCopy() {
  if (!view?.copy || !view.label || copies.busy) return;
  const previous = view;
  try {
    await submitCopy();
  } catch (error) {
    if (view === previous) problem(error);
  }
}
editorEvent("keydown", (event) => {
  if (
    view?.space &&
    event.target.id === "space-find" &&
    event.key === "Enter" &&
    !event.isComposing
  ) {
    event.preventDefault();
    if (!event.repeat && spaceCurrent(event.target))
      takeSpace("spaceSearch", "", event.target.value);
    return;
  }
  // WebKit can consume Escape inside a search field before native dialog cancel.
  // Give composing input (such as an IME's candidate list) the first chance.
  if (
    view?.offerSearch &&
    event.key === "Escape" &&
    !event.isComposing &&
    !event.defaultPrevented
  ) {
    event.preventDefault();
    dismiss();
    return;
  }
  if (!view?.copy || event.key !== "Enter" || event.target.type !== "password" || event.isComposing)
    return;
  event.preventDefault();
  if (
    event.repeat ||
    copies.busy ||
    !dialog.open ||
    inactiveControl(event.target) ||
    (event.target !== dialog.querySelector("#copyPass") &&
      event.target !== dialog.querySelector("#copyAgain"))
  )
    return;
  if (view.copy === "protect" && event.target.id === "copyPass") {
    dialog.querySelector("#copyAgain").focus();
    return;
  }
  return advanceCopy();
});
async function submitCopy() {
  const previous = view,
    current = book;
  if (copies.busy) return;
  previous.fileIssue = null;
  if (previous.copy === "preview" || previous.copy === "reset" || previous.copy === "list")
    return previous.confirm();
  if (previous.copy === "plain" || previous.copy === "ready") {
    const check = copies.request(current, previous, download);
    dirty = true;
    updateDownloadReminder();
    const saveButton = root.querySelector('[data-act="save"]');
    if (saveButton && !saveButton.querySelector(".sr")) {
      const label = document.createElement("span");
      label.className = "sr";
      label.lang = fileLang;
      label.textContent = ` · ${fileText("pending")}`;
      saveButton.append(label);
    }
    show(check);
    return;
  }
  const opening = previous.copy === "unlock";
  if (!opening && previous.copy !== "protect") return;
  const phone = opening && previous.input.phoneList;
  const [value, repeat] = Copies.takePassword(dialog);
  if (phone) previous.ensureCurrent();
  dialog.querySelector(".error").hidden = true;
  setCopyBusy(true, opening ? "unlocking" : "protecting");
  try {
    const result = await copies.run(() =>
      phone
        ? Locked.unlockList(previous.input, value)
        : opening
          ? Locked.unlock(previous.input, value)
          : Copies.prepare(current, value, repeat, fileLang),
    );
    if (!result || view !== previous || book !== current) return;
    if (phone) {
      const { ensureCurrent } = previous;
      ensureCurrent();
      const confirm = () => startList("list", "", null, { rows: result, ensureCurrent });
      show(Copies.inventory(result, current, confirm, fileLang));
    } else if (opening) offerCopy(result, true);
    else show(result);
  } finally {
    if (view === previous && !copies.busy) setCopyBusy(false);
  }
}
editorEvent("focusin", ({ target }) => {
  if (
    view?.claim?.stage === "line" &&
    view.claim.editing?.source === null &&
    (target.name === "missing" || target.name === "damaged") &&
    target.value === "0"
  )
    target.select();
});
function directoryInput(event) {
  if (view?.verify && event.target.id === "listing-paste") {
    Verify.handlePaste(view.verify, event, dialog);
    return true;
  }
  if (!view?.registry || event.target.id !== "directory-input") return false;
  if (view.registry.book !== book) event.preventDefault();
  else ListedView.paste(view.registry, dialog, event);
  return true;
}
editorEvent("beforeinput", directoryInput);
editorEvent("drop", (event) => {
  if (directoryInput(event)) return;
  if (view?.weight) return WeightView.paste(view.weight, event, dialog);
  if (view?.claim) ClaimView.paste(view.claim, dialog, event);
});
editorEvent("paste", (event) => {
  if (directoryInput(event)) return;
  if (view?.weight) return WeightView.paste(view.weight, event, dialog);
  if (view?.claim) return ClaimView.paste(view.claim, dialog, event);
  if (view?.verify) return Verify.handlePaste(view.verify, event);
  if (event.target.type !== "password") return;
  if (/[\p{Cc}\p{Zl}\p{Zp}]/u.test(event.clipboardData?.getData("text/plain") ?? "")) {
    event.preventDefault();
    problem(new Error("Enter the password on one line. Check for a line break at the end."));
  }
});
editorEvent("change", async (event) => {
  if (view?.cleanout) {
    view.cleanout = CleanView.calendar(dialog, view.cleanout, event.target);
    return;
  }
  if (
    view?.copy !== "check" ||
    !dialog.open ||
    event.target.id !== "verify-copy" ||
    copies.busy ||
    event.target !== dialog.querySelector("#verify-copy")
  )
    return;
  const file = event.target.files[0],
    previous = view,
    current = book;
  event.target.value = "";
  if (!file) return;
  dialog.querySelector(".error").hidden = true;
  previous.fileIssue = null;
  setCopyBusy(true, "checking");
  try {
    const result = await copies.verify(current, file, fileLang);
    if (!result || view !== previous || book !== current) return;
    copies.clear();
    dirty = false;
    verifiedCopies.add(current);
    updateDownloadReminder();
    root.querySelector('[data-act="save"] .sr')?.remove();
    show(result);
  } catch (error) {
    if (view === previous) problem(error);
  } finally {
    if (view === previous && !copies.busy) setCopyBusy(false);
  }
});
function pick() {
  if (dialog.open && !view?.fileLang) return;
  openAttempt++;
  if (dialog.open) close();
  picker.value = "";
  picker.click();
}
picker.addEventListener("change", async () => {
  const file = picker.files[0],
    attempt = openAttempt,
    revision = setupRevision,
    previous = book;
  if (!file) return;
  try {
    if (!file.size || file.size > Locked.LIMIT)
      throw new Error("Choose a complete Seattle copy. The move inside can be up to 3 MB.");
    let bytes;
    try {
      bytes = await file.arrayBuffer();
    } catch {
      throw new Error("Couldn’t read the file. Choose a local download.");
    }
    if (bytes.byteLength !== file.size)
      throw new Error("The file changed while opening. Choose it again.");
    if (attempt !== openAttempt) return;
    if (
      previous !== book ||
      revision !== setupRevision ||
      help.active ||
      dialog.open ||
      document.querySelector("#truck-help").open ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open
    ) {
      announce(fileText("retryOpen"), true);
      notice.lang = fileLang;
      return;
    }
    const input = Locked.inspect(bytes);
    if (input.locked) {
      const sheet = Copies.unlock(input, Locked.available(), fileLang, book);
      if (input.phoneList) sheet.ensureCurrent = fileConfirmation(() => {});
      show(sheet);
    } else offerCopy(input.plain, false);
  } catch (error) {
    if (
      attempt === openAttempt &&
      previous === book &&
      revision === setupRevision &&
      !dialog.open &&
      !urgent.active &&
      !help.active
    ) {
      problem(new Error(fileText(FileWords.issue(error, "format"))));
      const alert = root.querySelector(".error");
      if (alert) alert.lang = fileLang;
      notice.lang = fileLang;
    }
  } finally {
    if (attempt === openAttempt) picker.value = "";
  }
});

function reset() {
  if (!book) return;
  const confirm = fileConfirmation(() => {
    close();
    copies.clear();
    book = null;
    chronological = false;
    comparing = null;
    dirty = false;
    tab = "plan";
    mode = "pickup";
    // A real move consumes the setup. Trying an example holds it aside.
    render({ top: true, focus: true });
  });
  show(FileView.reset(fileState(), confirm, fileLang));
}
function files() {
  if (book) show(FileView.library(fileState(), fileLang));
}
function exportCalendar() {
  const panel = Cal.panel(book);
  show({
    ...panel,
    confirm(fields) {
      download(
        "Homer-calendar.ics",
        Cal.file(book, panel.calendar, fields),
        "text/calendar;charset=utf-8",
      );
      close();
      announce("Calendar download requested.");
    },
  });
}
function print(key, data) {
  if (key !== "blank" && !book) throw new Error("Open a move before printing its records.");
  if (key === "costs" && !data) {
    show({
      printReview: key,
      title: "Print working options?",
      label: "Print costs",
      body: html`<p>This private worksheet shows option names, rates, linked companies and amounts, questions and reported payments on the linked offers. Keep the printout somewhere safe.</p>`,
      confirm() {
        close();
        print(key, true);
      },
    });
    return;
  }
  if (["truck", "money", "movers", "plan"].includes(key) && !data) {
    const labels = {
      truck: "Truck checklist",
      money: "Ledger",
      movers: "Offer comparison",
      plan: "Move plan",
    };
    const note = {
      truck: "truck notes and delivery details",
      money: "ledger notes",
      movers: "free-text offer terms",
      plan: "personal reminder descriptions",
    };
    show({
      printReview: key,
      title: labels[key],
      label: "Print",
      body: html`<p>Keep the printout private. Leave optional details out of a copy for someone else.</p>
        ${key === "truck" ? U.check("names", "Include room and piece names and box contents", false) : null}
        ${key === "truck" && book.planning?.stickers.length ? U.check("stickers", "Include mover sticker numbers", false) : null}
        ${key === "money" && book.entries.some((n) => n.kind === "extra_requested") ? U.check("requestStatus", "Include each extra request’s status", false) : null}
        ${U.check("notes", `Include ${note[key]}`, false)}
        <p class="caption">${key === "truck" ? "The checklist shows tags and status by default." : "The printout includes relevant dates and move details."}</p>`,
      confirm(fd) {
        const selection = {
          notes: fd.has("notes"),
          requestStatus: key === "money" && fd.has("requestStatus"),
          names: fd.has("names"),
          stickers: fd.has("stickers"),
        };
        close();
        print(key, selection);
      },
    });
    return;
  }
  if (key === "labels" && !data) {
    if (!book.items.some((i) => i.disposition === "move"))
      throw new Error("Add a moving piece before printing labels.");
    show({
      printReview: key,
      title: "What goes on the label?",
      labelReview: true,
      label: "Print labels",
      body: html`
      <p>Labels show your tag number, a room code, the group count and any fragile mark. The room code matches the helper checklist. Check old labels if you change tags or rooms.</p>
      ${U.check("detail", "Add room names and contents where available", false)}
      <p class="caption">Anyone can read a label. Some details stay hidden automatically. Turn off print headers and footers to hide the file path.</p>`,
      confirm(fd) {
        const choice = fd.has("detail") ? "detail" : "private";
        close();
        print("labels", choice);
      },
    });
    return;
  }
  if (key === "draft" && (!dialog.open || !view || !dialog.querySelector("#f-draft")))
    throw new Error("Open the draft and review it before printing.");
  if (key === "draft") view?.verifyDraft?.(book);
  if (key === "draft") data = E.shareText(dialog.querySelector("#f-draft").value);
  else if (dialog.open) close();
  sendToPrinter(P.paper(book, key, data));
}
window.addEventListener("beforeprint", () => {
  reference.hide();
  if (photo.active) {
    photo.clear("hidden");
    printOutput.reset();
    return U.mount(printer, P.paper(null, "blank", { shortcut: true }));
  }
  const requested = printOutput.before(book, view);
  if (help.active || helpDialog.open) return U.mount(printer, P.paper(null, "blank"));
  const page = urgent.forPrint();
  if (page) U.mount(printer, page);
  else if (document.querySelector("#quote-math").open || document.querySelector("#loss-help").open)
    U.mount(printer, P.paper(null, "blank"));
  else if (view?.paymentPath) {
    PayPanel.clearText(dialog);
    U.mount(printer, PayPanel.paper(view.paymentPath.lang));
  } else if (view?.housing) U.mount(printer, HousingView.paper());
  else if (view?.weight) U.mount(printer, WeightView.paper(view.weight, book, dialog));
  else if (view?.claim) U.mount(printer, ClaimView.paper(view.claim, book, dialog));
  else if (view?.briefing) U.mount(printer, Handout.paper(view.briefing, book));
  else if (view?.labelReview && book) U.mount(printer, Handout.labels(book, false));
  else if (view?.mail) U.mount(printer, MailView.paper(view.mail.lang));
  else if (view?.night) U.mount(printer, NightView.paper(view.night.lang));
  else if (view?.packingCheck) U.mount(printer, PackView.paper(view.packingCheck.lang));
  else if (view?.cleanout) U.mount(printer, CleanView.paper(view.cleanout));
  else if (view?.deposit) U.mount(printer, requested ?? Urgent.paper(view.deposit.lang));
  else if (view?.visit) U.mount(printer, requested ?? Urgent.paper(view.visit.lang));
  else if (view?.arrival) U.mount(printer, Urgent.paper(view.arrival.lang));
  else if (requested) U.mount(printer, requested);
  else if (view?.services)
    U.mount(printer, Utilities.paper(view, new FormData(dialog.querySelector("#modal"))));
  else if (view?.transfer || view?.draft?.phone || (view?.copy && fileLang === "es"))
    U.mount(printer, Copies.publicPrint(fileLang));
  else if (view?.copy) U.mount(printer, Copies.publicPrint());
  // Neither an unrelated editor nor a saved household is a request for
  // the itinerary. A plain keyboard command prints a blank checklist.
  else U.mount(printer, P.paper(null, "blank", { shortcut: true }));
});
window.addEventListener("afterprint", () => printOutput.reset());

function beginPhoto(trigger) {
  const screen = view;
  const target = book ?? screen?.base;
  const form = trigger?.form;
  const available = () =>
    !!(
      target &&
      screen?.picks &&
      screen === view &&
      target === (book ?? view.base) &&
      !urgent.active &&
      !help.active &&
      dialog.open &&
      form &&
      dialog.querySelector("#modal") === form &&
      form.querySelector('[data-act="pickPhoto"]') === trigger &&
      dialog.contains(trigger) &&
      !inactiveControl(trigger) &&
      !document.querySelector("#loss-help").open &&
      !document.querySelector("#quote-math").open
    );
  if (!available() || document.hidden || photo.active) return;
  const fields = new FormData(form);
  const before = JSON.stringify([...fields]);
  const d = PickRoom.read(screen.picks, fields);
  trigger.focus({ preventScroll: true });
  photo.open(document, d, {
    book: () => (available() && JSON.stringify([...new FormData(form)]) === before ? target : null),
    finished(reason, added) {
      if (reason === "replace" || screen !== view || !dialog.open || !dialog.contains(form)) return;
      if (reason === "confirmed") {
        formChanged = true;
        PickRoom.photoResult(d, form, added);
      } else if (reason === "hidden") PickRoom.photoResult(d, form);
      else if (reason === "help") {
        printer.replaceChildren();
        trigger.focus({ preventScroll: true });
        urgent.open(d.lang, true, "");
      }
    },
  });
}
function activeListForm(form) {
  return (
    !!form &&
    dialog.open &&
    !document.hidden &&
    dialog.querySelector("#modal") === form &&
    !inactiveControl(form) &&
    !document.querySelector("#loss-help").open &&
    !document.querySelector("#quote-math").open
  );
}
function presentList(draft, line) {
  show(Roster.page(book ?? view.base, draft));
  const target = line ? `review-line-${line}` : "list-total";
  scrollToId(document.getElementById(target) ? target : "list-total");
}
function listBusy(busy, message) {
  dialog.querySelector("#list-status").textContent = message;
  dialog.querySelector('button[type="submit"]').disabled = busy;
}
function fillList(field, source) {
  field.form.elements.namedItem("format").value = source.format;
  field.value = source.lines;
  field.dispatchEvent(new Event("input", { bubbles: true }));
  listBusy(false, "Check the source, then choose Review list. Nothing has been added.");
  field.focus();
}
function replaceList(field) {
  return (
    !field.value.trim() ||
    window.confirm("Replace the current source text? Your saved pieces stay as they are.")
  );
}
editorEvent("change", async (event) => {
  if (view?.countSheet && event.target.id === "bid-file") {
    const form = event.target.form,
      current = view;
    const file = event.target.files[0];
    event.target.value = "";
    const area = form.elements.pasted;
    if (!file || !replaceList(area)) return;
    const note = form.querySelector("#list-message");
    note.textContent = "Reading this file on your device…";
    try {
      if (file.size > 100000)
        throw new Error("Use up to 100,000 bytes. Split a longer list into sections.");
      const data = await listFile.read(file);
      if (!data || current !== view || view.bidReview || !dialog.contains(area)) return;
      area.value = data.lines;
      formChanged = true;
      note.textContent = "Check this source, then choose Review lines.";
      area.focus();
    } catch (e) {
      if (current === view && dialog.contains(area)) Match.explain(form, e);
    }
    return;
  }
  if (view?.roster !== "entry" || event.target.id !== "list-file") return;
  const descriptor = view;
  const file = event.target.files[0];
  event.target.value = "";
  const field = dialog.querySelector("#f-lines");
  if (!file || !replaceList(field)) return;
  dialog.querySelector(".error").hidden = true;
  listBusy(true, "Reading the selected text on this device…");
  try {
    const data = await listFile.read(file);
    if (!data || view !== descriptor || !dialog.contains(field)) return;
    fillList(field, data);
  } catch (error) {
    if (view !== descriptor || !dialog.contains(field)) return;
    listBusy(false, "The previous text is unchanged.");
    problem(error);
  }
});
function crewAction(name, extra = "", form = null) {
  const fd = form ? new FormData(form) : null;
  if (!book && ["work", "drive", "earlier"].includes(name) && !reviewStops(form)) return;
  const setup = !book && name === "start" ? Opener.shortcut(readStart()) : null;
  const result = Clock.step(book, view, name, extra, fd, new Date(), setup);
  if (result.print) {
    sendToPrinter(result.print);
    return;
  }
  if (result.next) {
    const initial = !book;
    copies.clear();
    if (initial) {
      starter.clear();
      tab = "truck";
      mode = "pickup";
    }
    book = result.next;
    dirty = true;
    if (!result.panel) close();
    render({ top: initial, focus: !result.panel });
  }
  if (result.panel) {
    if (setup?.firstStops) result.panel.firstStops = setup.firstStops;
    show(result.panel);
  }
  if (name === "mark") announce("Time saved in this tab.");
}

function spaceCurrent(el) {
  return (
    !urgent.active &&
    !help.active &&
    !document.querySelector("#loss-help").open &&
    !document.querySelector("#quote-math").open &&
    !inactiveControl(el) &&
    spaceControls.current(dialog.open ? dialog : root, book, view, el)
  );
}
function takeSpace(act, id, value) {
  if (act === "spaceStart") {
    if (tab === "items" && !dialog.open) show(SpaceView.panel(book));
    return;
  }
  const screen = view?.space;
  if (!screen?.trial || !dialog.open) return;
  if (act === "spaceSave") {
    if (screen.more || !screen.trial.ready) return;
    const summary = screen.trial.summary;
    const next = screen.trial.save(book);
    finishEdit(next, { page: "items", anchor: "space-link" });
    show(SpaceView.saved(book, summary));
    return;
  }
  const next = SpaceView.advance(book, screen, act, id, value);
  if (next) show(next);
}
function compareThree(choice, parent = null, focusLetter = null) {
  if (!Three.current(book, choice)) {
    close();
    announce("The offers changed. Open the comparison again from Movers.", true);
    return;
  }
  const descriptor = ThreeView.panel(book, choice, parent);
  show({ ...descriptor, focusLetter });
}
function compareOffers(selected, focus = null, returnTrio = view?.returnTrio) {
  const descriptor = BidView.panel(book, selected, returnTrio?.choice);
  show({ ...descriptor, returnTrio });
  comparing = descriptor.bidChoice;
  if (focus) {
    const element = dialog.querySelector(focus);
    element?.focus({ preventScroll: true });
    const status = dialog.querySelector("#bid-status");
    status.textContent = `Comparison updated. A is offer #${book.offers.findIndex((o) => o.id === comparing.a) + 1}. B is offer #${book.offers.findIndex((o) => o.id === comparing.b) + 1}.`;
  }
}
editorEvent("change", (event) => {
  if (view?.night || view?.mail || view?.paymentPath) return;
  const select = event.target;
  if (view?.space || spaceControls.issued(select)) {
    if (!dialog.open || !spaceCurrent(select) || !view?.space?.trial) return;
    if (select.name === "spaceHome") takeSpace("spaceHome", "", select.value);
    else {
      const tag = /^spacePlan-([0-9]+)$/.exec(select.name)?.[1];
      if (tag) takeSpace("spacePlan", tag, select.value);
    }
    return;
  }
  if (view?.trio || (view?.returnTrio && view.bidChoice) || threeControls.issued(select)) {
    if (
      !dialog.open ||
      !threeControls.current(dialog, book, view, select) ||
      inactiveControl(select) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open
    )
      return;
    if (view.trio) {
      const letter = /^three([ABC])$/.exec(select.name)?.[1];
      if (!letter) return;
      const next = Three.replace(book, view.trio.choice, letter, select.value);
      if (!next) {
        select.value = view.trio.choice.ids[Three.letters.indexOf(letter)];
        problem(new Error("Choose three different offers that are still in your list."));
        return;
      }
      compareThree(next, view.trio.parent, letter);
      return;
    }
  }
  if (!view?.bidChoice || !["bidA", "bidB"].includes(select.name)) return;
  const key = select.name === "bidA" ? "a" : "b";
  try {
    compareOffers({ ...view.bidChoice, [key]: select.value }, `#f-${select.name}`);
  } catch (error) {
    select.value = view.bidChoice[key];
    problem(error);
  }
});
function showLookup(d, backCheck = null) {
  const label = backCheck ? Pack.text(d.lang).t("back") : null;
  show({ ...CleanView.sheet(d, Clean.seattleDay(), label), backCheck });
}
// Only the two in-memory worksheets use these controls. Never pass
// a cost option ID, a saved line or the help query into a language edit.
function correction(entry) {
  const form = dialog.querySelector("#modal");
  const control = entry && form.elements.namedItem(entry);
  view.correct = control?.form === form && !inactiveControl(control) ? control : null;
  dialog.querySelector('[data-act="correctSheet"]').hidden = !view.correct;
}
function calculateWorksheet(fd) {
  correction();
  const id = view.drive ? "drive-result" : "rate-result";
  const output = dialog.querySelector(`#${id}`);
  output.replaceChildren();
  dialog.querySelector(".error").hidden = true;
  view.calculated = true;
  const content = view.drive ? Drive.result(fd, view.worksheet) : Y.priceResult(fd, view.worksheet);
  U.mount(output, content);
  scrollToId(id);
}
function redrawWorksheet(trigger, clear) {
  if (
    !view?.worksheet ||
    !view.temporary ||
    !dialog.open ||
    trigger.form !== dialog.querySelector("#modal") ||
    trigger !==
      dialog.querySelector(clear ? '[data-act="clearSheet"]' : '[data-act="sheetLanguage"]') ||
    inactiveControl(trigger)
  )
    return;
  const old = view.worksheet;
  const lang = clear ? old : old === "es" ? "en" : "es";
  const fd = clear ? null : new FormData(trigger.form);
  const expanded = !!fd && dialog.querySelector("#rate-questions")?.open;
  const active = view.calculated;
  show(view.drive ? Drive.form(lang, fd) : Y.worksheet(book, lang, fd));
  if (expanded) dialog.querySelector("#rate-questions").open = true;
  if (fd && active) calculateWorksheet(fd);
  else if (!clear) dialog.querySelector('[data-act="sheetLanguage"]').focus();
}

function action(name, id, extra, trigger) {
  if (help.active) return;
  if (name.startsWith("space")) {
    const value = name === "spaceSearch" ? dialog.querySelector("#space-find").value : "";
    return takeSpace(name, id, value);
  }
  switch (name) {
    case "agencyOpen": {
      const next = AgencyView.open(book, id);
      if (!next) return;
      lookupTrigger = trigger;
      printer.replaceChildren();
      show(next);
      break;
    }
    case "agencyLanguage":
    case "agencyFigures":
    case "agencyClear": {
      if (!view?.agency) return;
      const next = AgencyView.advance(view.agency, name);
      if (next) show(next);
      break;
    }
    case "findHelp": {
      if (!canSearch(trigger)) return;
      // An outstanding copy picker must not open over the search.
      cancelOpen();
      printer.replaceChildren();
      const context = !book
        ? null
        : book.demo
          ? "demo"
          : book.stage === "closed"
            ? "closed"
            : "uses";
      reference.hide();
      help.open(trigger, id, context);
      return;
    }
    case "findOffer":
      if (!book || tab !== "movers" || dialog.open || !root.contains(trigger)) return;
      lookupTrigger = trigger;
      printer.replaceChildren();
      show(OfferDesk.sheet(book));
      return;
    case "clearOfferSearch":
      if (view?.offerSearch && dialog.open && dialog.contains(trigger))
        OfferDesk.refresh(dialog, book, view.offerSearch, true);
      return;
    case "openOffer": {
      if (!view?.offerSearch || !dialog.open || !dialog.contains(trigger)) return;
      const anchor = OfferDesk.destination(
        book,
        view.offerSearch,
        id,
        extra,
        dialog.querySelector("#offer-query").value,
      );
      if (!anchor || !document.getElementById(anchor))
        throw new Error("The offers changed. Close this search and try again.");
      close();
      scrollToId(anchor);
      return;
    }
    case "concern": {
      if (
        !book ||
        !(dialog.open
          ? (view?.paymentHelp || view?.trio) && dialog.contains(trigger)
          : root.contains(trigger))
      )
        return;
      const review = B.evidence(book, id, extra);
      if (!dialog.open) lookupTrigger = trigger;
      printer.replaceChildren();
      show({ ...review, returnTrio: view?.trio });
      return;
    }
    case "concernCheck":
    case "concernOffer":
    case "concernLater":
    case "concernLead": {
      if (!book || !view?.concern || !dialog.open || !dialog.contains(trigger)) return;
      const { contextId, key } = view.concern;
      const { offerId, subject, leadIds } = B.evidence(book, contextId, key).concern;
      if (name === "concernCheck") {
        if (!subject) return;
        const form = F.record("check", book, offerId, subject);
        // Preserve the return point on the plan, truck or ledger. A revised
        // offer with another firm can never take ownership of this check.
        show({
          ...form,
          recheck: true,
          returnTrio: view.returnTrio,
          apply(n, fd) {
            B.evidence(n, contextId, key);
            const result = form.apply(n, fd);
            if (tab === "plan") result.anchor = "next-move";
            if (tab === "money" || tab === "truck") result.anchor = "at-handoff";
            return result;
          },
        });
        return;
      }
      const lead = name === "concernLead";
      if (lead && !leadIds.includes(id)) return;
      close();
      tab = lead ? "companies" : "movers";
      render({
        anchor: lead ? `company-${id}` : `offer-${name === "concernLater" ? contextId : offerId}`,
      });
      return;
    }
    case "weight":
      if (!dialog.open && root.contains(trigger)) {
        lookupTrigger = trigger;
        printer.replaceChildren();
        show(WeightView.start(book, id, extra));
      }
      return;
    case "weightStep": {
      const s = view?.weight;
      if (!s || !dialog.open || !dialog.contains(trigger)) return;
      printer.replaceChildren();
      if (id === "copy" || id === "print") {
        if (s.stage !== "question" || !WeightView.visible(s, book, dialog)) {
          WeightView.error(s, dialog, { reason: "reviewFirst" });
          return;
        }
        if (id === "copy") {
          void WeightView.clipboard(s, () => book, dialog, trigger, globalThis.navigator);
          return;
        }
        try {
          sendToPrinter(WeightView.paper(s, book, dialog));
        } catch {
          WeightView.error(s, dialog, { reason: "printFailed" });
        }
        return;
      }
      const body = dialog.querySelector(".sheet-body"),
        position = body.scrollTop / Math.max(1, body.scrollHeight - body.clientHeight);
      const result = WeightView.submit(s, book, id, extra, dialog, (msg) => window.confirm(msg));
      if (result.next) {
        finishEdit(result.next, result);
        return;
      }
      if (result.redraw) {
        show(WeightView.sheet(s, book));
        if (result.restore) {
          const fresh = dialog.querySelector(".sheet-body");
          fresh.scrollTop = position * (fresh.scrollHeight - fresh.clientHeight);
        }
        if (result.field) dialog.querySelector(`#f-${result.field}`)?.focus();
      }
      if (result.issue) WeightView.error(s, dialog, result.issue);
      formChanged = WeightFlow.changed(s);
      return;
    }
    case "claim":
      if (!dialog.open && root.contains(trigger)) {
        lookupTrigger = trigger;
        printer.replaceChildren();
        show(ClaimView.start(book, id, extra));
      }
      return;
    case "claimStep": {
      const s = view?.claim;
      if (!s || !dialog.open || !dialog.contains(trigger)) return;
      printer.replaceChildren();
      if (id === "copy" || id === "print") {
        if (!ClaimView.visibleCopy(s, book, dialog)) {
          ClaimView.error(s, dialog, { reason: "reviewFirst" });
          return;
        }
        if (id === "copy") {
          void ClaimView.clipboard(s, () => book, dialog, trigger, globalThis.navigator);
          return;
        }
        try {
          sendToPrinter(ClaimView.paper(s, book, dialog));
        } catch {
          ClaimView.error(s, dialog, { reason: "printFailed" });
        }
        return;
      }
      const body = dialog.querySelector(".sheet-body");
      const ratio = body.scrollTop / Math.max(1, body.scrollHeight - body.clientHeight);
      const result = ClaimView.change(s, book, id, extra, (message) => window.confirm(message));
      if (result.issue) ClaimView.error(s, dialog, result.issue);
      if (result.redraw) {
        show(ClaimView.sheet(s, book));
        if (result.restore) {
          const nextBody = dialog.querySelector(".sheet-body");
          nextBody.scrollTop = ratio * (nextBody.scrollHeight - nextBody.clientHeight);
        }
        if (result.field) dialog.querySelector(`#f-${result.field}`)?.focus();
      }
      return;
    }
    case "briefing":
      if (book && !dialog.open && root.contains(trigger)) {
        lookupTrigger = trigger;
        printer.replaceChildren();
        show(Handout.sheet(Handout.start(book), book));
      }
      return;
    case "briefCopy":
      if (view?.briefing)
        void Handout.clipboard(view.briefing, book, dialog, trigger, globalThis.navigator);
      return;
    case "briefLanguage":
    case "briefPreview":
    case "briefEdit":
    case "briefPrint": {
      const s = view?.briefing;
      if (!s || !dialog.open || !dialog.contains(trigger)) return;
      if (!s.same(book)) {
        printer.replaceChildren();
        show(Handout.sheet(s, book));
        return;
      }
      const body = dialog.querySelector(".sheet-body");
      if (name === "briefPrint") {
        if (!s.preview || !Handout.copy(s, book)) return;
        sendToPrinter(Handout.paper(s, book));
        return;
      }
      const top = body.scrollTop,
        height = body.scrollHeight - body.clientHeight;
      const ratio = height > 0 ? top / height : 0;
      if (name === "briefLanguage") s.lang = s.lang === "en" ? "es" : "en";
      if (name === "briefPreview") {
        if (!Handout.copy(s, book)) return;
        s.resume = top;
        s.preview = true;
      }
      if (name === "briefEdit") s.preview = false;
      show(Handout.sheet(s, book));
      const next = dialog.querySelector(".sheet-body");
      if (name === "briefEdit") {
        next.scrollTop = s.resume ?? 0;
        dialog.querySelector('[data-act="briefPreview"]')?.focus({ preventScroll: true });
      } else if (name === "briefLanguage") {
        next.scrollTop = ratio * (next.scrollHeight - next.clientHeight);
        dialog.querySelector('[data-act="briefLanguage"]').focus({ preventScroll: true });
      }
      return;
    }
    case "packReview":
      if (!dialog.open) {
        lookupTrigger = trigger;
        show(PackView.sheet(book, id, extra));
      }
      return;
    case "packLanguage": {
      const state = view?.packingCheck;
      if (state && dialog.open && dialog.contains(trigger)) {
        const before = PackView.position(dialog, state);
        show(PackView.sheet(book, state.lang === "es" ? "en" : "es", state.id));
        PackView.restore(dialog, before, false);
      }
      return;
    }
    case "packPrint":
      if (!view?.packingCheck || !dialog.open || !dialog.contains(trigger)) return;
      sendToPrinter(PackView.paper(view.packingCheck.lang));
      return;
    case "rentHelp": {
      if (
        !trigger ||
        dialog.open ||
        !root.contains(trigger) ||
        inactiveControl(trigger) ||
        !["en", "es"].includes(id) ||
        document.querySelector("#truck-help").open ||
        document.querySelector("#loss-help").open ||
        document.querySelector("#quote-math").open
      )
        return;
      // A public topic selected in Find help uses that button for the
      // return target. Direct links can only start their own directory.
      if (
        !canSearch(trigger) &&
        (trigger.dataset.act !== "rentHelp" || trigger.dataset.id !== id || extra)
      )
        return;
      cancelOpen();
      lookupTrigger = trigger;
      printer.replaceChildren();
      show(HousingView.sheet(id, extra));
      return;
    }
    case "rentPage": {
      if (!view?.housing || !validRentControl(trigger)) return;
      if (id === "download") {
        const status = dialog.querySelector("#rent-saved");
        const ready = !!packets?.renter;
        try {
          if (ready) publicPDF(HousingView.sheetName, packets.renter);
          if (status) status.textContent = HousingView.downloadNotice(view.housing.lang, ready);
        } catch {
          if (status) status.textContent = HousingView.downloadNotice(view.housing.lang, false);
        }
        return;
      }
      if (id === "paper") {
        sendToPrinter(HousingView.paper());
        return;
      }
      const last = view.housing.topic;
      const next = HousingView.next(view.housing, id, extra);
      if (!next) return;
      show(next);
      if (id === "all" && last)
        dialog
          .querySelector(`[data-act="rentPage"][data-id="open"][data-extra="${last}"]`)
          ?.focus();
      return;
    }
    case "cleanStart":
      if (!dialog.open) {
        lookupTrigger = trigger;
        showLookup(Clean.start(id));
      } else if (view?.packingCheck && dialog.contains(trigger)) {
        showLookup(
          Clean.start(view.packingCheck.lang),
          PackView.position(dialog, view.packingCheck),
        );
      }
      break;
    case "clean": {
      const screen = view;
      if (!screen?.cleanout || !dialog.open || !trigger || !dialog.contains(trigger)) return;
      if (id === "print" && screen.cleanout.show) {
        sendToPrinter(CleanView.paper(screen.cleanout));
        return;
      }
      screen.cleanout = CleanView.operate(dialog, screen.cleanout, id, extra, trigger, (next) =>
        showLookup(next, screen.backCheck),
      );
      return;
    }
    case "depositHome":
      if (!dialog.open) show(DepositView.start(id));
      break;
    case "depositPage": {
      if (!view?.deposit) return;
      if (id === "print") {
        const paper = DepositView.paper(view, dialog);
        if (paper) sendToPrinter(paper);
        return;
      }
      const next = view.deposit.turn(id, extra, (message) => window.confirm(message));
      if (next !== null) showDeposit(next);
      break;
    }
    case "walkHome":
      if (!dialog.open) show(RoomView.start(book, id));
      break;
    case "visit": {
      const session = view?.visit;
      if (!session) return;
      if (id === "deposit") {
        if (RoomView.hasDeposit(session))
          show({ ...DepositView.start(session.lang), depositBack: session });
        return;
      }
      if (id === "print") {
        if (session.step !== "report") return;
        // Print only this exact preview. A keyboard shortcut, even with
        // the preview open, has no access to the resident's descriptions.
        sendToPrinter(RoomView.paper(session, book));
        break;
      }
      const result = session.turn(id, extra, book, (message) => window.confirm(message));
      if (!result) return;
      if (result.next) finishEdit(result.next, { anchor: "rental-entry" });
      show(RoomView.page(result.visit ?? session));
      if (result.focus) scrollToId(`part-${result.focus}`);
      else if (id === "condition") scrollToId(`saw-${extra}`);
      break;
    }
    case "checkTruck":
      if (!dialog.open) show(AtDoor.start(book));
      break;
    case "arrivalReset":
    case "arrivalBack":
    case "arrivalLanguage":
    case "arrivalReview": {
      const next = view?.arrival && AtDoor.turn(view.arrival, name, trigger.form);
      if (next) show(next);
      break;
    }
    case "arrivalSave": {
      if (view?.arrival?.step === 2) {
        const saved = AtDoor.save(view.arrival, book);
        finishEdit(saved.book, { anchor: `truck-note-${saved.id}`, message: saved.message });
      }
      break;
    }
    case "threeStart":
      lookupTrigger = trigger;
      compareThree(Three.start(book));
      return;
    case "threeAdd":
      if (view?.bidChoice && !view.returnTrio)
        compareThree(Three.start(book, view.bidChoice), view.bidChoice);
      return;
    case "threeOriginal":
      if (!view?.trio?.choice.ids.includes(id)) return;
      close();
      scrollToId(`offer-${id}`);
      return;
    case "threePair": {
      if (!view?.trio) return;
      const link = Three.review(book, view.trio.choice)?.matches.find((m) => m.key === id);
      if (link) compareOffers(link.pair, null, view.trio);
      return;
    }
    case "threeTop":
      if (view?.trio) {
        dialog.querySelector(".sheet-body").scrollTop = 0;
        dialog.querySelector("#sheet-title").focus({ preventScroll: true });
      }
      return;
    case "bidPair": {
      const valid =
        comparing && [comparing.a, comparing.b].every((key) => E.byId(book.offers, key));
      let selected = valid ? comparing : Decide.start(book);
      if (!selected) throw new Error("Add two offers before comparing.");
      if (id && id !== selected.a && id !== selected.b) selected = { ...selected, b: id };
      compareOffers(selected);
      break;
    }
    case "bidTop":
      dialog.querySelector("#bid-versions").scrollIntoView({ block: "start" });
      dialog.querySelector("#f-bidA").focus({ preventScroll: true });
      break;
    case "bidSwap":
      if (view?.bidChoice)
        compareOffers({ a: view.bidChoice.b, b: view.bidChoice.a }, '[data-act="bidSwap"]');
      break;
    case "bidQuestions": {
      if (!view?.bidChoice) return;
      show({
        ...F.bidDraft(Decide.preview(book, view.bidChoice, id), view.bidChoice),
        returnTrio: view.returnTrio,
      });
      break;
    }
    case "bidFull": {
      if (!view?.bidChoice) return;
      const p = Decide.preview(book, view.bidChoice, id);
      show({
        ...F.record("questions", book, id),
        title: `Questions · ${p.label}`,
        verifyDraft: p.verifyDraft,
        returnPair: view.bidChoice,
        returnTrio: view.returnTrio,
      });
      break;
    }
    case "bidSource":
      if (!E.byId(book.offers, id)) throw new Error("That offer is no longer available.");
      close();
      scrollToId(`offer-${id}`);
      break;
    case "bidTable":
      close();
      scrollToId("compare");
      break;
    case "crew":
      return crewAction(id, extra, trigger.form);
    case "bidRows":
      if (!view?.countSheet) return;
      listFile.cancel();
      Match.dispatch(view, trigger.form, book, id, extra);
      if (view.bidReview) reference.hide();
      return;
    case "quickPicks":
    case "quickList":
      startList(name, extra);
      break;
    case "pickMore":
      if (view?.roster === "review" && view.draft.picked)
        show(PickRoom.page(book ?? view.base, view.draft));
      break;
    case "pickReturn":
      if (view?.picks?.previous) dismiss();
      break;
    case "pickPhoto":
      return beginPhoto(trigger);
    case "pickAnother":
    case "pickRemove":
    case "pickStep":
      if (!view?.picks) return;
      formChanged = true;
      dialog.querySelector(".error").hidden = true;
      PickRoom.click(view.picks, trigger.form, name, id, extra);
      break;
    case "checkCopied": {
      if (
        view?.roster !== "entry" ||
        listFile.busy ||
        !activeListForm(trigger.form) ||
        inactiveControl(trigger) ||
        !dialog.contains(trigger)
      )
        return;
      show(Roster.fromCopied(book ?? view.base, new FormData(trigger.form), id));
      break;
    }
    case "fixCopied":
      if (
        view?.copied &&
        activeListForm(trigger.form) &&
        !inactiveControl(trigger) &&
        dialog.contains(trigger) &&
        /^(?:room|(?:name|pieces)[1-9][0-9]*)$/.test(id)
      ) {
        dialog.querySelector(`#f-${id}`)?.focus();
      }
      break;
    case "listFile":
      if (view?.roster === "entry") dialog.querySelector("#list-file").click();
      break;
    case "listSample": {
      const field = dialog.querySelector("#f-lines");
      if (field && replaceList(field)) fillList(field, { format: "csv", lines: Roster.sample });
      break;
    }
    case "listCorrect": {
      const field = dialog.querySelector("#f-lines");
      const lines = field.value.split("\n");
      const index = Number(id) - 1;
      const start = lines.slice(0, index).reduce((n, s) => n + s.length + 1, 0);
      field.focus();
      field.setSelectionRange(start, start + (lines[index]?.length ?? 0));
      field.scrollIntoView({ block: "center" });
      break;
    }
    case "listSource":
      if (!view?.draft || view.draft.phone) break;
      if (
        !view.draft.touched ||
        window.confirm("Return to the original source? Row edits and skips will be cleared.")
      )
        show(Roster.entry(book ?? view.base, view.draft.source));
      break;
    case "listEdit":
      show(Roster.editor(view.draft, Number(id)));
      break;
    case "listChecks":
      scrollToId("list-checks");
      break;
    case "listReturn":
      dismiss();
      break;
    case "listSkip":
      presentList(Roster.toggle(view.draft, Number(id)), Number(id));
      break;
    case "listPage":
      presentList({ ...view.draft, page: Number(id) });
      break;
    case "listOnly":
      presentList({ ...view.draft, page: 0, only: !view.draft.only });
      break;
    case "readOffer": {
      if (formChanged && !window.confirm("Discard the current offer entries and read new terms?"))
        return;
      const base = book ?? view?.base;
      show({ ...Agreement.paste(base, id), base });
      break;
    }
    case "agreementManual": {
      const base = book ?? view?.base;
      const fd = new FormData(trigger.form);
      if (
        fd.get("selection") &&
        !window.confirm("Discard the pasted lines and enter terms by hand?")
      )
        return;
      show({ ...F.record("offer", base, fd.get("earlier") || ""), base });
      break;
    }
    case "editTerms":
      if (view?.reviewTerms) {
        resetReview();
        const first =
          trigger.form?.elements.namedItem("vendor") ?? dialog.querySelector("#f-vendor");
        first.focus();
        first.scrollIntoView({ block: "center" });
      }
      break;
    case "checkMath":
      openMath(trigger, id === "es" ? "es" : "en");
      break;
    case "loss":
      trigger.focus({ preventScroll: true });
      reference.hide();
      loss.open(id);
      break;
    case "mailOpen":
      if (
        !inactiveControl(trigger) &&
        ((!dialog.open && root.contains(trigger)) ||
          (dialog.open && view?.isHelp && dialog.contains(trigger)))
      )
        show(MailView.start(book, extra));
      return;
    case "mailGo":
    case "mailPrint":
    case "mailSave": {
      const s = view?.mail;
      if (!s || !dialog.open || !dialog.contains(trigger) || inactiveControl(trigger)) return;
      if (name === "mailGo") MailView.move(s, id, dialog, show);
      else if (name === "mailPrint") {
        sendToPrinter(MailView.paper(s.lang));
      } else if (book && trigger === dialog.querySelector("#mail-save"))
        edit((n) => Mail.finish(n, book, s));
      return;
    }
    case "essentials":
      if (!dialog.open && root.contains(trigger) && !inactiveControl(trigger))
        show(NightView.start(book, extra, id));
      return;
    case "nightStep":
    case "nightPrint":
    case "nightFinish": {
      const s = view?.night;
      if (!s || !dialog.open || !dialog.contains(trigger) || inactiveControl(trigger)) return;
      if (name === "nightStep") NightView.move(s, id, dialog, show);
      else if (name === "nightPrint") {
        sendToPrinter(NightView.paper(s.lang));
      } else if (book && trigger === dialog.querySelector("#night-finish"))
        edit((n) => Overnight.finish(n, book, s));
      return;
    }
    case "utilities":
      show(Utilities.open(book, id, extra === "es" ? "es" : "en", extra));
      break;
    case "utilitiesAction":
      if (view?.services) {
        const fd = new FormData(trigger.form);
        if (id === "print") {
          sendToPrinter(Utilities.paper(view, fd));
        } else show(Utilities.advance(book, view, fd, id));
      }
      break;
    case "parking":
      show(Parking.sheet(E.streetStops(book), id, extra === "es" ? "es" : "en"));
      break;
    case "parkingLanguage":
      if (view?.parking) show(Parking.toggle(view, new FormData(trigger.form)));
      break;
    case "parkingBack":
      if (view?.parking) scrollToId("f-city");
      break;
    case "checkMover":
      show(Verify.sheet(undefined, id === "es" ? "es" : "en"));
      break;
    case "verifyRemove":
      if (view?.verify) Verify.remove(view.verify, dialog.querySelector("#modal"));
      break;
    case "verifyLanguage":
    case "verifyRestart":
    case "verifyBack": {
      if (!view?.verify) break;
      const opened = name === "verifyLanguage" && dialog.querySelector(".verify-signs")?.open;
      show(Verify.advance(view.verify, name));
      if (opened) {
        const signs = dialog.querySelector(".verify-signs");
        if (signs) signs.open = true;
      }
      break;
    }
    case "previewRate": {
      U.mount(dialog.querySelector("#rate-result"), Y.priceResult(new FormData(trigger.form)));
      scrollToId("rate-result");
      break;
    }
    case "suggestDate":
    case "undoDay":
      chooseDay(trigger.form, id, name === "undoDay" ? null : extra, view?.dayReview);
      break;
    case "fillDate": {
      const field = trigger.form.elements.namedItem(id);
      if (view?.parking) trigger.form.elements.namedItem("clock").value = "";
      U.setOptionalDate(field, extra);
      field.dispatchEvent(new Event("input", { bubbles: true }));
      field.focus();
      break;
    }
    case "date":
    case "clearDate": {
      const field = trigger.closest(".field");
      const row = field.querySelector(".date-row"),
        input = row.querySelector("input"),
        pick = field.querySelector(".date-pick");
      U.setOptionalDate(input, null, name === "date");
      if (name === "clearDate") {
        input.dispatchEvent(new Event("input", { bubbles: true }));
        pick.focus();
      } else {
        input.focus();
        try {
          input.showPicker?.();
        } catch {
          /* Native date editing is still available. */
        }
      }
      break;
    }
    case "seeLead":
    case "seeOffer":
      tab = name === "seeLead" ? "companies" : "movers";
      render({ anchor: `${name === "seeLead" ? "company" : "offer"}-${id}` });
      break;
    case "incidentClear":
      render(incident.reset());
      break;
    case "incidentTop":
      scrollToId("incident-query");
      break;
    case "incidentPast":
      render(incident.past());
      break;
    case "incidentTurn": {
      const change = incident.turn(id);
      if (change) render(change);
      break;
    }
    case "incidentHistory": {
      const change = incident.history(id, extra);
      if (change) render(change);
      break;
    }
    case "incidentOpen":
      tab = "issues";
      render(incident.open(id));
      break;
    case "incidentAll":
      render(incident.all(book));
      if (incident.state.reset) announce("Showing all issues to keep your updated report in view.");
      break;
    case "nav":
      incident.clear();
      tab = id;
      render({ top: true, focus: true });
      break;
    case "order": {
      chronological = !chronological;
      render();
      const toggle = root.querySelector('[data-act="order"]');
      if (toggle) {
        toggle.focus({ preventScroll: true });
        toggle.scrollIntoView({ block: "center" });
      } else scrollToId("timeline");
      announce(chronological ? "Timeline in date order." : "Timeline with priorities first.");
      break;
    }
    case "timeline":
    case "reservations":
    case "compare":
      scrollToId(name === "reservations" ? "dates" : name);
      break;
    case "fileLanguage":
      fileLanguage();
      break;
    case "open":
      pick();
      break;
    case "plainCopy":
      if (view?.copy === "protect" || view?.copy === "unavailable")
        show(Copies.plain(book, fileLang));
      break;
    case "checkCopy":
      show(Copies.check(copies.protectedCopy(book), fileLang));
      break;
    case "verifyDownload":
      if (view?.copy === "check" && !copies.busy) dialog.querySelector("#verify-copy").click();
      break;
    case "save":
      save();
      break;
    case "correctSheet": {
      if (
        !view?.worksheet ||
        !view.correct ||
        !dialog.open ||
        trigger !== dialog.querySelector('[data-act="correctSheet"]') ||
        trigger.form !== dialog.querySelector("#modal") ||
        view.correct.form !== trigger.form ||
        inactiveControl(trigger) ||
        inactiveControl(view.correct)
      )
        return;
      view.correct.focus();
      view.correct.scrollIntoView({ block: "center" });
      break;
    }
    case "sheetLanguage":
    case "clearSheet":
      redrawWorksheet(trigger, name === "clearSheet");
      break;
    case "drive":
      if (dialog.open) return;
      show(Drive.form(id));
      break;
    case "useCities": {
      const pair = Locality.suggest(readStart());
      if (!pair) throw new Error("Check both city names and states again.");
      const form = trigger.form;
      for (const [index, key] of ["fromCity", "fromState", "toCity", "toState"].entries())
        form.elements.namedItem(key).value = pair[index];
      refreshSetup(form);
      form.elements.namedItem("toCity").focus();
      announce("Added both cities. Check the two stops before you start.");
      break;
    }
    case "example":
      currentStart();
      show({ title: "Try a fictional move", body: P.examples() });
      break;
    case "tryMove": {
      if (book) throw new Error("Finish or clear this move before trying an example.");
      const exercise = id === "counts" ? Q.quoteExercise() : null;
      const example = exercise?.book ?? (id === "quotes" ? E.example() : E.parseBook(samples[id]));
      if (!example.demo) throw new Error("Choose a fictional example.");
      starter.remember(readStart());
      begin(example, {
        trying: true,
        saved: true,
        page:
          id === "family"
            ? "truck"
            : id === "delivery"
              ? "money"
              : id === "bids" || exercise
                ? "movers"
                : "plan",
      });
      if (id === "bids") compareOffers(Decide.start(example));
      if (exercise) show(exercise.sheet);
      break;
    }
    case "quickQuote":
      quickRecord("offer", "");
      break;
    case "quickRelease":
      if (book) show(F.record("release", book));
      else quickRecord("release", "");
      break;
    case "checkDelivery":
      mode = "delivery";
      tab = "truck";
      render({ top: true, focus: true });
      break;
    case "quickCharge":
      quickRecord("entry", "extra_requested");
      break;
    case "help":
      show(F.help(fileState(), id || fileLang));
      break;
    case "includeNames":
    case "excludeNames": {
      const include = name === "includeNames";
      if (
        formChanged &&
        !window.confirm(
          include
            ? "Replace your draft edits with a new draft that includes piece names?"
            : "Replace your draft edits with a fresh draft without item names?",
        )
      )
        return;
      show(F.record(include ? "namedCorrection" : "correction", book, id));
      break;
    }
    case "markListed": {
      const form = trigger.form;
      if (form.elements.pasted.value.trim())
        throw new Error("Review or clear the pasted list before copying your household counts.");
      const blanks = Array.from(form.querySelectorAll("input[name^='count-']")).filter(
        (el) => !el.value.trim(),
      );
      if (!blanks.length) throw new Error("No counts are blank.");
      if (
        !window.confirm(
          `Does this written offer show the exact household quantities for all ${blanks.length} unchecked loose lines? Check the whole list before filling them.`,
        )
      )
        return;
      for (const el of blanks) el.value = String(X.amount(book, el.name.slice("count-".length)));
      formChanged = true;
      Match.filter(form);
      blanks[0].focus();
      announce(`${blanks.length} filled. Review before saving.`);
      break;
    }
    case "holdNote":
    case "holdCharge": {
      const [actionName, kind] =
        name === "holdNote" ? ["journal", "hold"] : ["entry", "extra_requested"];
      if (book) show(F.record(actionName, book, kind, ""));
      else quickRecord(actionName, kind);
      break;
    }
    case "useListingFields":
    case "removeListingFields":
      if (
        view?.registry &&
        view.registry.book === book &&
        ListedView.choose(view.registry, dialog, trigger, name === "useListingFields")
      )
        formChanged = true;
      return;
    case "usePermit": {
      if (
        !view?.registry ||
        view.registry.book !== book ||
        !dialog.open ||
        !dialog.contains(trigger)
      )
        return;
      if (view.registry.pending) return ListedView.review(view.registry, trigger.form);
      const fields = trigger.form.elements;
      const row = E.permitRow(fields.permitLine.value);
      if (!row)
        throw new Error(
          "Paste a single UTC household goods detail row, or fill the fields yourself.",
        );
      if (
        (fields.registration.value.trim() &&
          fields.registration.value.trim().toUpperCase() !== row.permit) ||
        (fields.authority.value !== "unclear" && fields.authority.value !== row.authority)
      ) {
        throw new Error(
          "The permit or status differs. Review both sources and clear conflicting fields before using this row.",
        );
      }
      fields.registration.value = row.permit;
      fields.registration.dispatchEvent(new Event("input", { bubbles: true }));
      if (row.authority === "restricted") fields.authority.value = "restricted";
      if (fields.resolveConcerns) fields.resolveConcerns.checked = false;
      fields.permitLine.value = "";
      dialog.querySelector("#permitHint").textContent =
        row.authority === "restricted"
          ? "Permit and restriction added. Review the original record before saving."
          : "Permit added. Check the original record and confirm the status for this service yourself.";
      fields.registration.focus();
      formChanged = true;
      break;
    }
    case "sent":
      if (!trigger || !(dialog.open ? dialog : root).contains(trigger) || inactiveControl(trigger))
        return;
      show(B.sent(id));
      break;
    case "paymentLanguage":
    case "paymentTask":
    case "readWords": {
      if (!issuedPaymentControl(trigger)) return;
      const prior = view.paymentPath;
      if (name === "readWords" && !trigger.closest("details")?.open) return;
      const page =
        name === "readWords"
          ? PayPanel.scan(dialog, prior)
          : name === "paymentLanguage"
            ? PayPanel.translate(dialog, prior)
            : PayPanel.start(prior.lang, !prior.recovery);
      if (!page) return;
      show(B.payment(book ?? E.blank(), view.payOffer, page));
      if (name === "readWords") scrollToId("word-review");
      break;
    }
    case "checkPrice":
      if (
        urgent.active ||
        inactiveControl(trigger) ||
        !(dialog.open ? dialog : root).contains(trigger)
      )
        return;
      cancelOpen();
      forgetPassword();
      printer.replaceChildren();
      trigger.focus({ preventScroll: true });
      reference.hide();
      urgent.checkPrice();
      break;
    case "contacts":
      forgetPassword();
      if (view?.paymentPath) PayPanel.clearText(dialog);
      cancelOpen();
      printer.replaceChildren();
      trigger.focus({ preventScroll: true });
      reference.hide();
      urgent.open(id, dialog.open, extra);
      break;
    case "bill":
    case "paymentHelp":
    case "detailsHelp": {
      if (name === "paymentHelp") {
        if (
          !trigger ||
          !(dialog.open ? dialog : root).contains(trigger) ||
          inactiveControl(trigger)
        )
          return;
        show(B.payment(book ?? E.blank(), id));
        break;
      }
      const descriptor = name === "detailsHelp" ? F.contacts : (data) => J.sheet(data);
      if (book) show(descriptor(book, id));
      else {
        const { base: start } = E.quickStart(readStart());
        show(descriptor(start, id));
      }
      break;
    }
    case "completeCount": {
      const el = trigger.form.elements;
      el.present.value = String(view.count.quantity);
      if (el.missing) el.missing.value = "0";
      el.present.dispatchEvent(new Event("input", { bubbles: true }));
      el.present.focus();
      break;
    }
    case "homeTruck":
      if (!book || !["closed", "delivery"].includes(book.stage) || dialog.open || tab !== "items")
        return;
      tab = "truck";
      mode = "delivery";
      render({ top: true, focus: true });
      break;
    case "homePage":
      homeSearch.page(id, extra);
      break;
    case "homeClear":
      homeSearch.clear();
      break;
    case "separate":
      if (!book || tab !== extra || dialog.open || !root.contains(trigger)) return;
      show(F.record("separate", book, id, extra));
      break;
    case "unpack":
      if (!book || tab !== "items" || dialog.open || !root.contains(trigger)) return;
      show(F.record("unpack", book, id));
      break;
    case "pieceTurn":
      finder.turn(id, true);
      break;
    case "pieceStart":
      scrollToId("piece-search");
      break;
    case "resetFind":
      finder.clear(true);
      break;
    case "findLoad":
      if (book && tab === "truck" && !dialog.open) scrollToId("piece-search");
      break;
    case "truckNotes":
      if (book && tab === "truck" && !dialog.open) scrollToId("truck-notes");
      break;
    case "seeLedger":
      if (book && tab === "money" && !dialog.open) scrollToId("ledger");
      break;
    case "workTop":
      if (!book || !["money", "truck", "movers"].includes(tab) || dialog.open) return;
      window.scrollTo(0, 0);
      root.querySelector("h1")?.focus({ preventScroll: true });
      break;
    case "inspectPending":
      if (!book || !dialog.open || view?.stageBook !== book || !["pickup", "delivery"].includes(id))
        return;
      if (!Finder.pending(E.cargo(book), id)) return;
      close();
      tab = "truck";
      mode = id;
      render({ top: true });
      finder.showUnchecked();
      announce(`${E.STAGES[id]} · all unchecked lines. Move stage unchanged.`);
      break;
    case "mode":
      if (!book || tab !== "truck" || dialog.open || !["pickup", "delivery"].includes(id)) return;
      mode = id;
      render();
      root.querySelector('[data-act="mode"][aria-pressed="true"]')?.focus({ preventScroll: true });
      announce(
        `${E.STAGES[id]} list. ${Finder.summary(E.cargo(book), mode)}. Move stage unchanged.`,
      );
      break;
    case "mark": {
      if (!book || tab !== "truck" || dialog.open || !root.contains(trigger)) return;
      const line = E.cargo(book).lines.find((row) => row.item.id === id);
      const status = Finder.quickStatus(line, mode);
      if (!status || status !== extra) throw new Error("Check this line again before saving.");
      edit((n) => {
        n.conditions.push(E.make({ subjectId: id, status, detail: null, offerId: n.selected }));
        return { near: id, message: `${E.STATUS[status]} · ${E.tag(line.item)}` };
      });
      const row = document.getElementById(`piece-${id}`);
      if (!finder.afterMark(row)) row?.focus({ preventScroll: true });
      break;
    }
    case "close":
      dismiss();
      break;
    case "reset":
      reset();
      break;
    case "files":
      files();
      break;
    case "calendar":
      exportCalendar();
      break;
    case "packet": {
      if (!["phone", "EN", "ES"].includes(id)) return;
      if (dialog.open && view?.copy !== "library") return;
      const status = (ok) => {
        const key = ok ? "publicRequested" : "publicFailed";
        if (view?.copy === "library") setCopyBusy(false, key);
        else {
          const lang = id === "ES" ? "es" : fileLang;
          announce(FileWords.text(lang)(key), !ok);
          notice.lang = lang;
        }
      };
      try {
        if (id === "phone") phoneGuide();
        else worksheet(id);
        status(true);
      } catch {
        status(false);
      }
      break;
    }
    case "blank":
      print("blank");
      break;
    case "print":
      print(id);
      break;
    case "saveText":
      view?.verifyDraft?.(book);
      download(
        "Homer-draft.txt",
        E.shareText(dialog.querySelector("#f-draft").value),
        "text/plain;charset=utf-8",
      );
      formChanged = false;
      announce("Draft download requested.");
      break;
    case "copyWeek":
    case "copyReply":
    case "copy": {
      view?.verifyDraft?.(book);
      const text = dialog.querySelector(
        name === "copyWeek" ? "#f-weekQuestion" : name === "copyReply" ? "#f-reply" : "#f-draft",
      );
      const outgoing = E.shareText(text.value);
      const unchanged = () => dialog.open && dialog.contains(text) && text.value === outgoing;
      const selectText = () => {
        if (!unchanged()) return;
        text.focus();
        text.select();
        problem(new Error("The text is selected. Use your device’s Copy command."));
        text.focus();
        text.select();
      };
      if (navigator.clipboard?.writeText)
        navigator.clipboard.writeText(outgoing).then(() => {
          if (!unchanged()) return;
          if (name === "copy") formChanged = false;
          announce("Copied to clipboard.");
        }, selectText);
      else selectText();
      break;
    }
    default: {
      const descriptor = F.record(name, book, id, extra);
      if (descriptor) show(descriptor);
    }
  }
}
// A search can leave earlier rows mounted but hidden. Only a current,
// available control may start a check or move the resident's focus.
function inactiveControl(control) {
  if (control.isConnected === false || control.disabled) return true;
  for (let node = control; node; node = node.parentElement)
    if (node.hidden || node.inert || (node.disabled && node.tagName === "FIELDSET")) return true;
  return control.checkVisibility?.({ visibilityProperty: true }) === false;
}
document.addEventListener("click", (event) => {
  const trigger = event.target.closest("button[data-act]");
  if (!trigger) return;
  event.preventDefault();
  if (help.active || urgent.active || photo.active) return;
  if (
    offerSections.guards(trigger) &&
    (dialog.open ||
      tab !== "movers" ||
      !offerSections.current(book, trigger) ||
      inactiveControl(trigger) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open)
  )
    return;
  if (
    incident.guards(trigger) &&
    (document.hidden ||
      dialog.open ||
      inactiveControl(trigger) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open ||
      !incident.current(root, book, trigger))
  )
    return;
  if (trigger.dataset.act === "resetFind" && !listAvailable(trigger)) return;
  if (finder.guards(trigger) && !currentPiece(trigger)) {
    if (trigger.dataset.act === "mark" && book && tab === "truck" && listAvailable(trigger))
      announce("Check this line again before saving.", true);
    return;
  }
  if (
    agencyControls.guards(trigger, view) &&
    (document.hidden ||
      !agencyControls.current(dialog.open ? dialog : root, book, view, trigger) ||
      inactiveControl(trigger) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open)
  )
    return;
  if (spaceControls.guards(trigger, view) && !spaceCurrent(trigger)) return;
  if (
    threeControls.guards(trigger, view) &&
    (!threeControls.current(dialog.open ? dialog : root, book, view, trigger) ||
      inactiveControl(trigger) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open)
  )
    return;
  if ((view?.fileLang || fileCommands.has(trigger)) && !currentFileButton(trigger)) return;
  if (
    printControls.controls(trigger) &&
    (!printControls.current(dialog.open ? dialog : root, book, view, trigger) ||
      inactiveControl(trigger) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open)
  )
    return;
  if (
    (view?.deposit || depositControls.guards(trigger)) &&
    (!depositControls.current(dialog, view, trigger) ||
      inactiveControl(trigger) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open)
  )
    return;
  if ((view?.housing || rentControls.has(trigger)) && !validRentControl(trigger)) return;
  if ((view?.paymentPath || payControls.has(trigger)) && !issuedPaymentControl(trigger)) return;
  if (
    ["separate", "unpack", "observe", "mark"].includes(trigger.dataset.act) &&
    (dialog.open || !root.contains(trigger) || inactiveControl(trigger))
  )
    return;
  // Safari doesn't focus clicked buttons. Give native dialog restoration
  // an explicit target for Escape and Done, including pointer starts.
  if (!dialog.open) trigger.focus({ preventScroll: true });
  const { act, id = "", extra = "" } = trigger.dataset;
  if (act === "copyNext") return advanceCopy();
  try {
    action(act, id, extra, trigger);
  } catch (error) {
    problem(error);
  }
});
document.addEventListener("submit", async (event) => {
  event.preventDefault();
  if (photo.active) return;
  if (event.target.id === "incident-search") {
    if (
      !help.active &&
      !urgent.active &&
      !dialog.open &&
      !document.hidden &&
      !inactiveControl(event.target) &&
      !document.querySelector("#loss-help").open &&
      !document.querySelector("#quote-math").open &&
      tab === "issues"
    ) {
      const change = incident.search(root, book, event.target);
      if (change) render(change);
    }
    return;
  }
  if (
    help.active ||
    urgent.active ||
    view?.agency ||
    view?.space ||
    view?.housing ||
    view?.paymentPath ||
    view?.deposit
  )
    return;
  if (
    (view?.printReview || printControls.review(event.target)) &&
    (!dialog.open ||
      !printControls.confirmed(dialog, book, view, event.target) ||
      inactiveControl(event.target) ||
      document.querySelector("#loss-help").open ||
      document.querySelector("#quote-math").open)
  )
    return;
  // Ignore delayed submissions from the setup or another page behind a
  // dialog. In particular, setup cannot replace a move under file review.
  if ((dialog.open && event.target.id !== "modal") || (book && event.target.id === "setup")) return;
  if (
    (view?.copied || copiedForms.has(event.target)) &&
    (!view?.copied || !copiedForms.has(event.target) || !activeListForm(event.target))
  )
    return;
  if (
    (scratchForms.has(event.target) || view?.worksheet) &&
    (!view?.worksheet ||
      !dialog.open ||
      !scratchForms.has(event.target) ||
      event.target !== dialog.querySelector("#modal"))
  )
    return;
  try {
    if (event.target.id === "setup") begin(currentStart());
    else if (event.target.id === "find-piece") {
      if (currentSearch(event.target)) finder.jump();
    } else if (event.target.id === "find-sticker") {
      if (!currentSearch(event.target)) return;
      const form = event.target;
      const id = L.find(book, form.elements.code.value);
      form.reset();
      form.querySelector(".error").hidden = true;
      finder.reveal(document.getElementById(`piece-${id}`), id);
      scrollToId(`piece-${id}`);
      announce(`Found ${E.tag(E.byId(book.items, id))}. Check the actual piece.`);
    } else if (event.target.id === "compare-costs") {
      const form = event.target;
      form.querySelector(".error").hidden = true;
      U.mount(form.querySelector("#cost-results"), Y.comparison(book, new FormData(form)));
      scrollToId("cost-results");
    } else if (event.target.id === "modal" && view?.offerSearch) {
      const result = dialog.querySelector('#offer-results button[data-act="openOffer"]');
      if (result) result.focus();
      else dialog.querySelector("#offer-query").focus();
    } else if (event.target.id === "modal" && view.label) {
      if (!reviewStops(event.target)) return;
      if (view.openingList) return startList(view.openingList, view.room, view.base, view.transfer);
      if (view.crew) return crewAction("save", "", event.target);
      if (view.countSheet) {
        if (listFile.busy) return;
        if (view.bidReview) {
          if (view.bidReview.row) return;
          const total = Match.apply(view, book, event.target);
          formChanged = true;
          announce(`${total} filled. Review before saving.`);
          return;
        }
        if (event.target.elements.pasted.value.trim()) {
          event.target.querySelector("#check-paste").open = true;
          Match.explain(
            event.target,
            new Error(
              "Review the pasted lines or clear the source before saving. No counts were copied.",
            ),
          );
          return;
        }
      }
      if (view.visit) return;
      if (
        view.observationBook &&
        (view.observationBook !== book ||
          !dialog.open ||
          !dialog.contains(event.target) ||
          inactiveControl(event.target))
      )
        throw new Error("The move changed. Close this review and check the piece again.");
      if (view.choiceFrom && view.choiceFrom !== book)
        throw new Error("The plan changed. Close this review and check the offer again.");
      if (view.registry) {
        if (view.registry.book !== book || !dialog.open || !dialog.contains(event.target))
          throw new Error("The move changed. Close this review and check the offer again.");
        if (view.registry.pending) return ListedView.review(view.registry, event.target);
      }
      if (view.copy) return;
      const fd = new FormData(event.target);
      if (view.separate && fd.get("choice") === "here") {
        const count = event.target.querySelector("#personal-count");
        if (count && inactiveControl(count))
          throw new Error("Check the whole count again after choosing a household arrival.");
      }
      if (view.arrival) {
        const next = AtDoor.compare(view.arrival, fd);
        if (next) show(next);
      } else if (view.picks) {
        presentList(PickRoom.submit(book ?? view.base, PickRoom.read(view.picks, fd)));
      } else if (view.roster === "entry") {
        if (!listFile.busy) presentList(Roster.start(book ?? view.base, fd));
      } else if (view.roster === "copied") {
        presentList(Roster.readCopied(book ?? view.base, view, fd));
      } else if (view.roster === "edit") {
        presentList(Roster.revise(view.draft, view.line, fd), view.line);
      } else if (view.roster === "review") {
        if (view.draft.phone) view.draft.ensureCurrent();
        Roster.checkDestination(book ?? view.base, view.draft);
        edit((n) => view.apply(n, fd));
      } else if (view.services) {
        if (view.services.step === "review") edit((n) => Utilities.commit(n, book, view));
        else show(Utilities.advance(book, view, fd, "next"));
      } else if (view.parking) {
        const target = dialog.querySelector("#parking-result");
        U.mount(target, Parking.result(Parking.values(fd), view.parking.lang));
        target.hidden = false;
        scrollToId("parking-result");
      } else if (view.intake) {
        const base = book ?? view.base;
        const { id, reading } = Agreement.readForm(base, fd);
        show({ ...F.fromText(base, id, reading), base });
      } else if (view.reviewTerms) {
        if (!pendingTerms(fd)) edit((n) => view.apply(n, fd));
      } else if (view.verify) {
        const next = Verify.advance(view.verify, "next");
        if (next) show(next);
        else close();
      } else if (view.worksheet && view.temporary) {
        calculateWorksheet(fd);
      } else if (view.bill) {
        forgetBill();
        U.mount(dialog.querySelector("#bill-result"), view.bill(fd, book ?? undefined));
        scrollToId("bill-result");
      } else if (view.preview) {
        const output = dialog.querySelector("#load-result");
        dialog.querySelector(".error").hidden = true;
        U.mount(output, view.calculate(fd));
        output.focus();
        output.scrollIntoView({ block: "start" });
      } else if (view.confirm) view.confirm(fd);
      else edit((n) => view.apply(n, fd));
    }
  } catch (error) {
    problem(error);
  }
});
// A single-line input strips newlines before its input event. Don't merge
// pieces of a multiline address or silently take a truncated first city.
root.addEventListener("paste", (event) => {
  if (help.active || urgent.active) return;
  const field = event.target;
  if (field.form?.id !== "setup" || !["fromCity", "toCity"].includes(field.name)) return;
  const pasted = event.clipboardData?.getData("text/plain");
  if (
    !pasted ||
    (!/[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(pasted) &&
      pasted.length + field.value.length - (field.selectionEnd - field.selectionStart) <=
        field.maxLength)
  )
    return;
  event.preventDefault();
  problem(
    new Error("Paste the city and state on one line. Leave out addresses and contact details."),
  );
});
function listAvailable(el) {
  return (
    !help.active &&
    !helpDialog.open &&
    !urgent.active &&
    !dialog.open &&
    !document.querySelector("#loss-help").open &&
    !document.querySelector("#quote-math").open &&
    !inactiveControl(el) &&
    root.contains(el)
  );
}
function currentSearch(form) {
  return (
    book &&
    ["truck", "items"].includes(tab) &&
    listAvailable(form) &&
    form === root.querySelector(`#${form.id}`)
  );
}
function currentPiece(el) {
  return listAvailable(el) && finder.current(el, book, tab, mode);
}
root.addEventListener("input", (event) => {
  const el = event.target;
  if (
    el.form?.id === "find-piece" ||
    ["piece-search", "pending-pieces", "offload-pieces"].includes(el.id)
  ) {
    finder.input(el, el.form?.id === "find-piece" && currentSearch(el.form) && listAvailable(el));
    return;
  }
  if (help.active || urgent.active) return;
  if (event.target.form?.id === "setup") refreshSetup(event.target.form);
  if (event.target.form?.id === "find-sticker" && listAvailable(event.target))
    event.target.form.querySelector(".error").hidden = true;
  if (event.target.form?.id === "compare-costs") {
    event.target.form.querySelector("#cost-results").replaceChildren();
    event.target.form.querySelector(".error").hidden = true;
  }
  if (
    ["home-search", "home-sticker", "home-offload"].includes(event.target.id) &&
    listAvailable(event.target)
  )
    homeSearch.filter(event.target);
});
root.addEventListener("change", (event) => {
  const el = event.target;
  const { task, pack, piecePage } = el.dataset;
  if (finder.guards(el)) {
    if (!currentPiece(el)) {
      finder.restore(el);
      return;
    }
    if (piecePage !== undefined) return finder.turn(el.value);
  }
  if (help.active || urgent.active || dialog.open) return;
  if (!task && !pack) return;
  if (
    task === "address" &&
    book?.mail &&
    !window.confirm(
      el.checked
        ? "Mark the whole reminder done and replace the separate steps? You can also open Mail & address changes to keep reviewing."
        : "Clear all three saved steps? To reopen just one step, use Mail & address changes.",
    )
  ) {
    el.checked = book.done.includes("address");
    return;
  }
  try {
    const focus = el.getBoundingClientRect().top;
    const at = task ? Array.from(root.querySelectorAll("#timeline [data-task]")).indexOf(el) : 0;
    edit((n) => {
      if (task === "address") E.setAddressTask(n, el.checked);
      else if (task) n.done = el.checked ? [...n.done, task] : n.done.filter((k) => k !== task);
      if (pack) E.byId(n.items, pack).packed = el.checked;
      return {
        near: pack,
        message: task
          ? el.checked
            ? "Task completed."
            : "Task reopened."
          : el.checked
            ? "Packed."
            : "Marked unpacked.",
      };
    });
    if (task) {
      // Rows can change sections when one box is checked. Keep keyboard and
      // screen-reader focus at the same position among remaining tasks. An
      // undo instead follows the specific row back to its new position.
      const remaining = root.querySelectorAll("#timeline [data-task]:not(:checked)");
      const target = el.checked
        ? (remaining[Math.min(Math.max(at, 0), remaining.length - 1)] ??
          root.querySelector("#done summary"))
        : root.querySelector(`[data-task="${task}"]`);
      if (target) {
        target.focus({ preventScroll: true });
        const offset = Math.max(56, Math.min(focus, window.innerHeight - 100));
        window.scrollBy(0, target.getBoundingClientRect().top - offset);
      }
      return;
    }
    const target = root.querySelector(`[data-pack="${pack}"]`);
    if (!target) return finder.afterMark(null);
    if (target) {
      if (finder.afterMark(target.closest("[data-find-id]"))) return;
      window.scrollBy(0, target.getBoundingClientRect().top - focus);
      if (document.activeElement === document.body) target.focus({ preventScroll: true });
    }
  } catch (error) {
    el.checked = !el.checked;
    problem(error);
  }
});
window.addEventListener("beforeunload", (event) => {
  if (!dirty && !formChanged && !setupPending() && !itemized.pending() && !photo.pending) return;
  event.preventDefault();
  event.returnValue = true;
});
render();
