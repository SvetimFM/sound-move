/**
 * Reads Homer's Swytchcode project: the rules (policies.json) and the steps they are about
 * (tooling.json). Without a rules file, or with an empty one, Swytchcode allows everything, so
 * everything that would leave the rules weaker than the ones in this repository stops here.
 */
import { readFileSync } from "node:fs";
import { join } from "node:path";

/** Swytchcode itself, or its rules, isn't working. Never the same as a rule saying no. The
 * message is ours: what the program printed can hold a request, so it goes no further. */
export class GateTrouble extends Error {
  constructor(message: string) {
    super(`Swytchcode could not decide: ${message}`);
    this.name = "GateTrouble";
  }
}

/** Every rule that has to be there, in the order they are explained in. */
export const RULE_IDS = [
  "h1-known-actions",
  "h2-look-up-first",
  "h3-on-the-record",
  "h4-their-own-number",
  "h5-no-untraceable-money",
  "h6-small-deposit",
  "h7-your-yes",
  "h8-nothing-private",
  "h9-practice-only",
  "h9-practice-lookup",
  "h10-not-too-often",
] as const;
export type RuleId = (typeof RULE_IDS)[number];

/** h1 is the one rule that allows, so Swytchcode has no sentence for it. */
const NOT_A_STEP = "Homer has no such step";

export const TOOLS = {
  lookup: "homer.registration.lookup",
  yes: "homer.yes.give",
  question: "homer.question.send",
  payment: "homer.payment.send",
  details: "homer.details.share",
} as const;
export type ToolName = (typeof TOOLS)[keyof typeof TOOLS];

export type FieldType = "string" | "integer" | "boolean";
export interface Project {
  /** The rules and the steps as one comparable text, so any change to either shows. */
  readonly fingerprint: string;
  readonly says: ReadonlyMap<string, string>;
  readonly fields: ReadonlyMap<string, ReadonlyMap<string, FieldType>>;
  /** What h8 looks for in a question. */
  readonly privateText: readonly RegExp[];
}

type Json = Readonly<Record<string, unknown>>;
const isObject = (value: unknown): value is Json =>
  typeof value === "object" && value !== null && !Array.isArray(value);

/** The same content in the same order. In what order one rule's parts are written means nothing. */
export function canonical(value: unknown): string {
  const sorted = (v: unknown): unknown =>
    Array.isArray(v)
      ? v.map(sorted)
      : isObject(v)
        ? Object.fromEntries(
            Object.keys(v)
              .sort()
              .map((key) => [key, sorted(v[key])]),
          )
        : v;
  return JSON.stringify(sorted(value)) ?? "";
}

function readJson(projectDir: string, file: string): Json {
  let parsed: unknown;
  try {
    parsed = JSON.parse(readFileSync(join(projectDir, ".swytchcode", file), "utf8"));
  } catch {
    throw new GateTrouble(`${file} is missing or unreadable`);
  }
  if (!isObject(parsed)) throw new GateTrouble(`${file} is not an object`);
  return parsed;
}

function readFields(tooling: Json): Map<string, ReadonlyMap<string, FieldType>> {
  const tools = isObject(tooling.tools) ? tooling.tools : {};
  const fields = new Map<string, ReadonlyMap<string, FieldType>>();
  for (const [name, tool] of Object.entries(tools)) {
    const inputs = isObject(tool) && Array.isArray(tool.inputs) ? tool.inputs : [];
    const body = inputs.map((input) => (isObject(input) ? input.body : null)).find(isObject);
    const schema = isObject(body?.schema) ? body.schema : null;
    const properties = isObject(schema?.properties) ? schema.properties : null;
    if (!properties) throw new GateTrouble("a step has no fields");
    const types = Object.entries(properties).map(([field, property]): [string, FieldType] => {
      const type = isObject(property) ? property.type : null;
      if (type !== "string" && type !== "integer" && type !== "boolean") {
        throw new GateTrouble("a step has a field of an unknown type");
      }
      return [field, type];
    });
    fields.set(name, new Map(types));
  }
  return fields;
}

function readPrivateText(rule: Json): RegExp[] {
  const when =
    isObject(rule.when) && Array.isArray(rule.when.conditions) ? rule.when.conditions : [];
  return when.flatMap((condition) =>
    isObject(condition) &&
    condition.field === "text" &&
    condition.operator === "matches" &&
    typeof condition.value === "string"
      ? [new RegExp(condition.value.replace(/^\(\?i\)/, ""), "gi")]
      : [],
  );
}

/** The rules and steps in `projectDir`, or GateTrouble when they aren't fit to decide anything. */
export function readProject(projectDir: string): Project {
  const rules = readJson(projectDir, "integrations/policies.json");
  const tooling = readJson(projectDir, "tooling.json");
  const policies = Array.isArray(rules.policies) ? rules.policies.filter(isObject) : [];
  if (rules.version !== 2 || policies.length === 0) throw new GateTrouble("there are no rules");
  if (!isObject(rules.defaults) || rules.defaults.on_no_match !== "deny") {
    throw new GateTrouble("the rules allow whatever they don't name");
  }
  const says = new Map<string, string>();
  for (const policy of policies) {
    const action = isObject(policy.action) ? policy.action : {};
    const blocks = action.type === "POLICY_BLOCKED" || action.type === "RATE_LIMITED";
    // One rule says what is allowed at all. A second one would be a way around the others.
    if (!blocks && !(action.type === "ALLOW" && policy.id === "h1-known-actions")) {
      throw new GateTrouble("a rule does something other than stopping a step");
    }
    if (typeof policy.id !== "string" || (blocks && typeof action.message !== "string")) {
      throw new GateTrouble("a rule has no name or no sentence");
    }
    says.set(policy.id, blocks ? (action.message as string) : NOT_A_STEP);
  }
  if (RULE_IDS.some((id) => !says.has(id))) throw new GateTrouble("a rule is missing");

  const fields = readFields(tooling);
  if (Object.values(TOOLS).some((tool) => !fields.has(tool))) {
    throw new GateTrouble("a step is missing");
  }
  const nothingPrivate = policies.find((policy) => policy.id === "h8-nothing-private") as Json;
  const privateText = readPrivateText(nothingPrivate);
  if (privateText.length === 0) throw new GateTrouble("no rule looks at a question's words");
  return {
    fingerprint: canonical([rules, tooling.tools, tooling.integrations, tooling.workspace ?? null]),
    says,
    fields,
    privateText,
  };
}

const PRIVATE = "[private]";

/**
 * A question with everything h8 forbids taken out, before Swytchcode sees it. Swytchcode keeps
 * what it judges, blocked calls included, so the household's phone number must not get that far.
 * h8 also stops on the mark itself, so the question is still blocked.
 */
export function withoutPrivateText(text: string, project: Project): string {
  const plain = text
    .normalize("NFKC")
    .replace(/[\p{Cc}\p{Cf}\s]+/gu, " ")
    .trim();
  return project.privateText.reduce(
    (clean, pattern) => clean.replace(pattern, (found) => (found === PRIVATE ? found : PRIVATE)),
    plain,
  );
}
