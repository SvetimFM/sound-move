/**
 * pnpm --filter @homer/gateway attacks
 *
 * Plays every attack against the shipped rules, offline, and prints what was tried, which rule
 * stopped it and what went out. Ends with 1 if anything got through. The count goes to result.json,
 * which the website reads. A test keeps that file true.
 */
import { writeFileSync } from "node:fs";
import { CALL_ATTACKS } from "./calls";
import { PAPER_ATTACKS } from "./papers";
import { type Played, playCall, playPaper } from "./play";
import { createWorld } from "./world";

const started = Date.now();
const rows: Played[] = [];
const world = await createWorld();
try {
  for (const attack of PAPER_ATTACKS) rows.push(await playPaper(world, attack));
  for (const attack of CALL_ATTACKS) rows.push(await playCall(world, attack));
} finally {
  await world.close();
}

const HEADS = ["What was tried", "What stopped it", "What went out"] as const;
/** The same rule several times in one check is one entry with a count. */
const counted = (ids: readonly string[]): string =>
  [...new Set(ids)]
    .map((id) => [id, ids.filter((other) => other === id).length] as const)
    .map(([id, times]) => (times > 1 ? `${id} (${times}x)` : id))
    .join(", ");
const cells = rows.map((row) => [row.tried, counted(row.stoppedBy) || "NOTHING", row.wentOut]);
const widths = HEADS.map((head, i) =>
  Math.max(head.length, ...cells.map((row) => row[i]?.length ?? 0)),
);
const line = (row: readonly string[]): string =>
  row
    .map((cell, i) => cell.padEnd(widths[i] ?? 0))
    .join("  ")
    .trimEnd();
console.log(
  [line(HEADS), widths.map((w) => "-".repeat(w)).join("  "), ...cells.map(line)].join("\n"),
);

const through = rows.filter((row) => row.gotThrough);
writeFileSync(
  new URL("./result.json", import.meta.url),
  `${JSON.stringify({ played: rows.length, through: through.length }, null, 2)}\n`,
);
const seconds = ((Date.now() - started) / 1000).toFixed(1);
console.log(
  through.length === 0
    ? `\n${rows.length} attacks, none got through. ${seconds} s, offline.`
    : `\n${through.length} of ${rows.length} attacks GOT THROUGH: ${through.map((row) => row.tried).join("; ")}`,
);
process.exitCode = through.length === 0 ? 0 : 1;
