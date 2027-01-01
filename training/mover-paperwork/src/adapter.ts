/**
 * Unpacks what AutoScientist hands over (a PEFT LoRA adapter in a tar) and rewrites it the way MLX
 * reads one, so the tuned model runs on a Mac. The same numbers, with each half turned on its side
 * and other names. After the converter in Sweet Walk (model/adaption.mjs), by the same authors.
 */
import { mkdirSync, writeFileSync } from "node:fs";
import { basename, join } from "node:path";
import { gunzipSync, zstdDecompressSync } from "node:zlib";

const ZSTANDARD = 0xfd2fb528;

/** The named files of a compressed tar, and nothing else in it. */
export function unpack(archive: Buffer, names: readonly string[]): Map<string, Buffer> {
  const zstd = archive.length > 4 && archive.readUInt32LE(0) === ZSTANDARD;
  const tar = zstd ? zstdDecompressSync(archive) : gunzipSync(archive);
  const text = (from: number, size: number) =>
    tar
      .toString("latin1", from, from + size)
      .replace(/\0.*$/s, "")
      .trim();
  const out = new Map<string, Buffer>();
  for (let at = 0; at + 512 <= tar.length && tar[at]; ) {
    const name = basename(text(at, 100));
    const size = Number.parseInt(text(at + 124, 12), 8) || 0;
    const plainFile = ["", "0"].includes(text(at + 156, 1));
    if (plainFile && names.includes(name)) out.set(name, tar.subarray(at + 512, at + 512 + size));
    at += 512 + Math.ceil(size / 512) * 512;
  }
  for (const name of names)
    if (!out.has(name)) throw new Error(`There is no ${name} in the archive`);
  return out;
}

interface PeftConfig {
  readonly peft_type?: string;
  readonly r: number;
  readonly lora_alpha: number;
  readonly use_rslora?: boolean;
  readonly bias?: string;
  readonly [other: string]: unknown;
}
interface TensorAt {
  readonly dtype: string;
  readonly shape: readonly number[];
  readonly data_offsets: readonly [number, number];
}

const LAYER =
  /^base_model\.model\.(?:model\.)?(?:language_model\.)?(?:model\.)?layers\.(\d+)\.(.+)\.lora_(A|B)(?:\.default)?\.weight$/;

export function toMlx(config: PeftConfig, tensors: Buffer): { config: object; tensors: Buffer } {
  const odd = ["use_dora", "modules_to_save", "rank_pattern", "alpha_pattern"].filter((key) => {
    const value = config[key];
    return value === true || (typeof value === "object" && Object.keys(value ?? {}).length > 0);
  });
  if (config.peft_type !== "LORA" || odd.length > 0 || !["none", undefined].includes(config.bias)) {
    throw new Error(`This isn't a plain LoRA adapter: ${odd.join(", ") || config.peft_type}`);
  }
  const size = Number(tensors.readBigUInt64LE(0));
  const head = JSON.parse(tensors.toString("utf8", 8, 8 + size)) as Record<string, TensorAt>;
  const body = tensors.subarray(8 + size);
  const keys = new Set<string>();
  const layers = new Set<number>();
  const names: Record<string, TensorAt> = {};
  const parts: Buffer[] = [];
  let end = 0;
  for (const [name, part] of Object.entries(head)) {
    // The model can also see. Nobody asks it to here.
    if (name === "__metadata__" || name.includes("visual")) continue;
    const found = LAYER.exec(name);
    const [rows = 0, columns = 0] = part.shape;
    if (!found) throw new Error(`A layer that can't be placed: ${name}`);
    const [, layer = "", key = "", half = ""] = found;
    const was = body.subarray(part.data_offsets[0], part.data_offsets[1]);
    const wide = was.length / rows / columns;
    const turned = Buffer.allocUnsafe(was.length);
    for (let i = 0; i < rows; i++) {
      for (let j = 0; j < columns; j++) {
        const from = (i * columns + j) * wide;
        was.copy(turned, (j * rows + i) * wide, from, from + wide);
      }
    }
    keys.add(key);
    layers.add(Number(layer));
    names[`language_model.model.layers.${layer}.${key}.lora_${half.toLowerCase()}`] = {
      dtype: part.dtype,
      shape: [columns, rows],
      data_offsets: [end, end + turned.length],
    };
    end += turned.length;
    parts.push(turned);
  }
  const header = JSON.stringify(names);
  const text = Buffer.from(header.padEnd(Math.ceil(header.length / 8) * 8));
  const length = Buffer.alloc(8);
  length.writeBigUInt64LE(BigInt(text.length));
  const { r: rank, lora_alpha: alpha } = config;
  return {
    config: {
      fine_tune_type: "lora",
      num_layers: Math.max(...layers) + 1,
      lora_parameters: {
        rank,
        scale: config.use_rslora ? alpha / Math.sqrt(rank) : alpha / rank,
        dropout: 0,
        keys: [...keys],
      },
    },
    tensors: Buffer.concat([length, text, ...parts]),
  };
}

export function saveForMlx(archive: Buffer, folder: string): void {
  const files = unpack(archive, ["adapter_config.json", "adapter_model.safetensors"]);
  const read = (name: string) => files.get(name) ?? Buffer.alloc(0);
  const made = toMlx(
    JSON.parse(read("adapter_config.json").toString("utf8")) as PeftConfig,
    read("adapter_model.safetensors"),
  );
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, "adapter_config.json"), `${JSON.stringify(made.config, null, 2)}\n`);
  writeFileSync(join(folder, "adapters.safetensors"), made.tensors);
}
