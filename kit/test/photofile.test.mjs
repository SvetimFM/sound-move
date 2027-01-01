import assert from "node:assert/strict";
import test from "node:test";
import * as Picture from "../src/photofile.mjs";

// Solid 64 × 48 swatches from ppmmake piped through cjpeg -optimize / pnmtopng.
// These exercise the local header checks. Browser decoding is a separate device check.
const jpeg = Buffer.from(
  "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAAwAEADASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAb/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFgEBAQEAAAAAAAAAAAAAAAAAAAMF/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AkgEmYAAAAAAAAAAAAAAAAAAAAAA//9k=",
  "base64",
);
const png = Buffer.from(
  "iVBORw0KGgoAAAANSUhEUgAAAEAAAAAwAQMAAACbhe5cAAAAA1BMVEU2ZEj+CsP5AAAADklEQVQYlWNgGAVDCQAAAbAAAZoYlOgAAAAASUVORK5CYII=",
  "base64",
);
const file = (bytes = jpeg, type = "image/jpeg") =>
  new File([bytes], "private-household-photo.JPG", { type });

test("recognizes bytes even without a supplied type and respects offsets", () => {
  for (const [bytes, mime] of [
    [jpeg, "image/jpeg"],
    [png, "image/png"],
  ]) {
    const view = Buffer.concat([new Uint8Array(7), bytes, bytes]).subarray(7, 7 + bytes.length);
    for (const t of [mime, ""])
      assert.deepEqual(Picture.inspect(view, t), { mime, width: 64, height: 48 });
    for (const t of [
      "image/heic",
      "image/svg+xml",
      "image/gif",
      "application/pdf",
      mime === "image/png" ? "image/jpeg" : "image/png",
    ])
      assert.throws(() => Picture.inspect(bytes, t), /picture/);
    for (let n = 0; n < bytes.length; n++)
      assert.throws(() => Picture.inspect(bytes.subarray(0, n)), /picture/);
  }
});
test("bounded still images only, even if a file picker allowed a misleading extension", async () => {
  const mistaken = [
    Buffer.from("<svg onload='bad()'>".repeat(5)),
    Buffer.alloc(512),
    Buffer.concat([png, png]),
  ];
  for (const kind of ["acTL", "fcTL", "fdAT", "IHDR"]) {
    const chunk = Buffer.alloc(12);
    chunk.write(kind, 4);
    mistaken.push(Buffer.concat([png.subarray(0, 33), chunk, png.subarray(33)]));
  }
  for (const [width, height] of [
    [0, 54],
    [54, 1],
    [31, 55],
    [11500, 44],
    [5000, 5000],
    [8192, 8192],
  ]) {
    const p = Buffer.from(png);
    p.writeUInt32BE(width, 16);
    p.writeUInt32BE(height, 20);
    mistaken.push(p);
    const j = Buffer.from(jpeg);
    const sof = j.indexOf(Buffer.from([255, 192]));
    assert.ok(sof > 2);
    j.writeUInt16BE(width, sof + 7);
    j.writeUInt16BE(height, sof + 5);
    mistaken.push(j);
  }
  const over = Buffer.from(jpeg);
  over.writeUInt16BE(65535, 4);
  mistaken.push(over);
  const bad = Buffer.from(jpeg);
  bad[3] = 0xd9;
  mistaken.push(bad);
  const reader = new Picture.Reader();
  let attempts = 0;
  const unexpected = () => attempts++;
  for (const bytes of mistaken) {
    assert.throws(() => Picture.inspect(bytes), /picture/);
    assert.equal(await reader.read(file(bytes, ""), unexpected, unexpected), "picture");
  }
  for (const size of [-1, 1, 0.2, NaN, Picture.maxBytes + 1]) {
    assert.equal(await reader.read({ size, slice: unexpected }, unexpected, unexpected), "picture");
  }
  assert.equal(
    await reader.read(
      { ...file(), size: jpeg.length + 1, slice: () => file() },
      unexpected,
      unexpected,
    ),
    "picture",
  );
  assert.equal(attempts, 0);
});
test("EXIF rotation stays proportional and inconsistent decoder results stop", () => {
  const header = { width: 6000, height: 4000 };
  assert.deepEqual(Picture.displaySize(header, header), { width: 1600, height: 1067 });
  assert.deepEqual(Picture.displaySize({ width: 4000, height: 6000 }, header), {
    width: 1067,
    height: 1600,
  });
  for (const width of [0, 1, 6000.01, 5999, Infinity, NaN])
    assert.throws(() => Picture.displaySize({ width, height: 4000 }, header));
});
test("no decoder, bad decoder, bad surface and a late reply always release the read", async () => {
  const reader = new Picture.Reader();
  let closed = 0;
  const bitmap = () => ({
    width: 64,
    height: 48,
    close() {
      closed++;
    },
  });
  const painted = [];
  const draw = (_, dims) => painted.push(dims);
  assert.equal(await reader.read(file(), draw, null), "unsupported");
  assert.equal(
    await reader.read(file(), draw, () => {
      throw new Error("private name");
    }),
    "picture",
  );
  assert.equal(await reader.read(file(), draw, () => ({ ...bitmap(), height: 400 })), "picture");
  assert.equal(
    await reader.read(
      file(),
      () => {
        throw new Error("draw");
      },
      bitmap,
    ),
    "picture",
  );
  assert.equal(closed, 2);
  const start = Promise.withResolvers();
  const pending = Promise.withResolvers();
  const first = reader.read(file(), draw, (blob) => {
    start.resolve(blob);
    return pending.promise;
  });
  const blob = await start.promise;
  assert.equal(blob.type, "image/jpeg");
  assert.equal(blob.name, undefined);
  assert.equal(reader.busy, true);
  assert.equal(await reader.read(file(png, "image/png"), draw, bitmap), "ready");
  pending.resolve(bitmap());
  assert.equal(await first, null);
  assert.deepEqual(painted, [{ width: 64, height: 48 }]);
  assert.equal(closed, 4);
  assert.equal(reader.busy, false);
});
test("hiding the page during byte selection or during bitmap decoding cancels the callback", async () => {
  const reader = new Picture.Reader();
  let calls = 0;
  const touch = () => calls++;
  const first = reader.read(file(), touch, touch);
  reader.cancel();
  assert.equal(await first, null);
  const started = Promise.withResolvers();
  const done = Promise.withResolvers();
  const second = reader.read(file(), touch, () => {
    started.resolve();
    return done.promise;
  });
  await started.promise;
  reader.cancel();
  let closed = false;
  done.resolve({
    close() {
      closed = true;
    },
  });
  assert.equal(await second, null);
  assert.equal(closed, true);
  assert.equal(calls, 0);
  assert.equal(reader.busy, false);
});
