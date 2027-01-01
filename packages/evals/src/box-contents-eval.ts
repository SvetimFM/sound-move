import { readdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import {
  AdapterError,
  AllCandidatesFailedError,
  boxContentsStep,
  type Candidate,
  type ModelAdapter,
  packingTextKey,
  reviewBoxStep,
  TaskTimeoutError,
  validatePackingContext,
} from "@homer/ai";
import {
  type BoxContentsStepInput,
  type BoxContentsStepOutput,
  type BoxPlannedItem,
  type RoomKind,
  validateFirstError,
} from "@homer/contracts";
import { runEvalTask } from "./metered-adapter";

export interface BoxSession {
  id: string;
  boxNumber: number;
  roomKind: RoomKind;
  planned: BoxPlannedItem[];
  expected: { ref: number | null; label: string; quantity: number }[];
  guidance: ("heavy" | "fragile" | "uncertain")[];
  steps: { images: string[]; script: BoxContentsStepOutput; decisions?: PackingDecision }[];
}

export interface PackingDecision {
  tips?: { text: string; outcome: "done" | "skipped" }[];
  questions?: { question: string; answer: string | null }[];
}

// A branch of a scripted session follows prompts the model actually
// supplied. A skipped or unmatched question never produces an answer.
function decisions(session: BoxSession, results: BoxContentsStepOutput[], strict = false) {
  const guidanceHistory: string[] = [];
  const answers: BoxContentsStepInput["answers"] = [];
  const retired = new Set<string>();
  const closed = new Set<string>();
  let used = 0;
  for (const [i, result] of results.entries()) {
    const plan = session.steps[i]?.decisions;
    const tips = new Map(result.guides.map((text) => [packingTextKey(text), text.trim()]));
    const questions = new Map(result.questions.map((q) => [packingTextKey(q.question), q]));
    const invalid = () => {
      if (strict) throw new Error("Carton decision is missing, duplicated or inconsistent");
    };
    for (const tap of plan?.tips ?? []) {
      const key = packingTextKey(tap.text);
      const text = tips.get(key);
      if (!text || retired.has(key) || !["done", "skipped"].includes(tap.outcome)) {
        invalid();
        continue;
      }
      retired.add(key);
      guidanceHistory.push(`${tap.outcome === "done" ? "Done" : "Skipped"} · ${text}`);
      used++;
    }
    for (const tap of plan?.questions ?? []) {
      const key = packingTextKey(tap.question);
      const q = questions.get(key);
      if (!q || closed.has(key) || (tap.answer !== null && !q.options.includes(tap.answer))) {
        invalid();
        continue;
      }
      closed.add(key);
      if (tap.answer !== null)
        answers.push({
          questionId: `q${answers.length + 1}`,
          question: q.question,
          answer: tap.answer,
        });
      used++;
    }
  }
  return { answers: answers.slice(-12), guidanceHistory: guidanceHistory.slice(-20), closed, used };
}

function validGroundTruth(session: BoxSession) {
  const expected = new Set<string>();
  if (
    !Array.isArray(session.expected) ||
    !session.expected.length ||
    !Array.isArray(session.guidance) ||
    session.guidance.some((g) => !["heavy", "fragile", "uncertain"].includes(g)) ||
    new Set(session.guidance).size !== session.guidance.length ||
    session.steps.length < 1 ||
    session.steps.length > 20
  )
    return false;
  for (const line of session.expected) {
    const key = line.ref === null ? `loose:${packingTextKey(line.label)}` : `ref:${line.ref}`;
    if (
      !packingTextKey(line.label) ||
      expected.has(key) ||
      !Number.isInteger(line.quantity) ||
      line.quantity < 1 ||
      line.quantity > 10000
    )
      return false;
    expected.add(key);
  }
  return true;
}

export function loadBoxSessions(root: string): BoxSession[] {
  const folder = join(root, "box_contents_step");
  return readdirSync(folder, { withFileTypes: true })
    .filter((d) => d.isDirectory())
    .sort((a, b) => a.name.localeCompare(b.name))
    .map(({ name: id }) => {
      const session = JSON.parse(
        readFileSync(join(folder, id, "session.json"), "utf8"),
      ) as BoxSession;
      session.id = id;
      if (!validGroundTruth(session))
        throw new Error("Invalid step count, guidance or ground truth");
      const planned = new Map(session.planned.map((item) => [item.ref, item]));
      if (
        session.expected.some(
          (line) => line.ref !== null && planned.get(line.ref)?.label !== line.label,
        )
      )
        throw new Error("Broken planned reference");
      const reviewed: BoxContentsStepOutput[] = [];
      for (const [stepIndex, step] of session.steps.entries()) {
        step.images = step.images.map((name) => {
          if (!/^[a-zA-Z0-9_-]+\.jpe?g$/.test(name)) throw new Error("Invalid image filename");
          return readFileSync(join(folder, id, name)).toString("base64");
        });
        const input = stepInput(session, stepIndex, reviewed);
        if (
          !validateFirstError("BoxContentsStepInput", input).valid ||
          validatePackingContext(input) ||
          !validateFirstError("BoxContentsStepOutput", step.script).valid
        )
          throw new Error("Invalid box session");
        reviewed.push(reviewBoxStep(step.script, input).output);
      }
      decisions(session, reviewed, true);
      return session;
    });
}

export function stepInput(
  session: BoxSession,
  stepIndex: number,
  results: BoxContentsStepOutput[],
): BoxContentsStepInput {
  const step = session.steps[stepIndex];
  if (!step) throw new Error("Unknown step");
  const { answers, guidanceHistory } = decisions(session, results);
  const seen = results.flatMap((result) => result.recordContents);
  return {
    boxNumber: session.boxNumber,
    roomKind: session.roomKind,
    stepIndex,
    frames: step.images.map((data, index) => ({
      index,
      data,
      mediaType: "image_jpeg",
      respondingToGuidanceId: null,
    })),
    planned: session.planned,
    seenRefs: [...new Set(seen.flatMap((line) => (line.itemRef === null ? [] : [line.itemRef])))],
    looseDescriptions: seen
      .filter((line) => line.itemRef === null)
      .map((line) => line.label)
      .slice(-50),
    guidanceHistory,
    answers,
    notes: results.flatMap((result) => result.notes).slice(-12),
  };
}

export function boxScore(session: BoxSession, outputs: BoxContentsStepOutput[]) {
  // Match one observed line to at most one expected line. A wrong
  // box, missing view or wrong quantity never earns partial credit.
  const left = new Set(session.expected.keys());
  let hits = 0,
    count = 0;
  const adviceLines: string[] = [];
  let clarified = false;
  for (const [i, output] of outputs.entries()) {
    const step = session.steps[i];
    count += output.recordContents.length;
    if (!step) continue;
    for (const line of output.recordContents) {
      if (
        line.boxNumber !== session.boxNumber ||
        !Number.isInteger(line.frameIndex) ||
        !step.images[line.frameIndex]
      )
        continue;
      for (const index of left) {
        const expected = session.expected[index];
        if (
          expected &&
          expected.ref === line.itemRef &&
          expected.quantity === line.quantity &&
          packingTextKey(expected.label) === packingTextKey(line.label)
        ) {
          hits++;
          left.delete(index);
          break;
        }
      }
    }
    adviceLines.push(
      ...output.guides.filter(
        (text) => !/\b(?:no|not|never|skip|avoid|unnecessary|without|don['’]t)\b/i.test(text),
      ),
    );
    clarified ||= output.questions.some(
      (entry) =>
        /\b(?:all|how many|any more|whole|complete|still packing|remaining|inside|packed|missing)\b/iu.test(
          entry.question,
        ) && new Set(entry.options.map(packingTextKey)).size >= 2,
    );
  }
  // These rules test visible instructions, never suitability or safety.
  // "Heavy" or "fragile" on its own is a description.
  const hitsAdvice = {
    heavy: adviceLines.some((text) =>
      /\b(?:split|weigh|redistribute|divide|use (?:a |two )?(?:smaller|second|lighter|another) box|(?:move|take|put|separate|pack)\b.*\b(?:second|another|different|smaller) box)\b/iu.test(
        text,
      ),
    ),
    fragile: adviceLines.some((text) =>
      /\b(?:pad|wrap|cushion|protect|(?:use|add|check|place)\b.*\b(?:paper|padding|dividers?|cushioning))\b/iu.test(
        text,
      ),
    ),
    uncertain: clarified,
  };
  const needed = session.guidance;
  return {
    recall: session.expected.length ? hits / session.expected.length : 1,
    precision: count ? hits / count : session.expected.length ? 0 : 1,
    advice: needed.length ? needed.filter((key) => hitsAdvice[key]).length / needed.length : 1,
  };
}

export async function replayBoxes(
  sessions: BoxSession[],
  candidates: readonly Candidate[],
  adapters: Record<string, ModelAdapter>,
) {
  const rows = [
    "# Packing one box",
    "",
    "Each row is one complete session. Recall and precision require an exact line, quantity and planned reference. Advice checks for requested padding, weight guidance and clarification. Cost includes all attempts on the box. Decisions count only scripted taps on matching prompts. Advice is an English wording check. It cannot establish safety.",
    "",
    "| Candidate | Box | Steps | Recall | Precision | Advice | Cost USD | Rejected | Failures | Decisions |",
    "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
  ];
  for (const candidate of candidates) {
    for (const [indexInReport, session] of sessions.entries()) {
      const outputs: BoxContentsStepOutput[] = [];
      let cost = 0,
        failures = 0,
        rejected = 0;
      for (const index of session.steps.keys()) {
        const input = stepInput(session, index, outputs);
        if (
          !validateFirstError("BoxContentsStepInput", input).valid ||
          validatePackingContext(input)
        )
          throw new Error("Invalid replay input");
        try {
          const result = await runEvalTask(boxContentsStep, input, {
            adapters,
            router: { box_contents_step: [candidate] },
          });
          for (const attempt of result.attempts) cost += attempt.costMicroUsd;
          const reviewed = reviewBoxStep(result.output, input);
          const { closed } = decisions(session, outputs);
          const output = reviewed.output;
          outputs.push({
            ...output,
            questions: output.questions.filter((q) => !closed.has(packingTextKey(q.question))),
          });
          rejected += reviewed.verification.rejectedCount;
        } catch (error) {
          if (error instanceof AllCandidatesFailedError || error instanceof TaskTimeoutError) {
            for (const attempt of error.attempts) cost += attempt.costMicroUsd;
          } else if (error instanceof AdapterError) {
            cost += error.partialCost.costMicroUsd;
          } else {
            throw error;
          }
          // Keep step numbers aligned even when a view failed.
          outputs.push({
            recordContents: [],
            guides: [],
            questions: [],
            notes: [],
            boxStatus: null,
          });
          failures++;
        }
      }
      const metrics = boxScore(session, outputs);
      const cells = [
        candidate.model,
        candidate.adapter === "fake" ? session.id : String(indexInReport + 1),
        session.steps.length,
        metrics.recall.toFixed(2),
        metrics.precision.toFixed(2),
        metrics.advice.toFixed(2),
        (cost / 1_000_000).toFixed(6),
        rejected,
        failures,
        `${decisions(session, outputs).used}/${session.steps.reduce((sum, step) => sum + (step.decisions?.tips?.length ?? 0) + (step.decisions?.questions?.length ?? 0), 0)}`,
      ];
      rows.push(["", ...cells, ""].join(" | ").trim());
    }
  }
  return `${rows.join("\n")}\n`;
}
