import assert from "node:assert/strict";
import { globSync, readFileSync } from "node:fs";
import { test } from "node:test";

const root = new URL("../", import.meta.url).pathname;

// A closing page reads its value once more after the value is cleared, and these two stop the app then.
// Room review did, every time someone left it.
const unwraps = /\bBinding\(\s*(?:self\.)?\$[\w.]+\s*\)|\$[A-Za-z_][\w.]*!(?!=)/;

test("no screen edits an optional value through a link that stops the app when it's cleared", () => {
  assert.match("if let linked = Binding($review) {", unwraps);
  assert.match("Editor(text: $draft.note!)", unwraps);
  assert.doesNotMatch("Toggle(isOn: $draft.on)", unwraps);
  assert.doesNotMatch("Binding(get: { review ?? last }, set: { review = $0 })", unwraps);
  const files = globSync("ios/Homer/**/*.swift", { cwd: root });
  assert.ok(files.length > 100, `${files.length} files`);
  const found = files.flatMap((file) =>
    readFileSync(root + file, "utf8")
      .split("\n")
      .flatMap((line, i) => (unwraps.test(line.replace(/\/\/.*/, "")) ? [`${file}:${i + 1}`] : [])),
  );
  assert.deepEqual(found, []);
});

// Every ToolbarItem's own text, found by counting its braces.
const barItems = (source) =>
  [...source.matchAll(/\bToolbarItem(?:Group)?\s*(?:\([^)]*\)\s*)?\{/g)].map((match) => {
    let depth = 0;
    let end = match.index + match[0].length - 1;
    do {
      if (source[end] === "{") depth += 1;
      if (source[end] === "}") depth -= 1;
      end += 1;
    } while (depth > 0 && end < source.length);
    return {
      line: source.slice(0, match.index).split("\n").length,
      text: source.slice(match.index, end),
    };
  });

// "Keep" looked ready to tap before a count was typed, because the sheet had the page's text colour.
test("a title bar button that's off looks off", () => {
  const plain =
    "ToolbarItem(placement: .confirmationAction) { Button(name) { save() }.disabled(busy) }";
  assert.match(barItems(plain)[0].text, /\.disabled\(/);
  const files = globSync("ios/Homer/**/*.swift", { cwd: root });
  const items = files.flatMap((file) =>
    barItems(readFileSync(root + file, "utf8")).map((item) => ({
      ...item,
      at: `${file}:${item.line}`,
    })),
  );
  assert.ok(items.length > 100, `${items.length} title bar items`);
  assert.deepEqual(
    items.filter((item) => /\.disabled\(/.test(item.text)).map((item) => item.at),
    [],
  );
});

// What a modifier is attached to: back over other modifiers and whole brackets to the line that starts it.
const host = (lines, i) => {
  let k = i;
  let open = 0;
  do {
    k -= 1;
    open += (lines[k].match(/[)}\]]/g) ?? []).length - (lines[k].match(/[({[]/g) ?? []).length;
  } while (k > 0 && (open > 0 || !lines[k].trim() || /^([.})\]]|\/\/)/.test(lines[k].trim())));
  return lines[k].trim();
};
const eachLine = (visit) =>
  globSync("ios/Homer/**/*.swift", { cwd: root }).flatMap((file) => {
    const lines = readFileSync(root + file, "utf8").split("\n");
    return lines.flatMap((line, i) => (visit(lines, line, i) ? [`${file}:${i + 1}`] : []));
  });

// Three "Done" buttons sat above the keyboard while typing a count: one for each row of the section.
test("a bar above the keyboard belongs to one view, not to every row of a section", () => {
  const repeated = (lines, line, i) => {
    if (!line.includes("placement: .keyboard")) return false;
    let bar = i;
    while (!lines[bar].includes(".toolbar")) bar -= 1;
    return /^(Section|ForEach)\b/.test(host(lines, bar));
  };
  const old = [
    "Section {",
    "  A()",
    "}",
    ".toolbar {",
    "  ToolbarItemGroup(placement: .keyboard) {",
  ];
  assert.ok(repeated(old, old[4], 4));
  assert.deepEqual(eachLine(repeated), []);
});

// On iOS 26 a page opened from a button on an opened page lost what was typed on it at the first menu or
// question. OpenedPages.swift opens every page from the root of the one below instead.
test("pages are opened with openSheet and openCover", () => {
  const direct = eachLine((_, line) => /\.(sheet|fullScreenCover)\(/.test(line));
  assert.deepEqual(
    direct.filter((place) => !place.includes("OpenedPages.swift")),
    [],
  );
});

// On iPad a number pad closes at the next touch, and a button touched in a page's window was never pressed.
// Keyboards.swift gives those fields a keyboard that stays.
test("fields choose their keyboard with keyboard(), which knows about iPad", () => {
  const direct = eachLine((_, line) => /\.keyboardType\(/.test(line));
  assert.deepEqual(
    direct.filter((place) => !place.includes("Keyboards.swift")),
    [],
  );
});

// Each button drawn without a style of its own, from its first word to the style, found by counting brackets back.
const bareButtons = (source) =>
  [...source.matchAll(/\.buttonStyle\(\.(plain|borderless)\)/g)].flatMap((style) => {
    let depth = 0;
    for (let i = style.index - 1; i >= 0; i -= 1) {
      if (")}]".includes(source[i])) depth += 1;
      if ("([{".includes(source[i])) depth -= 1;
      if (depth < 0) return [];
      if (depth > 0 || /\w/.test(source[i - 1] ?? "")) continue;
      if (/^(HStack|VStack|Section|ForEach|Group|layout)\b/.test(source.slice(i, i + 12)))
        return [];
      if (/^(Button|NavigationLink|Link|ShareLink|Menu)\b/.test(source.slice(i, i + 16)))
        return [
          {
            line: source.slice(0, i).split("\n").length,
            plain: style[1] === "plain",
            text: source.slice(i, style.index),
          },
        ];
    }
    return [];
  });
// A row is a stack, or words that stretch. It has to reach the end of its line, and a plain one takes no taps
// on its blank part until it's filled or given a shape.
const misses = ({ text, plain }) => {
  const stretched = /\bSpacer\(|maxWidth:\s*[^,)]*\.infinity/.test(text);
  const filled = /\.contentShape\(|\.homerSurface\(\)|\.background\(/.test(text);
  const stack = /\b[HV]Stack\b/.test(text) && !/\.fixedSize\(\)/.test(text);
  return (plain && stretched && !filled) || (stack && !stretched);
};

// A photo's row on the packing page was as wide as the page and only its picture and words could be tapped.
test("a row takes a tap anywhere on it", () => {
  const row = (label, style = "plain") =>
    bareButtons(`Button { open() } label: { ${label} }.buttonStyle(.${style})`)[0];
  assert.ok(misses(row("HStack { Image(a) Text(b) }.frame(minHeight: 52)")));
  assert.ok(misses(row("HStack { Image(a) Text(b) }.frame(minHeight: 52)", "borderless")));
  assert.ok(misses(row("HStack { Text(b) Spacer() }")));
  assert.ok(!misses(row("HStack { Text(b) Spacer() }", "borderless")));
  assert.ok(misses(row("Text(b).frame(maxWidth: .infinity)")));
  assert.ok(!misses(row("HStack { Text(b) Spacer() }.contentShape(Rectangle())")));
  assert.ok(!misses(row('Label("Edit", systemImage: a)')));
  const buttons = globSync("ios/Homer/**/*.swift", { cwd: root }).flatMap((file) =>
    bareButtons(readFileSync(root + file, "utf8")).map((button) => ({
      ...button,
      at: `${file}:${button.line}`,
    })),
  );
  assert.ok(buttons.length > 50, `${buttons.length} buttons`);
  assert.deepEqual(
    buttons.filter((button) => misses(button)).map((button) => button.at),
    [],
  );
});

// Decoding holds its thread while it waits for helpers. Several photos at once took every thread there was.
test("photos are decoded at the photo desk, not on the threads the rest of the app needs", () => {
  const decode =
    /(?<!struct |enum |extension )\bInspectionPhoto\((?!\))|\.forGrid\(|InspectionPhoto\.printedInventory\(/;
  const loose = globSync("ios/Packages/HomerData/Sources/**/*.swift", { cwd: root }).flatMap(
    (file) => {
      const lines = readFileSync(root + file, "utf8").split("\n");
      return lines.flatMap((line) =>
        decode.test(line) && !line.includes("PhotoDesk.shared.run")
          ? [`${file.split("/").pop()}: ${line.trim()}`]
          : [],
      );
    },
  );
  // These two are private and only built at the desk. The third checks one bundled example.
  assert.deepEqual(loose.sort(), [
    "InspectionPhotoFiles.swift: display = try InspectionPhoto(bytes)",
    "RoomPhoto.swift: ready = try? InspectionPhoto(image.imageData)",
    "RoomPhoto.swift: var ready = try? InspectionPhoto(image.imageData)",
    "ScannerExamples.swift: let result = try? InspectionPhoto(data), result.image.width == 640, result.image.height == 480",
  ]);
});
