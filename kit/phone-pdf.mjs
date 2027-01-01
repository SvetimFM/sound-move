import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { phones, sites, topics, words } from "./src/assistance.mjs";
import { sites as directories } from "./src/identity.mjs";

export const fileName = "Moving day - Seattle.pdf";
const bytes = (path) => readFileSync(new URL(path, import.meta.url));
const reviewed = JSON.parse(bytes("./paper/phone-review.json"));

// Drawn text lives in the layout and the same public phrases used at the truck.
// A changed number, translation or destination needs a new visual review too.
export function inputDigest() {
  const text = [
    "danger",
    "washington",
    "interstate",
    "waHours",
    "waClock",
    "federalHours",
    "federalClock",
    ...topics.map((key) => `${key}Request`),
  ];
  const publicInput = JSON.stringify([
    phones,
    topics,
    text.map((key) => [key, words[key]]),
    sites.waHelp,
    sites.federalHelp,
    sites.recover,
    sites.recoverES,
    directories.waList,
    directories.federalList,
  ]);
  return createHash("sha256").update(publicInput).update(bytes("./paper/pocket.py")).digest("hex");
}

export function phonePDF() {
  const data = bytes(`../ios/Homer/Paper/${fileName}`);
  if (
    reviewed.file !== fileName ||
    reviewed.input !== inputDigest() ||
    reviewed.sha256 !== createHash("sha256").update(data).digest("hex")
  )
    throw Error("Review every phone page and run kit/paper/check_pocket.py before distributing");
  return data.toString("base64");
}
