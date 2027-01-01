import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { housingPDF } from "./make-housing.mjs";
import { phonePDF } from "./phone-pdf.mjs";
import { content } from "./src/ui.mjs";
import { fallback } from "./src/urgent.mjs";

const read = (name) =>
  readFileSync(new URL(`./src/${name}`, import.meta.url), "utf8").replaceAll("\r\n", "\n");
const digest = (value) => `sha256-${createHash("sha256").update(value).digest("base64")}`;

// Bundle only our small named modules, all linked statically and checked in. No npm runtime,
// runtime eval, filesystem reads or HTTP origin required. Keep individual files importable in tests.
export const modules = Object.freeze({
  Agenda: "agenda",
  Aid: "assistance",
  G: "cautions",
  PayWords: "paywords",
  I: "codes",
  Locality: "locality",
  Lists: "lists",
  PickWords: "pickwords",
  Cnt: "countlines",
  Row: "offerrows",
  Rental: "rentaldata",
  Apart: "separate",
  R: "records",
  Release: "releases",
  TripWords: "tripwords",
  RateWords: "ratewords",
  W: "rates",
  Crew: "crew",
  O: "methods",
  X: "planning",
  Bids: "bids",
  S: "scope",
  M: "measure",
  K: "equipment",
  T: "transport",
  DateText: "daychange",
  Streets: "streets",
  Services: "services",
  Listing: "listing",
  Identity: "identity",
  Registration: "registration",
  Listed: "listed",
  Receipts: "receipts",
  TagSearch: "tagsearch",
  E: "engine",
  DepositWords: "depositwords",
  Deposit: "deposit",
  DepositForm: "depositform",
  Wt: "weightwords",
  Wgt: "weight",
  WeightFlow: "weightflow",
  ClaimWords: "claimwords",
  Claims: "claims",
  RW: "rentalwords",
  Walk: "walkthrough",
  Decide: "decide",
  Three: "three",
  FileWords: "filewords",
  Locked: "locked",
  Paperwork: "paperwork",
  Dollars: "pricerules",
  Amounts: "pricerows",
  LineCheck: "linecheck",
  Schedule: "schedulecheck",
  Reading: "reading",
  Markup: "markup",
  Disposal: "cleanoutdata",
  Clean: "cleanout",
  CleanView: "cleanview",
  PackWords: "packingwords",
  Pack: "packcheck",
  PackView: "packview",
  Space: "space",
  Handout: "handout",
  U: "ui",
  Housing: "housing",
  HousingView: "housingview",
  WeightView: "weightview",
  ClaimView: "claimview",
  CostsCopy: "itemizedcopy",
  Itemized: "itemized",
  BidView: "bidview",
  OfferDesk: "offerdesk",
  Cal: "calendar",
  Clock: "clockbook",
  Copies: "copies",
  Opener: "opener",
  TT: "truckwords",
  Reprice: "repricing",
  RepriceView: "repriceview",
  PayPanel: "paypanel",
  PickupWords: "pickupwords",
  Pickup: "pickup",
  PickupView: "pickupview",
  Urgent: "urgent",
  PaperWindow: "paperwindow",
  Copied: "copied",
  Roster: "roster",
  PhotoWords: "photowords",
  PickRoom: "pickroom",
  PhotoFile: "photofile",
  PhotoScene: "photoscene",
  PhotoTally: "phototally",
  PhotoView: "photoview",
  PhotoControls: "photocontrols",
  PaperControls: "papercontrols",
  Parking: "parking",
  Utilities: "utilities",
  MailWords: "mailwords",
  Mail: "mail",
  MailView: "mailview",
  NightWords: "nightwords",
  Overnight: "overnight",
  NightView: "nightview",
  Protection: "protection",
  Loss: "loss",
  Arrival: "truckcheck",
  AtDoor: "truckview",
  Verify: "verify",
  ListedView: "listedview",
  Drive: "drive",
  N: "companies",
  PiecePages: "piecepages",
  Finder: "finder",
  H: "home",
  L: "labels",
  D: "bookings",
  C: "capacity",
  Match: "countreview",
  Q: "compare",
  CallWords: "callwords",
  Agency: "agency",
  AgencyView: "agencyview",
  Incident: "incident",
  ReleaseView: "releaseui",
  V: "proof",
  B: "payment",
  ThreeView: "threeview",
  SpaceView: "spaceview",
  J: "bills",
  Z: "prices",
  Y: "costs",
  Ways: "ways",
  Agreement: "agreement",
  Visit: "roomvisit",
  RoomView: "walkview",
  DepositView: "depositview",
  P: "pages",
  Printing: "printing",
  FileView: "fileview",
  F: "forms",
  Topics: "helptopics",
  HelpMatch: "helpmatch",
  HelpView: "helpview",
  A: "app",
});
export function wrap(name, file) {
  const src = read(`${file}.mjs`);
  const exports = [];
  const body = src
    .replace(/^import \* as (\w+) from "\.\/(\w+)\.mjs";$/gm, (_, symbol, dependency) => {
      if (modules[symbol] !== dependency) throw new Error("Unexpected dependency");
      return "";
    })
    .replace(/^export (?=(?:const|(?:async )?function|class) (\w+))/gm, (_, symbol) => {
      exports.push(symbol);
      return "";
    });
  if (/^(?:import|export) /m.test(body) || /<\/script/i.test(body))
    throw new Error(`Unexpected module syntax in ${file}`);
  return `const ${name}=(()=>{\n${body}\nreturn Object.freeze({${exports.join(",")}});\n})();`;
}
// Keep the offline handouts byte-for-byte identical to the blank forms in the
// app bundle. They are inside the hashed script, independent of the open book.
function blankPDFs() {
  const out = {};
  for (const lang of ["EN", "ES"]) {
    const path = new URL(`../ios/Homer/Paper/Homer Seattle - ${lang}.pdf`, import.meta.url);
    const bytes = readFileSync(path);
    if (!bytes.subarray(0, 5).equals(Buffer.from("%PDF-"))) throw new Error("Blank PDF missing");
    out[lang] = bytes.toString("base64");
  }
  out.renter = housingPDF();
  out.phone = phonePDF();
  return JSON.stringify(out);
}
function examples() {
  const data = {};
  for (const name of ["family", "delivery", "bids"]) {
    const file = new URL(`./samples/${name}.json`, import.meta.url);
    const record = JSON.parse(readFileSync(file, "utf8"));
    if ((record.move ?? record).demo !== true) throw new Error("Samples must be marked fictional");
    data[name] = JSON.stringify(record);
  }
  return JSON.stringify(data).replaceAll("<", "\\u003c");
}
export function build() {
  const handouts = blankPDFs();
  const script =
    '"use strict";\n' +
    Object.entries(modules)
      .map(([name, file]) => wrap(name, file))
      .join("\n")
      .replace("/* %PACKETS% */", () => handouts)
      .replace("/* %EXAMPLES% */", () => examples());
  const style = [
    read("style.css"),
    read("truck.css"),
    read("cleanout.css"),
    read("claims.css"),
    read("weight.css"),
    read("overnight.css"),
    read("mail.css"),
    read("help.css"),
    read("housing.css"),
    read("deposit.css"),
    read("three.css"),
    read("space.css"),
    read("piecepages.css"),
    read("pickup.css"),
    read("phototally.css"),
    read("paperwindow.css"),
  ].join("\n");
  const policy = `default-src 'none'; script-src '${digest(script)}'; style-src '${digest(style)}'; img-src data:; connect-src 'none'; form-action 'none'; base-uri 'none'; object-src 'none'; frame-src 'none'`;
  return read("shell.html")
    .replace("%POLICY%", () => policy)
    .replace("<!-- %STYLE% -->", () => `<style>${style}</style>`)
    .replace("%ART%", () => read("seattle.svg"))
    .replace("<!-- %FALLBACK% -->", () => content(fallback(JSON.parse(handouts))))
    .replace("<!-- %SCRIPT% -->", () => `<script>${script}</script>`);
}
if (fileURLToPath(import.meta.url) === resolve(process.argv[1] ?? ".")) {
  const target = process.argv[2] ?? fileURLToPath(new URL("./Homer Seattle.html", import.meta.url));
  const output = build();
  writeFileSync(target, output);
  console.log(`${target} · ${Buffer.byteLength(output)} bytes`);
}
