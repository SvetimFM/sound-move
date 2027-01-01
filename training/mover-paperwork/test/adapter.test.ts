import { gzipSync, zstdCompressSync } from "node:zlib";
import { describe, expect, it } from "vitest";
import { toMlx, unpack } from "../src/adapter";

function safetensors(entries: Record<string, { shape: number[]; values: number[] }>): Buffer {
  const head: Record<string, unknown> = {};
  const parts: Buffer[] = [];
  let end = 0;
  for (const [name, { shape, values }] of Object.entries(entries)) {
    const body = Buffer.from(new Float32Array(values).buffer);
    head[name] = { dtype: "F32", shape, data_offsets: [end, end + body.length] };
    end += body.length;
    parts.push(body);
  }
  const text = Buffer.from(JSON.stringify(head));
  const length = Buffer.alloc(8);
  length.writeBigUInt64LE(BigInt(text.length));
  return Buffer.concat([length, text, ...parts]);
}
function tar(name: string, body: Buffer): Buffer {
  const header = Buffer.alloc(512);
  header.write(name, 0);
  header.write(body.length.toString(8).padStart(11, "0"), 124);
  header.write("0", 156);
  const padding = Buffer.alloc(Math.ceil(body.length / 512) * 512 - body.length);
  return Buffer.concat([header, body, padding, Buffer.alloc(1024)]);
}
const layer = "base_model.model.model.language_model.layers.3.mlp.up_proj.lora_A.weight";
const config = { peft_type: "LORA", r: 2, lora_alpha: 4, bias: "none" };

describe("a tuned adapter", () => {
  it("is unpacked from either kind of archive", () => {
    const body = Buffer.from("hello");
    for (const press of [gzipSync, zstdCompressSync]) {
      expect(unpack(press(tar("out/a.json", body)), ["a.json"]).get("a.json")).toEqual(body);
    }
    expect(() => unpack(gzipSync(tar("a.json", body)), ["b.json"])).toThrow(/no b.json/);
  });
  it("keeps its numbers, turned on their side and under MLX's names", () => {
    const made = toMlx(
      config,
      safetensors({ [layer]: { shape: [2, 3], values: [1, 2, 3, 4, 5, 6] } }),
    );
    const size = Number(made.tensors.readBigUInt64LE(0));
    const head = JSON.parse(made.tensors.toString("utf8", 8, 8 + size));
    const name = "language_model.model.layers.3.mlp.up_proj.lora_a";
    expect(head[name].shape).toEqual([3, 2]);
    const body = made.tensors.subarray(8 + size);
    const numbers = [0, 1, 2, 3, 4, 5].map((index) => body.readFloatLE(index * 4));
    expect(numbers).toEqual([1, 4, 2, 5, 3, 6]);
    expect(made.config).toMatchObject({ num_layers: 4, lora_parameters: { rank: 2, scale: 2 } });
  });
  it("is refused when it isn't plain LoRA or has a layer nobody knows", () => {
    expect(() => toMlx({ ...config, use_dora: true }, safetensors({}))).toThrow(/plain LoRA/);
    expect(() =>
      toMlx(config, safetensors({ "model.head.weight": { shape: [1, 1], values: [1] } })),
    ).toThrow(/can't be placed/);
  });
});
