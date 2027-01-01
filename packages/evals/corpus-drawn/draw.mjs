#!/usr/bin/env node
/**
 * Draws every scene in this folder and writes its labels beside it, so a picture and its answer
 * can't drift apart. Needs `rsvg-convert` (librsvg) and macOS `sips`. The drawings are committed,
 * so an eval never needs this. Run: node packages/evals/corpus-drawn/draw.mjs
 */
import { execFileSync } from "node:child_process";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = dirname(fileURLToPath(import.meta.url));
const W = 1024;
const H = 768;

const rect = (x, y, w, h, fill, extra = "") =>
  `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${fill}" stroke="#33302b" stroke-width="3" ${extra}/>`;
const circle = (x, y, r, fill) =>
  `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" stroke="#33302b" stroke-width="3"/>`;
const line = (x1, y1, x2, y2, width = 6, color = "#33302b") =>
  `<line x1="${x1}" y1="${y1}" x2="${x2}" y2="${y2}" stroke="${color}" stroke-width="${width}" stroke-linecap="round"/>`;
const path = (d, fill, width = 3, color = "#33302b") =>
  `<path d="${d}" fill="${fill}" stroke="${color}" stroke-width="${width}" stroke-linejoin="round"/>`;
const times = (count, draw) => Array.from({ length: count }, (_, i) => draw(i)).join("");

// Furniture. x and y are the left edge and the floor line under the thing.
const draw = {
  sofa: (x, y, c = "#5b7f95") =>
    rect(x + 20, y - 170, 340, 110, c, 'rx="22"') +
    rect(x, y - 120, 50, 100, c, 'rx="18"') +
    rect(x + 330, y - 120, 50, 100, c, 'rx="18"') +
    times(3, (i) => rect(x + 50 + i * 94, y - 90, 92, 55, "#7fa3b8", 'rx="10"')) +
    rect(x + 30, y - 38, 320, 20, c) +
    times(2, (i) => rect(x + 40 + i * 290, y - 18, 14, 18, "#6b4a2f")),
  armchair: (x, y, c = "#b5653f") =>
    rect(x + 20, y - 170, 130, 120, c, 'rx="22"') +
    rect(x, y - 110, 38, 90, c, 'rx="14"') +
    rect(x + 132, y - 110, 38, 90, c, 'rx="14"') +
    rect(x + 38, y - 85, 94, 45, "#cf8a68", 'rx="10"') +
    rect(x + 14, y - 20, 12, 20, "#6b4a2f") +
    rect(x + 144, y - 20, 12, 20, "#6b4a2f"),
  coffeeTable: (x, y) =>
    rect(x, y - 70, 240, 18, "#a9794c", 'rx="4"') +
    rect(x + 14, y - 52, 14, 52, "#8a6038") +
    rect(x + 212, y - 52, 14, 52, "#8a6038"),
  floorLamp: (x, y) =>
    path(
      `M${x} ${y - 300} L${x + 90} ${y - 300} L${x + 70} ${y - 370} L${x + 20} ${y - 370} Z`,
      "#f3e2b0",
    ) +
    line(x + 45, y - 300, x + 45, y - 10) +
    rect(x + 10, y - 12, 70, 12, "#4a4a4a", 'rx="6"'),
  tv: (x, y) =>
    rect(x, y - 260, 270, 155, "#1d1f24", 'rx="6"') +
    rect(x + 10, y - 250, 250, 135, "#3a4656") +
    rect(x + 115, y - 105, 40, 15, "#1d1f24"),
  tvStand: (x, y) =>
    rect(x - 20, y - 90, 310, 80, "#7a5434") +
    line(x + 135, y - 88, x + 135, y - 12, 3) +
    circle(x + 118, y - 50, 5, "#ddd") +
    circle(x + 152, y - 50, 5, "#ddd"),
  bookshelf: (x, y) =>
    rect(x, y - 380, 180, 380, "#8f6238") +
    times(
      4,
      (s) =>
        rect(x + 12, y - 368 + s * 90, 156, 76, "#d9c3a0") +
        times(9, (i) =>
          rect(
            x + 16 + i * 16,
            y - 352 + s * 90 + (i % 3) * 5,
            14,
            60 - (i % 3) * 5,
            ["#a33", "#357", "#484", "#c93", "#637"][(i + s) % 5],
          ),
        ),
    ),
  plant: (x, y) =>
    path(`M${x + 15} ${y - 70} L${x + 85} ${y - 70} L${x + 72} ${y} L${x + 28} ${y} Z`, "#b86b45") +
    times(5, (i) =>
      path(
        `M${x + 50} ${y - 70} Q${x - 10 + i * 30} ${y - 150} ${x + i * 25} ${y - 210 + Math.abs(i - 2) * 25} Q${x + 30 + i * 12} ${y - 140} ${x + 50} ${y - 70} Z`,
        "#4d8a4f",
      ),
    ),
  bed: (x, y) =>
    rect(x, y - 250, 440, 130, "#7a5434", 'rx="10"') +
    rect(x + 10, y - 150, 420, 110, "#e9e4da", 'rx="12"') +
    rect(x + 40, y - 175, 150, 55, "#ffffff", 'rx="18"') +
    rect(x + 250, y - 175, 150, 55, "#ffffff", 'rx="18"') +
    rect(x + 10, y - 105, 420, 75, "#7d93b8", 'rx="8"') +
    rect(x, y - 32, 440, 18, "#7a5434") +
    rect(x + 8, y - 14, 16, 14, "#5f4027") +
    rect(x + 416, y - 14, 16, 14, "#5f4027"),
  dresser: (x, y) =>
    rect(x, y - 210, 220, 200, "#b98a57") +
    times(3, (r) =>
      times(
        2,
        (c) =>
          rect(x + 10 + c * 102, y - 200 + r * 62, 96, 54, "#caa070") +
          circle(x + 58 + c * 102, y - 173 + r * 62, 5, "#4a3a2a"),
      ),
    ) +
    rect(x + 8, y - 10, 14, 10, "#6b4a2f") +
    rect(x + 198, y - 10, 14, 10, "#6b4a2f"),
  nightstand: (x, y) =>
    rect(x, y - 110, 90, 100, "#b98a57") +
    rect(x + 8, y - 100, 74, 36, "#caa070") +
    circle(x + 45, y - 82, 5, "#4a3a2a") +
    rect(x + 6, y - 10, 10, 10, "#6b4a2f") +
    rect(x + 74, y - 10, 10, 10, "#6b4a2f"),
  desk: (x, y) =>
    rect(x, y - 150, 340, 18, "#a9794c") +
    rect(x + 8, y - 132, 14, 132, "#8a6038") +
    rect(x + 220, y - 132, 112, 120, "#b98a57") +
    times(2, (i) => rect(x + 228, y - 124 + i * 54, 96, 46, "#caa070")),
  monitor: (x, y) =>
    rect(x, y - 130, 170, 100, "#1d1f24", 'rx="5"') +
    rect(x + 8, y - 122, 154, 84, "#5d86b5") +
    rect(x + 75, y - 30, 20, 20, "#1d1f24") +
    rect(x + 50, y - 10, 70, 10, "#1d1f24"),
  officeChair: (x, y) =>
    rect(x + 15, y - 240, 100, 110, "#3c3f46", 'rx="16"') +
    rect(x, y - 125, 130, 26, "#3c3f46", 'rx="10"') +
    line(x + 65, y - 98, x + 65, y - 35, 9) +
    line(x + 65, y - 35, x + 15, y - 14) +
    line(x + 65, y - 35, x + 115, y - 14) +
    circle(x + 15, y - 9, 8, "#222") +
    circle(x + 65, y - 9, 8, "#222") +
    circle(x + 115, y - 9, 8, "#222"),
  carton: (x, y, w = 120, h = 95) =>
    rect(x, y - h, w, h, "#c89b66") +
    rect(x + w / 2 - 9, y - h, 18, h, "#e0c08e") +
    line(x + 12, y - h + 14, x + w / 2 - 14, y - h + 14, 2),
  bicycle: (x, y) =>
    times(
      2,
      (i) =>
        `<circle cx="${x + 70 + i * 190}" cy="${y - 66}" r="62" fill="none" stroke="#222" stroke-width="8"/>`,
    ) +
    path(
      `M${x + 70} ${y - 66} L${x + 125} ${y - 160} L${x + 225} ${y - 160} L${x + 155} ${y - 62} Z M${x + 155} ${y - 62} L${x + 118} ${y - 175}`,
      "none",
      8,
      "#c0392b",
    ) +
    line(x + 260, y - 66, x + 220, y - 190, 8, "#c0392b") +
    line(x + 200, y - 195, x + 245, y - 195, 8) +
    rect(x + 95, y - 188, 48, 12, "#222", 'rx="6"'),
  washer: (x, y) =>
    rect(x, y - 210, 170, 210, "#f4f5f6", 'rx="8"') +
    rect(x + 10, y - 200, 150, 32, "#d5dade") +
    circle(x + 140, y - 184, 9, "#6b7780") +
    circle(x + 85, y - 90, 56, "#c7d3dc") +
    circle(x + 85, y - 90, 40, "#7f98a8"),
  ladder: (x, y) =>
    line(x, y, x + 45, y - 330, 9, "#b9b9b9") +
    line(x + 110, y, x + 85, y - 330, 9, "#b9b9b9") +
    times(6, (i) =>
      line(x + 8 + i * 6, y - 45 - i * 48, x + 106 - i * 4, y - 45 - i * 48, 7, "#9a9a9a"),
    ),
  toolbox: (x, y) =>
    rect(x, y - 75, 150, 75, "#c0392b", 'rx="5"') +
    rect(x + 45, y - 100, 60, 25, "none", 'rx="8"') +
    line(x, y - 48, x + 150, y - 48, 3) +
    rect(x + 65, y - 58, 20, 20, "#ddd"),
};

function room(things, { wall = "#efe7d8", floor = "#c9ab83", window = false } = {}) {
  return (
    rect(0, 0, W, 560, wall) +
    rect(0, 560, W, H - 560, floor) +
    rect(0, 548, W, 14, "#fbf8f1") +
    (window
      ? rect(420, 90, 200, 170, "#bfe0f2") +
        line(520, 90, 520, 260, 6) +
        line(420, 175, 620, 175, 6)
      : "") +
    things.join("")
  );
}

// An open carton from above, with a number on its flap, and things in it.
function openCarton(number, things) {
  return (
    rect(0, 0, W, H, "#b9a88f") +
    path("M150 170 L874 170 L960 60 L64 60 Z", "#d6ab75") +
    path("M150 640 L874 640 L960 740 L64 740 Z", "#d6ab75") +
    rect(150, 170, 724, 470, "#a97d4c") +
    rect(172, 192, 680, 426, "#c79a65") +
    `<text x="512" y="708" font-family="Helvetica" font-size="52" font-weight="bold" text-anchor="middle" fill="#222">BOX ${number}</text>` +
    things.join("")
  );
}
const pack = {
  plate: (x, y) => circle(x, y, 78, "#fbfbf8") + circle(x, y, 50, "#eef1f4"),
  mug: (x, y, c) =>
    `<circle cx="${x + 52}" cy="${y}" r="26" fill="none" stroke="#33302b" stroke-width="16"/>` +
    `<circle cx="${x + 52}" cy="${y}" r="26" fill="none" stroke="${c}" stroke-width="10"/>` +
    rect(x - 45, y - 50, 90, 100, c, 'rx="10"') +
    `<ellipse cx="${x}" cy="${y - 48}" rx="45" ry="14" fill="#4b3425" stroke="#33302b" stroke-width="3"/>`,
  book: (x, y, c, title) =>
    rect(x, y, 120, 165, c, 'rx="4"') +
    rect(x + 8, y, 8, 165, "#00000033") +
    `<text x="${x + 66}" y="${y + 80}" font-family="Georgia" font-size="22" text-anchor="middle" fill="#fff">${title}</text>`,
  remote: (x, y) =>
    rect(x, y, 62, 210, "#26282c", 'rx="14"') +
    circle(x + 31, y + 28, 11, "#c0392b") +
    times(4, (r) => times(3, (c) => circle(x + 14 + c * 17, y + 70 + r * 28, 6, "#8d949c"))),
  glass: (x, y) =>
    path(`M${x} ${y} L${x + 90} ${y} L${x + 74} ${y + 140} L${x + 16} ${y + 140} Z`, "#dcefF5cc") +
    line(x + 20, y + 20, x + 28, y + 110, 4, "#ffffff"),
};

const work = mkdtempSync(join(tmpdir(), "scenes-"));
function save(to, body) {
  mkdirSync(dirname(to), { recursive: true });
  const svg = join(work, "scene.svg");
  const png = join(work, "scene.png");
  writeFileSync(
    svg,
    `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}">${body}</svg>`,
  );
  execFileSync("rsvg-convert", ["-o", png, svg]);
  execFileSync("sips", ["-s", "format", "jpeg", "-s", "formatOptions", "70", png, "--out", to], {
    stdio: "ignore",
  });
}
function json(to, value) {
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, `${JSON.stringify(value, null, 2)}\n`);
}
const item = (label, category, quantity, volumeCuFt) => ({ label, category, quantity, volumeCuFt });

// One photo per room.
const rooms = {
  "living-room": {
    kind: "living",
    scenes: [
      room(
        [
          draw.sofa(60, 640),
          draw.floorLamp(470, 640),
          draw.tvStand(640, 640),
          draw.tv(640, 640),
          draw.coffeeTable(300, 740),
        ],
        { window: false },
      ),
    ],
    items: [
      item("Sofa", "furniture", 1, 45),
      item("Floor lamp", "decor", 1, 4),
      item("TV stand", "furniture", 1, 14),
      item("TV", "electronics", 1, 6),
      item("Coffee table", "furniture", 1, 9),
    ],
  },
  bedroom: {
    kind: "bedroom",
    scenes: [
      room([draw.bed(280, 680), draw.nightstand(160, 670), draw.dresser(770, 660)], {
        wall: "#dfe6ea",
      }),
    ],
    items: [
      item("Bed", "furniture", 1, 60),
      item("Nightstand", "furniture", 1, 5),
      item("Dresser", "furniture", 1, 28),
    ],
  },
  "home-office": {
    kind: "office",
    scenes: [
      room([
        draw.bookshelf(60, 640),
        draw.desk(330, 650),
        draw.monitor(400, 500),
        draw.officeChair(710, 720),
        draw.plant(890, 660),
      ]),
    ],
    items: [
      item("Bookshelf", "furniture", 1, 25),
      item("Desk", "furniture", 1, 22),
      item("Computer monitor", "electronics", 1, 3),
      item("Office chair", "furniture", 1, 12),
      item("Potted plant", "decor", 1, 4),
      item("Books", "books", 36, 6),
    ],
  },
  garage: {
    kind: "garage",
    scenes: [
      room(
        [
          draw.ladder(40, 620),
          draw.washer(210, 640),
          draw.bicycle(400, 740),
          draw.carton(780, 660),
          draw.carton(900, 660),
          draw.carton(838, 565),
          draw.toolbox(780, 755),
        ],
        { wall: "#d5d5d0", floor: "#a8a8a4" },
      ),
    ],
    items: [
      item("Ladder", "tools", 1, 8),
      item("Washing machine", "appliance", 1, 25),
      item("Bicycle", "outdoor", 1, 14),
      item("Moving boxes", "boxes", 3, 9),
      item("Toolbox", "tools", 1, 2),
    ],
  },
};
for (const [id, { kind, scenes, items }] of Object.entries(rooms)) {
  const folder = join(root, "inventory_from_capture", id);
  scenes.forEach((scene, i) => {
    save(join(folder, "input", "images", `${i}.jpg`), scene);
  });
  json(join(folder, "input", "meta.json"), { roomKind: kind, roomPlanSummary: null });
  json(join(folder, "expected.json"), {
    items,
    roomTotalVolumeCuFt: items.reduce((sum, i) => sum + i.volumeCuFt, 0),
  });
}

// Two views of one room, in order. The second repeats something from the first.
const walks = {
  "living-room-two-views": {
    kind: "living",
    label: "Living room",
    views: [
      room([draw.sofa(80, 660), draw.floorLamp(520, 660), draw.plant(700, 660)]),
      room([draw.plant(60, 660), draw.bookshelf(260, 650), draw.armchair(560, 700, "#5a8a5c")]),
    ],
    items: [
      ["Sofa", "furniture", 1],
      ["Floor lamp", "decor", 1],
      ["Potted plant", "decor", 1],
      ["Bookshelf", "furniture", 1],
      ["Armchair", "furniture", 1],
      ["Books", "books", 36],
    ],
  },
  "bedroom-two-views": {
    kind: "bedroom",
    label: "Bedroom",
    views: [
      room([draw.bed(120, 680), draw.nightstand(620, 670)], { wall: "#dfe6ea" }),
      room(
        [
          draw.nightstand(60, 670),
          draw.dresser(260, 660),
          draw.carton(620, 700),
          draw.carton(760, 700),
        ],
        { wall: "#dfe6ea" },
      ),
    ],
    items: [
      ["Bed", "furniture", 1],
      ["Nightstand", "furniture", 1],
      ["Dresser", "furniture", 1],
      ["Moving boxes", "boxes", 2],
    ],
  },
  "garage-two-views": {
    kind: "garage",
    label: "Garage",
    views: [
      room([draw.washer(80, 650), draw.ladder(360, 640), draw.toolbox(600, 720)], {
        wall: "#d5d5d0",
        floor: "#a8a8a4",
      }),
      room(
        [
          draw.bicycle(100, 720),
          draw.carton(560, 700),
          draw.carton(690, 700),
          draw.carton(625, 605),
        ],
        { wall: "#d5d5d0", floor: "#a8a8a4" },
      ),
    ],
    items: [
      ["Washing machine", "appliance", 1],
      ["Ladder", "tools", 1],
      ["Toolbox", "tools", 1],
      ["Bicycle", "outdoor", 1],
      ["Moving boxes", "boxes", 3],
    ],
  },
};
for (const [id, { kind, label, views, items }] of Object.entries(walks)) {
  const folder = join(root, "walkthrough_step", id);
  json(join(folder, "meta.json"), { roomKind: kind, roomLabel: label, roomPlanSummary: null });
  json(join(folder, "expected.json"), {
    items: items.map(([name, category, quantity]) => ({ label: name, category, quantity })),
  });
  views.forEach((view, i) => {
    save(join(folder, "steps", `step-${i}`, "images", "0.jpg"), view);
    // Never replayed: --drawn only runs real models. The loader needs a valid answer to be there.
    json(join(folder, "steps", `step-${i}`, "response.json"), {
      actions: [{ type: "note", text: "Drawn view." }],
    });
  });
}

// Open cartons. A planned line keeps the plan's own words, so a match is exact.
const weight = (lowLb, highLb) => ({ lowLb, highLb, confidence: 0.6, method: "Inventory" });
const planned = (ref, label, quantity, fragile, low, high) => ({
  ref,
  label,
  quantity,
  fragile,
  weight: weight(low, high),
});
const cartons = {
  "plates-and-mugs": {
    boxNumber: 12,
    roomKind: "kitchen",
    planned: [planned(1, "Dinner plates", 4, true, 4, 8), planned(2, "Mugs", 3, true, 2, 4)],
    expected: [
      { ref: 1, label: "Dinner plates", quantity: 4 },
      { ref: 2, label: "Mugs", quantity: 3 },
    ],
    guidance: ["fragile"],
    views: [
      openCarton(12, [
        ...[280, 450, 620, 780].map((x) => pack.plate(x, 300)),
        pack.mug(300, 510, "#c0392b"),
        pack.mug(500, 510, "#2e6da4"),
        pack.mug(700, 510, "#e0a030"),
      ]),
    ],
  },
  "books-then-remote": {
    boxNumber: 7,
    roomKind: "living",
    planned: [planned(1, "Books", 5, false, 5, 10), planned(2, "TV remote", 1, false, 0.2, 0.5)],
    expected: [
      { ref: 1, label: "Books", quantity: 5 },
      { ref: 2, label: "TV remote", quantity: 1 },
    ],
    guidance: [],
    views: [
      openCarton(
        7,
        ["Maps", "Birds", "Tides", "Bread", "Rivers"].map((title, i) =>
          pack.book(
            196 + i * 130,
            300,
            ["#8e2f2f", "#2f5f8e", "#3c7a45", "#b0782a", "#5d3f86"][i],
            title,
          ),
        ),
      ),
      openCarton(7, [
        ...["Maps", "Birds", "Tides", "Bread", "Rivers"].map((title, i) =>
          pack.book(
            180 + i * 122,
            200,
            ["#8e2f2f", "#2f5f8e", "#3c7a45", "#b0782a", "#5d3f86"][i],
            title,
          ),
        ),
        pack.remote(780, 390),
      ]),
    ],
  },
  "two-glasses-of-six": {
    boxNumber: 31,
    roomKind: "kitchen",
    planned: [planned(4, "Drinking glasses", 6, true, 3, 6)],
    expected: [{ ref: 4, label: "Drinking glasses", quantity: 2 }],
    guidance: ["fragile", "uncertain"],
    views: [openCarton(31, [pack.glass(340, 330), pack.glass(580, 330)])],
  },
};
for (const [id, { views, ...session }] of Object.entries(cartons)) {
  const folder = join(root, "box_contents_step", id);
  const steps = views.map((view, i) => {
    save(join(folder, `view-${i}.jpg`), view);
    return {
      images: [`view-${i}.jpg`],
      script: { recordContents: [], guides: [], questions: [], notes: [], boxStatus: null },
    };
  });
  json(join(folder, "session.json"), { ...session, steps });
}
rmSync(work, { recursive: true, force: true });
