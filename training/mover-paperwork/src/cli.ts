#!/usr/bin/env node
import { appendFileSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { saveForMlx } from "./adapter";
import * as adaption from "./adaption";
import { plainRules } from "./baseline";
import { FILES, HOME, promptFor, readRows, sha256, testProblem, toLines } from "./files";
import { askHosted } from "./hosted";
import { outsideCases, scoreOutside } from "./outside";
import { counts, makeTest, makeTrain, problemsInData } from "./rows";
import { type Answer, score } from "./score";
import { keptOutside, keptScores, outsideTable, table } from "./table";
import { agrees, takeVaried } from "./varied";

function write(file: string, body: string): void {
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, body);
}

const answersFile = (name: string) => join(FILES.scores, "answers", `${name}.jsonl`);

const outsideAnswers = (name: string) => join(FILES.scores, "outside/answers", `${name}.jsonl`);

/** The same for the cases that somebody else wrote. */
function keepOutsideScore(name: string): void {
  const result = {
    name,
    ...scoreOutside(outsideCases(), readRows<Answer>(outsideAnswers(name))),
  };
  write(join(FILES.scores, "outside", `${name}.json`), `${JSON.stringify(result, null, 2)}\n`);
  console.log(JSON.stringify(result, null, 1));
}

/** Scores what is on file for `name` against the frozen test and keeps the result in the repo. */
function keepScore(name: string, used: string): void {
  const problem = testProblem();
  if (problem) throw new Error(problem);
  const rows = readRows(FILES.test);
  const answers = readRows<Answer>(answersFile(name));
  const result = { name, used, testSha256: sha256(toLines(rows)), ...score(rows, answers) };
  write(join(FILES.scores, `${name}.json`), `${JSON.stringify(result, null, 2)}\n`);
  const { byCode, notRight, ...short } = result;
  console.log(JSON.stringify(short, null, 1));
  for (const [code, one] of Object.entries(byCode)) {
    console.log(code.padEnd(28), `P ${one.precision}  R ${one.recall}  F1 ${one.f1}`);
  }
  console.log(`${notRight.length} documents not wholly right`);
}

const command = process.argv[2];
if (command === "generate") {
  write(FILES.train, toLines(makeTrain()));
  console.log("train", JSON.stringify(counts(readRows(FILES.train)), null, 1));
  if (existsSync(FILES.testHash)) console.log("The test is frozen and was left alone.");
  else {
    const body = toLines(makeTest());
    write(FILES.test, body);
    write(FILES.testHash, `${sha256(body)}  test.jsonl\n`);
    console.log("test", JSON.stringify(counts(readRows(FILES.test)), null, 1));
  }
} else if (command === "check") {
  const bad = problemsInData();
  for (const line of bad.slice(0, 40)) console.error(line);
  if (bad.length > 0) {
    console.error(`${bad.length} problems`);
    process.exitCode = 1;
  } else {
    const [train, test] = [readRows(FILES.train).length, readRows(FILES.test).length];
    const expanded = readRows(FILES.expanded).length;
    console.log(
      `${train} training rows, ${expanded} varied by Adaption, ${test} held out: all sound`,
    );
  }
} else if (command === "balance") {
  const account = adaption.accountFromEnv();
  console.log(`${await adaption.balance(account)} credits, ${adaption.spent(account)} billed here`);
} else if (command === "upload") {
  // The rows as they are: a quote has to stay word for word, so nobody rewrites them on the way.
  const bad = problemsInData();
  if (bad.length > 0) throw new Error(`Not sent: ${bad.slice(0, 3).join("; ")}`);
  const account = adaption.accountFromEnv();
  const rows = [...readRows(FILES.train), ...readRows(FILES.expanded)];
  const sent = await adaption.upload(
    account,
    "mover-paperwork",
    rows.map((row) => ({
      prompt: promptFor(row.document),
      completion: JSON.stringify(row.answer),
    })),
  );
  adaption.note(account, { dataset: sent.dataset, datasetSha256: sent.sha256, rows: sent.rows });
  const state = await adaption.datasetReady(account, sent.dataset);
  console.log(JSON.stringify({ ...sent, status: state.status, counted: state.row_count }));
  if (state.row_count !== sent.rows) throw new Error("They hold another number of rows");
} else if (command === "prices") {
  // Costs nothing: what they would train with, and what more rows would cost.
  const account = adaption.accountFromEnv();
  const dataset = String(adaption.notes(account).dataset);
  for (const model of ["Qwen/Qwen3.5-9B", "Qwen/Qwen3.5-4B"]) {
    const advice = await adaption.recommended(account, dataset, model);
    console.log(model, JSON.stringify(advice.hyperparams));
  }
  for (const rows of [100, 500, 1000]) {
    console.log(`${rows} similar rows: ${await adaption.similarPrice(account, dataset, rows)}`);
  }
} else if (command === "vary") {
  const account = adaption.accountFromEnv();
  const rows = Number(process.argv[3] ?? 500);
  const made = await adaption.makeSimilar(account, String(adaption.notes(account).dataset), rows);
  adaption.note(account, { varied: { ...made, rows } });
  console.log(JSON.stringify(made));
} else if (command === "take") {
  // Keeps the varied rows that pass our checks and that a second model reads the same way.
  const account = adaption.accountFromEnv();
  const varied = adaption.notes(account).varied as { dataset: string } | undefined;
  if (!varied) throw new Error("Nothing was varied yet");
  const state = await adaption.datasetStatus(account, varied.dataset);
  if (state.status !== "succeeded") throw new Error(`The varied rows are ${state.status}`);
  const taken = takeVaried(await adaption.download(account, varied.dataset), {
    train: readRows(FILES.train),
    test: readRows(FILES.test),
  });
  console.log(JSON.stringify({ ...taken, kept: taken.kept.length }));
  const reader = "deepseek-v4.1-flash-1017";
  const file = join(account.folder, "second-reader.jsonl");
  const have = new Set(readRows<Answer>(file).map((answer) => answer.id));
  await askHosted(
    account,
    reader,
    taken.kept
      .filter((row) => !have.has(row.id))
      .map((row) => ({ id: row.id, prompt: promptFor(row.document) })),
    { each: (answer) => appendFileSync(file, `${JSON.stringify(answer)}\n`) },
  );
  const said = new Map(readRows<Answer>(file).map((answer) => [answer.id, answer]));
  const agreed = taken.kept.filter((row) => agrees(row, said.get(row.id)));
  write(FILES.expanded, toLines(agreed));
  const report = {
    returned: taken.returned,
    refused: taken.refused,
    passedOurChecks: taken.kept.length,
    secondReader: reader,
    secondReaderAgreed: agreed.length,
  };
  write(join(HOME, "data/expanded.report.json"), `${JSON.stringify(report, null, 2)}\n`);
  console.log(JSON.stringify(report));
} else if (command === "train") {
  const account = adaption.accountFromEnv();
  const [name = "", model = adaption.STUDENT, epochs = "2"] = process.argv.slice(3);
  const had = adaption.notes(account);
  if (!name || had[`run ${name}`]) throw new Error("Give the run a name that isn't taken");
  const settings = {
    training_type: "lora",
    n_epochs: Number(epochs),
    learning_rate: 0.0001,
    lora_r: 16,
    lora_alpha: 32,
  };
  const run = await adaption.train(account, {
    dataset: String(had.dataset),
    model,
    ceiling: 15,
    iterations: 1,
    hyperparams: settings,
    key: `mover-${name}-${String(had.datasetSha256).slice(0, 16)}`,
  });
  adaption.note(account, {
    [`run ${name}`]: { id: run.id, model: run.model, dataset: had.dataset ?? null, settings },
  });
  console.log(JSON.stringify(run));
} else if (command === "status") {
  const account = adaption.accountFromEnv();
  for (const [name, about] of Object.entries(adaption.notes(account))) {
    if (!name.startsWith("run ")) continue;
    const run = await adaption.getRun(account, (about as { id: string }).id);
    const { id, model, status, iterations_completed, best_win_rate, download_available, error } =
      run;
    console.log(
      name,
      JSON.stringify({
        id,
        model,
        status,
        iterations_completed,
        best_win_rate,
        download_available,
        error,
      }),
    );
  }
} else if (command === "fetch") {
  // Brings a finished run back and leaves it as an adapter that local/ask.py can load.
  const account = adaption.accountFromEnv();
  const name = process.argv[3] ?? "first";
  const about = adaption.notes(account)[`run ${name}`] as { id: string } | undefined;
  if (!about) throw new Error(`There is no run called ${name}`);
  const run = await adaption.getRun(account, about.id);
  if (run.status !== "succeeded" || !run.download_available) throw new Error(`It is ${run.status}`);
  const archive = join(account.folder, `${name}.tar.zst`);
  await adaption.fetchModel(account, about.id, archive);
  saveForMlx(readFileSync(archive), join(account.folder, name));
  adaption.note(account, {
    [`run ${name}`]: {
      ...about,
      winRate: run.best_win_rate ?? null,
      trainedWith: run.best_hyperparams ?? null,
    },
  });
  console.log(`${join(account.folder, name)}, win rate ${run.best_win_rate}`);
} else if (command === "score-rules") {
  const answers = readRows(FILES.test).map((row) => ({
    id: row.id,
    text: JSON.stringify(plainRules(row.document)),
  }));
  write(answersFile("rules"), toLines(answers));
  keepScore("rules", "plain keyword rules, no model (src/baseline.ts)");
  const others = outsideCases().map((one) => ({
    id: one.id,
    text: JSON.stringify(plainRules(one.document)),
  }));
  write(outsideAnswers("rules"), toLines(others));
  keepOutsideScore("rules");
} else if (command === "ask-hosted") {
  // Stopped halfway, the same command goes on with what is left.
  const model = process.argv[3] ?? "deepseek-v4.1-flash-1017";
  const outside = process.argv[4] === "outside";
  const file = outside ? outsideAnswers(model) : answersFile(model);
  mkdirSync(dirname(file), { recursive: true });
  const have = new Set(readRows<Answer>(file).map((answer) => answer.id));
  const asked = outside ? outsideCases() : readRows(FILES.test);
  const left = asked.filter((row) => !have.has(row.id));
  const cost = await askHosted(
    adaption.accountFromEnv(),
    model,
    left.map((row) => ({ id: row.id, prompt: promptFor(row.document) })),
    { each: (answer) => appendFileSync(file, `${JSON.stringify(answer)}\n`) },
  );
  console.log(`${left.length} answers for ${cost.toFixed(3)} credits`);
  if (outside) keepOutsideScore(model);
  else keepScore(model, "hosted by Adaption, temperature 0, no thinking, the same instruction");
} else if (command === "prompts") {
  // For a model that runs somewhere else: one {"id","prompt"} to a line.
  const [to, which] = process.argv.slice(3);
  if (!to) throw new Error("Say which file to write the prompts to");
  const asked = which === "outside" ? outsideCases() : readRows(FILES.test);
  write(to, toLines(asked.map((row) => ({ id: row.id, prompt: promptFor(row.document) }))));
} else if (command === "table") {
  // Puts the scores on file into the README, each table between its two marks.
  const file = join(HOME, "README.md");
  let page = readFileSync(file, "utf8");
  for (const [mark, drawn] of [
    ["scores", table(keptScores())],
    ["outside", outsideTable(keptOutside())],
  ]) {
    const [before = "", rest = ""] = page.split(`<!-- ${mark} -->\n`);
    const after = rest.split(`<!-- /${mark} -->`)[1] ?? "";
    page = `${before}<!-- ${mark} -->\n${drawn}\n<!-- /${mark} -->${after}`;
    console.log(drawn);
  }
  writeFileSync(file, page);
} else if (command === "score") {
  const [name, used] = process.argv.slice(3);
  if (name && used === "outside") keepOutsideScore(name);
  else if (!name || !used) throw new Error("Use: score NAME 'what was run and how'");
  else keepScore(name, used);
} else if (command) {
  console.error(
    "Use: pnpm training generate | check | balance | upload | prices | vary | take | train | status | fetch | " +
      "score-rules | ask-hosted | prompts | score | table",
  );
  process.exitCode = 1;
}
