/**
 * Loads a task's eval corpus (docs/architecture/ai-layer.md, "Evals": "corpus/<task>/<caseId>/
 * holds input/, expected.json and notes.md"). Both Phase 1b tasks share the same input shape
 * (DocumentText), so one loader covers both - only the expected-output type varies per task.
 */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { splitPages } from "@homer/ai";
import type {
  DocumentText,
  InventoryFromCaptureImage,
  InventoryFromCaptureInput,
  PackingGuidanceInput,
  RoomKind,
  RoomPlanSummary,
} from "@homer/contracts";
import { validate } from "@homer/contracts";
import { readJpegDimensions } from "./jpeg";
import type { EvalCase } from "./types";

export function loadCorpusCases<E>(corpusRoot: string, task: string): EvalCase<DocumentText, E>[] {
  const taskRoot = join(corpusRoot, task);
  return readdirSync(taskRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort()
    .map((caseId) => {
      const casePath = join(taskRoot, caseId);
      const text = readFileSync(join(casePath, "input", "text.txt"), "utf8").trimEnd();
      const expected = JSON.parse(readFileSync(join(casePath, "expected.json"), "utf8")) as E;
      const input: DocumentText = { text, pageCount: splitPages(text).length };
      return { id: caseId, input, expected };
    });
}

/** `input/meta.json` for an inventory_from_capture corpus case - everything
 * InventoryFromCaptureInput needs beyond the images themselves (packages/evals/corpus/
 * inventory_from_capture/README.md). */
interface InventoryCorpusMeta {
  readonly roomKind: RoomKind;
  readonly roomPlanSummary: RoomPlanSummary | null;
}

const JPEG_EXTENSIONS = [".jpg", ".jpeg"];

/**
 * Loads inventory_from_capture's eval corpus - same `<task>/<caseId>/` layout as
 * `loadCorpusCases`, but `input/` holds `images/*.jpg` (loaded in filename-sorted order, each
 * one's `index` set to its position and its `widthPx`/`heightPx` read straight from its own
 * JPEG bytes via `readJpegDimensions` - never hand-maintained separately from the image) and
 * `meta.json` (`InventoryCorpusMeta`) instead of a single `text.txt`. Used for both the
 * committed smoke corpus (`packages/evals/corpus/`) and the owner's private one
 * (`packages/evals/corpus-private/`, gitignored) - same shape, different root. Returns an empty
 * array (not a thrown error) when `corpusRoot/task` does not exist at all, so callers can use an
 * empty result to mean "no private corpus yet" (packages/evals/src/run-command.ts).
 */
export function loadInventoryCorpusCases<E>(
  corpusRoot: string,
  task: string,
): EvalCase<InventoryFromCaptureInput, E>[] {
  const taskRoot = join(corpusRoot, task);
  if (!existsSync(taskRoot)) return [];
  return readdirSync(taskRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort()
    .map((caseId) => {
      const casePath = join(taskRoot, caseId);
      const meta = JSON.parse(
        readFileSync(join(casePath, "input", "meta.json"), "utf8"),
      ) as InventoryCorpusMeta;
      const imagesDir = join(casePath, "input", "images");
      const imageFiles = readdirSync(imagesDir)
        .filter((file) => JPEG_EXTENSIONS.some((ext) => file.toLowerCase().endsWith(ext)))
        .sort();
      const images: InventoryFromCaptureImage[] = imageFiles.map((file, index) => {
        const bytes = readFileSync(join(imagesDir, file));
        const { widthPx, heightPx } = readJpegDimensions(bytes);
        return {
          index,
          mediaType: "image_jpeg",
          data: bytes.toString("base64"),
          widthPx,
          heightPx,
        };
      });
      const expected = JSON.parse(readFileSync(join(casePath, "expected.json"), "utf8")) as E;
      const input: InventoryFromCaptureInput = {
        roomKind: meta.roomKind,
        images,
        roomPlanSummary: meta.roomPlanSummary,
      };
      return { id: caseId, input, expected };
    });
}

/**
 * Loads packing_guidance's eval corpus (docs/briefs/core-2-3-packing.md Core 3) - same
 * `<task>/<caseId>/` layout as `loadCorpusCases`, but `input/` holds a single `input.json` (the
 * full `PackingGuidanceInput` - no images; these synthetic cases are text-only, since a photo's
 * vision behavior is already covered by inventory_from_capture's own corpus) instead of
 * `text.txt`. Returns an empty array (not a thrown error) when `corpusRoot/task` does not exist,
 * mirroring `loadInventoryCorpusCases` - there is no private corpus for this task yet.
 */
export function loadPackingGuidanceCorpusCases<E>(
  corpusRoot: string,
  task: string,
): EvalCase<PackingGuidanceInput, E>[] {
  const taskRoot = join(corpusRoot, task);
  if (!existsSync(taskRoot)) return [];
  return readdirSync(taskRoot, { withFileTypes: true })
    .filter((entry) => entry.isDirectory())
    .map((entry) => entry.name)
    .sort()
    .map((caseId) => {
      const casePath = join(taskRoot, caseId);
      const parsed = validate<PackingGuidanceInput>(
        "PackingGuidanceInput",
        JSON.parse(readFileSync(join(casePath, "input", "input.json"), "utf8")),
      );
      if (!parsed.valid) throw new Error(`Invalid packing input in ${caseId}`);
      const input = parsed.data;
      const expected = JSON.parse(readFileSync(join(casePath, "expected.json"), "utf8")) as E;
      return { id: caseId, input, expected };
    });
}
