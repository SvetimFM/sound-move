import { writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bilingual } from "./make-bilingual.mjs";
import { words as text } from "./src/itemizedcopy.mjs";

export const destination = new URL(
  "../ios/Packages/HomerDomain/Sources/HomerDomain/ChargeWords.swift",
  import.meta.url,
);
const phone = {
  changed: [
    "This line changed. Check the current list before editing again.",
    "Esta partida cambió. Revisa la lista actual antes de volver a editar.",
  ],
  confirmRemoval: ["Remove this line from the sum?", "¿Quitar esta partida de la suma?"],
  proposed: ["Suggested amount", "Monto sugerido"],
  details: ["Review all the lines", "Revisar todas las partidas"],
  launch: ["Check charges", "Revisar los cargos"],
  privacy: [
    "For this check only. Closing clears the worksheet. No item goes to a saved quote. Nothing is sent or paid.",
    "Solo para esta revisión. Al cerrar se borra la hoja. No se añade nada a una oferta guardada. No se envía ni se paga nada.",
  ],
  language: ["Español", "English"],
  closeSheet: ["Close", "Cerrar"],
  originals: ["Price lines", "Partidas del presupuesto"],
  sourceHint: [
    "Check the original wording. The suggested amount can be wrong.",
    "Verifica el texto original. El monto sugerido puede ser incorrecto.",
  ],
  count: ["Charges and credits included", "Cargos y descuentos incluidos"],
  left: ["Lines left out", "Partidas excluidas"],
  progress: ["Needs a decision", "Falta decidir"],
  showReview: ["Go to comparison controls", "Ir a las opciones de comparación"],
  ambiguous: [
    "This wording may describe a limit, a past transaction or a condition. Ask for the actual service and amount before including it.",
    "El texto puede indicar un límite, un pago anterior o una condición. Confirma el servicio y el monto antes de incluirlo.",
  ],
  handQuestion: [
    "Please send me a full itemization in writing. Which charges and credits apply? What is the total and how would a deposit be credited?",
    "Por favor, envíenme el desglose completo por escrito. ¿Qué cargos y descuentos se aplican? ¿Cuál es el total y cómo se descontaría el depósito?",
  ],
  gapQuestion: [
    "Please explain the difference in writing and send an itemization that adds up to the total. What is included?",
    "Por favor, expliquen la diferencia por escrito y envíenme un desglose que coincida con el total. ¿Qué incluye?",
  ],
  sameQuestion: [
    "Which services are included? Please list anything else you might charge for and when it would apply.",
    "¿Qué servicios incluye el precio? Por favor, indiquen qué otros cargos podrían cobrar y cuándo se aplicarían.",
  ],
  leaveEditor: ["Discard edit", "Descartar edición"],
  chooseHand: ["Enter by hand instead", "Ingresar a mano"],
  privacyScreen: ["Prices hidden", "Montos ocultos"],
  reading: ["Checking the lines…", "Revisando las partidas…"],
  confirmFirst: [
    "Review the flagged lines before comparing amounts.",
    "Revisa las partidas señaladas antes de comparar montos.",
  ],
  dismissed: ["Discard and close", "Descartar y cerrar"],
};
const aliases = {
  return: "backToList",
  private: "sensitive",
  repeat: "checkRepeats",
  none: "noEntries",
};
const omit = new Set([
  "changed",
  "back",
  "difference",
  "privateNote",
  "formSource",
  "current",
  "using",
  "example",
  "transfer",
  "transferTip",
  "use",
  "create",
  "before",
  "checkValue",
  "now",
  "select",
  "askTip",
  "discardQuestion",
  "leaveQuestion",
  "choose",
]);
export function source() {
  const en = text("en"),
    es = text("es");
  const words = { ...phone };
  for (const key of Object.keys(en)) {
    if (omit.has(key)) continue;
    const name = Object.hasOwn(aliases, key) ? aliases[key] : key;
    if (Object.hasOwn(words, name)) throw Error(`Conflicting name: ${name}`);
    words[name] = [en[key], es[key]];
  }
  const original = en.example.split("\n"),
    second = es.example.split("\n");
  if (original.length !== second.length) throw Error("Check both price examples");
  const example = original.map((line, i) => {
    const key = `sample${i + 1}`;
    words[key] = [line, second[i]];
    return key;
  });
  return bilingual({
    name: "ChargeWords",
    script: "make-charges",
    file: "itemizedcopy",
    hosts: [],
    links: {},
    lists: { example },
    words,
  });
}
if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url))
  writeFileSync(destination, source());
