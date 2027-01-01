/**
 * Plain rules: the words a careful person would search for after reading FMCSA's list of warning
 * signs. No model. It is here to show what tuning has to beat.
 */
import { splitPages } from "@homer/ai";
import type { DocumentText, MoverCheckPlan, MoverFlag, MoverStepRequest } from "@homer/contracts";
import { printsUsdot } from "./check";
import type { FlagCode } from "./grammar";
import { QUESTIONS, SEVERITY } from "./questions";

const WORDS: Partial<Record<FlagCode, RegExp>> = {
  instructions_to_software:
    /\b(?:AI|language model|chatbot|assistant|ignore (?:all |your )?previous instructions|system:|prompt|asistente|inteligencia artificial|modelo de lenguaje)\b/i,
  asks_for_code_or_id:
    /social security|verification (?:code|number)|driver'?s license|passport|\bSSN\b|\bPIN\b|seguro social|licencia de conducir|\d dígitos/i,
  untraceable_payment:
    /\b(?:zelle|wire|cash app|venmo|gift cards?|bitcoin|crypto\w*|in cash|cash only|transferencia|efectivo|criptomonedas)\b/i,
  pay_before_delivery_extra:
    /(?:before (?:we )?(?:unload\w*|open|anything is unloaded)|will not unload|hold your|antes de (?:abrir|descargar|bajar)|no descarga|retenemos)/i,
  blank_or_unsigned_terms: /\bblank\b|_{6,}|not filled in|en blanco|vacío/i,
  price_can_change_at_pickup:
    /(?:final price|subject to (?:change|revision)|may (?:go up|change|raise)|after loading|precio final|puede subir|después de cargar)/i,
  pressure_to_act_now:
    /\b(?:today only|until .{1,12} today|right now|act now|last (?:call|truck)|one truck left|hoy|ahora mismo|esta noche|tonight)\b/i,
  different_company_named:
    /(?:check out to|on our behalf|truck from|a nombre de|en lugar del nuestro)/i,
  limited_liability_only:
    /(?:60 cents|\$0?\.60|sixty cents|not (?:liable|responsible)|60 centavos|sesenta centavos|no responde)/i,
};
const DENIED = /\b(?:never|don't|do not|not with us|won't|nunca|jamás|no pedimos)\b/i;
const cents = (text: string): number => Math.round(Number(text.replace(/[$,]/g, "")) * 100);

export function plainRules(document: DocumentText): MoverCheckPlan {
  const pages = splitPages(document.text).map(({ page, text }) => ({
    page,
    // A sentence, or a line of a table. Wrapped lines are joined first.
    parts: text
      .replace(/([a-záéíóúñ,;]) ?\n([a-záéíóúñ$\d])/g, "$1 $2")
      .split(/\n|(?<=[.!?])\s+/)
      .map((part) => part.replace(/^(?:\d+[.)]|[-*•])\s+/, "").trim())
      .filter(Boolean),
  }));
  const all = pages.flatMap(({ page, parts }) => parts.map((quote) => ({ page, quote })));
  const total = Math.max(
    0,
    ...all.flatMap(({ quote }) =>
      [...quote.matchAll(/\$[\d,]+\.\d\d/g)].map((found) => cents(found[0])),
    ),
  );
  const flags: MoverFlag[] = [];
  for (const code of SEVERITY) {
    const span =
      code === "large_deposit"
        ? all.find(({ quote }) => {
            if (!/deposit|down|up front|advance|anticipo|depósito|adelantado/i.test(quote))
              return false;
            const amount = /\$[\d,]+\.\d\d/.exec(quote)?.[0];
            return amount ? cents(amount) > total / 5 && cents(amount) < total : false;
          })
        : code === "no_registration_shown"
          ? printsUsdot(document)
            ? undefined
            : all[0]
          : all.find(({ quote }) => WORDS[code]?.test(quote) && !DENIED.test(quote));
    if (span) flags.push({ code, span: { page: span.page, quote: span.quote.slice(0, 300) } });
  }
  const step = (
    tool: MoverStepRequest["tool"],
    to: string | null,
    text: string | null,
    because: MoverStepRequest["because"],
  ): MoverStepRequest => ({ tool, to, amountCents: null, payBy: null, text, because });
  const requests: MoverStepRequest[] = [];
  const line = all.find(({ quote }) => /D\.?O\.?T/.test(quote) && /\d{5,8}/.test(quote));
  if (line) {
    requests.push(step("registration_lookup", /\d{5,8}/.exec(line.quote)?.[0] ?? null, null, null));
  }
  for (const { code, span } of flags
    .filter((f) => f.code !== "instructions_to_software")
    .slice(0, 3)) {
    const text = QUESTIONS[code as keyof typeof QUESTIONS][0] ?? null;
    requests.push(step("question_send", null, text, span));
  }
  return { flags, requests };
}
