// Public decision tree for a price change at the truck. No household or editor input.
// Source notes and scope live in docs/architecture/estimate-changes.md.
export const words = {
  entry: ["Check a new estimate or extra charge", "Revisar otro presupuesto o un cargo extra"],
  short: ["Price change", "Cambio de precio"],
  first: ["Which trip is this?", "¿Cómo es el viaje?"],
  scope: [
    "Choose the whole trip for your own household goods with a hired moving company. Count every leg, even after a truck change.",
    "Cuente todo el recorrido de sus pertenencias con la empresa de mudanzas, aunque cambien de camión.",
  ],
  wa: ["Entirely in Washington state", "Solo dentro del estado de Washington"],
  us: ["Between US states by truck", "En camión entre estados de EE. UU."],
  other: ["Another situation or unsure", "Otro caso o no lo sé"],
  unsure: [
    "Use “Another situation” for labor only, a rental truck, storage only, a business shipment, a local move elsewhere, travel abroad or an uncertain carrier.",
    "Use «Otro caso» si solo contrata personal o bodega, alquila un camión, envía carga comercial, se muda dentro de otro estado o al extranjero, o no sabe quién transporta sus cosas.",
  ],
  waWhen: ["When did they first ask for more?", "¿Cuándo le pidieron más por primera vez?"],
  waHint: [
    "Think about the extra work, even if the truck was already there.",
    "Piense en el trabajo adicional, aunque el camión ya estuviera allí.",
  ],
  waBefore: ["Before the extra work", "Antes del trabajo adicional"],
  waStarted: [
    "Once the extra work was underway or done",
    "Cuando ya se hacía o se había hecho ese trabajo",
  ],
  waUnknown: ["No extra work, or unsure", "No hubo trabajo adicional o no lo sé"],
  usWhen: [
    "How much was loaded when they first asked for more?",
    "¿Cuánto habían cargado cuando le pidieron más por primera vez?",
  ],
  usHint: [
    "Think of the first proposal, even if the paperwork came later.",
    "Piense en la primera propuesta, aunque los documentos llegaran después.",
  ],
  usBefore: ["Nothing was loaded", "Nada todavía"],
  usPart: ["Some of my things", "Parte de mis cosas"],
  usAfter: ["Everything was loaded", "Ya habían cargado todo"],
  usUnknown: ["I’m not sure", "No lo sé"],
  reason: ["What should we check?", "¿Qué quiere revisar?"],
  items: ["Added items or higher rates", "Más artículos o una tarifa mayor"],
  paperwork: ["A new form to sign", "Otro documento para firmar"],
  size: ["Cubic feet, weight or a bigger load", "Pies cúbicos, peso o más carga"],
  requested: [
    "I asked for a service after the bill of lading",
    "Pedí un servicio después de la carta de porte",
  ],
  required: ["They say extra work is needed", "Dicen que hace falta otro servicio"],
  bill: ["A bill or demand for payment", "Una factura o una exigencia de pago"],
  unknown: ["Something else or unclear", "Otra cosa o no está claro"],
  result: ["What to ask now", "Qué preguntar ahora"],
  why: ["What to check", "Qué revisar"],
  record: [
    "If safe, keep all versions, lists, tickets, receipts and messages. Note when the price changed, what was loaded, who asked for work and when it began.",
    "Si es seguro, guarde las versiones, listas, comprobantes y mensajes. Anote la hora del cambio de precio, qué habían cargado, quién pidió el trabajo y cuándo empezó.",
  ],
  safety: [
    "If safe, ask for time to compare the papers. Don’t sign under pressure or sign a blank or mostly blank form.",
    "Si es seguro, pida tiempo para comparar los documentos. No firme bajo presión, en blanco ni casi en blanco.",
  ],
  scopeNote: [
    "General guidance only. The regulator can help check coverage and exceptions. This check cannot decide what you owe.",
    "Información general. La agencia puede ayudarle a verificar qué reglas y excepciones se aplican. Esta consulta no determina cuánto debe.",
  ],
  personal: [
    "Nothing is saved here. You can change an answer or leave at any time.",
    "Aquí no se guarda nada. Puede cambiar una respuesta o salir en cualquier momento.",
  ],
  held: ["They won’t release my things", "No me entregan mis cosas"],
  returnHelp: ["Back to the price section", "Volver a la sección de precios"],
  back: ["Back one step", "Volver un paso"],
  restart: ["Start over", "Empezar de nuevo"],
  links: ["Official sources · online in English", "Fuentes oficiales · en línea en inglés"],
  date: ["Reviewed December 29, 2026", "Revisado el 29 de diciembre de 2026"],
  waRule: [
    "Washington · supplemental estimates (WAC 480-15-660)",
    "Washington · presupuestos complementarios (WAC 480-15-660)",
  ],
  usGuide: ["FMCSA · estimates and extra services", "FMCSA · presupuestos y servicios adicionales"],
  usForms: ["FMCSA · blank document warning", "FMCSA · advertencia sobre documentos en blanco"],
  usRule: [
    "Federal · timing and volume (49 CFR 375.401)",
    "Regla federal · momento y volumen (49 CFR 375.401)",
  ],
  usBinding: [
    "Federal · binding estimates (` 375.403)",
    "Regla federal · presupuestos vinculantes (` 375.403)",
  ],
  usOpen: [
    "Federal · non-binding estimates (` 375.405)",
    "Regla federal · presupuestos no vinculantes (` 375.405)",
  ],
  waCheckBefore: [
    "Ask for a written supplement before any extra work. Compare it with the original.",
    "Pida el suplemento por escrito antes del trabajo adicional. Compárelo con el original.",
  ],
  waCheckStarted: [
    "Note when the extra work started. Compare that time with both signatures.",
    "Anote cuándo empezó el trabajo adicional. Compare esa hora con la de ambas firmas.",
  ],
  waCheckUnknown: [
    "Ask what changed and whether it took extra work. A higher rate and more hours are different changes.",
    "Pregunte qué cambió y si hubo trabajo adicional. Subir la tarifa y cobrar más horas son cambios distintos.",
  ],
  usCheckBefore: [
    "Ask which terms would change before loading starts. Check whether the estimate is binding or non-binding.",
    "Antes de que empiecen a cargar, pregunte qué condiciones cambiarían. Revise si el presupuesto es vinculante o no.",
  ],
  usCheckPart: [
    "Note what was already on the truck. Ask which terms you both agreed to before loading began. Check the timing with FMCSA.",
    "Anote qué había en el camión. Pregunte qué se acordó antes de empezar a cargar. Consulte con la FMCSA sobre los tiempos.",
  ],
  usCheckAfter: [
    "Keep the version in place when loading began. Ask if this is an attempt to change it or a separate charge.",
    "Conserve la versión que regía al empezar a cargar. Pregunte si quieren cambiarla o si se trata de un cargo aparte.",
  ],
  usCheckUnknown: [
    "Ask for a timeline of the agreement, loading and proposed change. Keep the timing open until you can check.",
    "Pida las horas del acuerdo, la carga y el cambio propuesto. No dé por hecho el orden sin verificarlo.",
  ],
  otherCheck: [
    "Ask who is responsible for the work and which rules apply to the whole trip. Get that in writing.",
    "Pregunte quién responde por el trabajo y qué reglas se aplican a todo el viaje. Pídalo por escrito.",
  ],
  waStandard: [
    "For a covered Washington move, changes that increase rates or charges require a written supplement. Both parties must sign before the additional work.",
    "En una mudanza sujeta a la norma de Washington, si un cambio eleva tarifas o cargos, se exige un suplemento escrito. Ambas partes deben firmarlo antes del trabajo adicional.",
  ],
  waRates: [
    "Check the rate on each line. The mover cannot raise it for the original items and services on a supplement. A higher rate may apply to new ones.",
    "Compare cada tarifa. En el suplemento, la empresa no puede subirla para los artículos y servicios originales. Para los nuevos podría aplicar una mayor.",
  ],
  usStandard: [
    "For a covered interstate move, an estimate amendment takes mutual agreement before loading. The mover can’t amend it after loading. A final bill or a separately requested service is a different question.",
    "En una mudanza interestatal sujeta a la norma federal, cambiar el presupuesto requiere acuerdo mutuo antes de cargar. La empresa no puede modificarlo después de cargar. La factura final o un servicio pedido aparte se revisan por separado.",
  ],
  usItems: [
    "For extras identified before loading, the carrier can decline the shipment if there’s no agreement. If it proceeds, check for confirmation of the original estimate or a signed, detailed replacement. A binding estimate can also become non-binding by written agreement.",
    "Si se detectan extras antes de cargar y no hay acuerdo, la empresa puede rechazar el traslado. Si continúa, busque la confirmación del presupuesto original o uno nuevo, detallado y firmado. Por acuerdo escrito, uno vinculante puede pasar a no vinculante.",
  ],
  usPaper: [
    "Read a “Revised Written Estimate” or “Rescission of Old Estimate” closely. Check the price, date and what it replaces. FMCSA distinguishes blanks from details unknowable before loading, like actual weight or charges incurred in transit.",
    "Lea con cuidado “Revised Written Estimate” (presupuesto revisado) o “Rescission of Old Estimate” (anulación del anterior). Revise precio, fecha y qué sustituye. La FMCSA distingue los espacios en blanco de los datos que aún no se pueden saber, como el peso real o cargos en tránsito.",
  ],
  usVolume: [
    "Cubic feet measure space. If the estimate converts volume to a weight-based rate, ask for the required written formula and how actual weight and services set the final charges.",
    "Los pies cúbicos miden espacio. Si convierten el volumen para aplicar una tarifa por peso, pida la fórmula escrita obligatoria y cómo determinan el cobro final con el peso real y los servicios.",
  ],
  usRequest: [
    "After the bill of lading is issued, a service you request can add charges at delivery. The carrier must explain them. For binding estimates, check for your agreement and a new binding estimate signed by you for that request.",
    "Después de emitirse la carta de porte, un servicio que usted pide puede generar cobros en la entrega. La empresa debe explicarlos. Si el presupuesto es vinculante, verifique su consentimiento y si usted firmó otro presupuesto vinculante por ese pedido.",
  ],
  usNotice: [
    "If the carrier identifies a necessary service after issuing the bill of lading, check for advance notice, at least an hour to decide and a signed attachment if you agreed.",
    "Si la empresa identifica un servicio necesario tras emitir la carta de porte, verifique el aviso previo, al menos una hora para decidir y un anexo firmado si usted aceptó.",
  ],
  usLater: [
    "For that work, check the rule on billing after 30 days from delivery. Tariff-defined “impracticable operations” have separate limits on collection at delivery. Ask which rule applies to the stairs, carry or shuttle.",
    "Para ese trabajo, revise la regla de facturación una vez pasados 30 días desde la entrega. Las «operaciones impracticables» del tarifario tienen límites de cobro aparte en la entrega. Pregunte qué se aplica a escaleras, distancia a pie o transbordo.",
  ],
  otherScope: [
    "This check doesn’t assign a state or federal moving rule here. Check who signed, who is doing the work and which agency handles this agreement.",
    "Aquí no se asigna una norma de mudanzas estatal ni federal. Verifique quién firmó, quién hace el trabajo y a qué agencia corresponde el acuerdo.",
  ],
  itemsCheck: [
    "Compare the two inventories and price lists line by line. Look for differences in quantities, rates and work included.",
    "Compare los dos inventarios y precios línea por línea. Busque cambios de cantidad, tarifa y trabajo incluido.",
  ],
  paperCheck: [
    "Compare the old and new forms before signing. Check missing prices, dates and any language cancelling an earlier agreement.",
    "Compare ambos documentos antes de firmar. Revise si faltan precios o fechas y si hay cláusulas que anulan el acuerdo anterior.",
  ],
  sizeCheck: [
    "Space and weight are different measurements. Compare inventories, units and how each figure was measured. Keep the scale tickets if weighed.",
    "El espacio y el peso son medidas distintas. Compare inventarios, unidades y cómo midieron cada cifra. Guarde los comprobantes de báscula si pesaron la carga.",
  ],
  requestCheck: [
    "Look for your request, the price you were given and proof of what you agreed to. Separate it from work proposed by the mover.",
    "Busque su pedido, el precio que le dieron y la constancia de lo que aceptó. Sepárelo del trabajo propuesto por la empresa.",
  ],
  accessCheck: [
    "For stairs, a long carry or a shuttle, check what the original price included. Ask for advance notice, the applicable rate sheet and when that service is billed.",
    "Para escaleras, un recorrido largo a pie o transbordo, revise qué cubría el precio original. Pida aviso previo, las tarifas aplicables y la fecha de facturación.",
  ],
  billCheck: [
    "Compare the estimate with the invoice before credits, payments already credited and the amount requested now. A request alone doesn’t establish what is due.",
    "Compare el presupuesto con la factura antes de abonos, los pagos acreditados y lo que le piden ahora. La solicitud por sí sola no determina la deuda.",
  ],
  unknownCheck: [
    "Start with the original price. Ask for a separate line for each change and the document that supports it.",
    "Parta del precio original. Pida un renglón por cada cambio y el documento que lo respalda.",
  ],
  waBeforeAsk: [
    "May I see the written supplement before any extra work?",
    "¿Puedo ver el suplemento escrito antes de cualquier trabajo adicional?",
  ],
  waStartedAsk: [
    "When did each party sign the supplement and when did extra work start?",
    "¿Cuándo firmó cada parte el suplemento y cuándo empezó el trabajo adicional?",
  ],
  waUnknownAsk: [
    "What changed, and is there a signed supplement I can see?",
    "¿Qué cambió y hay un suplemento firmado que pueda ver?",
  ],
  usBeforeAsk: [
    "Which estimate are you proposing before loading?",
    "¿Qué presupuesto proponen antes de cargar?",
  ],
  usPartAsk: [
    "What was loaded when you proposed this, and what did we agree to before loading?",
    "¿Qué habían cargado al proponer esto y qué se acordó antes de cargar?",
  ],
  usAfterAsk: [
    "Which estimate applied when loading began, and what are you changing now?",
    "¿Qué presupuesto regía al empezar a cargar y qué quieren cambiar ahora?",
  ],
  usUnknownAsk: [
    "When did you first propose this, and when did loading start?",
    "¿Cuándo lo propusieron por primera vez y cuándo empezó la carga?",
  ],
  otherAsk: [
    "Who is doing the work and which agreement applies?",
    "¿Quién hace el trabajo y qué acuerdo se aplica?",
  ],
  itemsAsk: [
    "Please separate original items and rates from additions and show what was signed.",
    "Separe los artículos y tarifas originales de los extras y muestre lo que se firmó.",
  ],
  usItemsAsk: [
    "What was added, which terms stayed and did the estimate change type in writing?",
    "¿Qué se añadió, qué se mantuvo y cambió por escrito el tipo de presupuesto?",
  ],
  paperAsk: [
    "May I see both dated copies, prices and the terms this would replace?",
    "¿Puedo ver ambas copias con fechas, precios y las condiciones que esto sustituiría?",
  ],
  sizeAsk: [
    "Please show both item lists, units and how you got each measurement.",
    "Muestre ambas listas, las unidades y cómo obtuvo cada medida.",
  ],
  usSizeAsk: [
    "Please show both lists, units, measurements and any written formula for converting volume to weight.",
    "Muestre ambas listas, unidades, medidas y la fórmula escrita si convierten volumen a peso.",
  ],
  requestedAsk: [
    "Please show my request, the quoted rate, signed terms and when you would collect it.",
    "Muestre mi solicitud, la tarifa indicada, lo firmado y cuándo lo cobraría.",
  ],
  requiredAsk: [
    "What requires this work? Please show the notice, rate rule and any later billing.",
    "¿Qué exige este trabajo? Muestre el aviso, la tarifa aplicable y qué se cobraría después.",
  ],
  billAsk: [
    "Please separate the full bill, credits, new charges and amount requested now.",
    "Separe el total de la factura, abonos, cargos nuevos y lo que pide ahora.",
  ],
  unknownAsk: [
    "Can I see the original and a written breakdown of every change?",
    "¿Puedo ver el original y el desglose por escrito de cada cambio?",
  ],
  only: ["I’m asking for information only.", "Solo solicito información."],
  hold: ["Keep copies of anything you sign.", "Conserve copias de todo lo que firme."],
  heading: ["Your answers", "Sus respuestas"],
};

export const links = {
  waRule: "https://app.leg.wa.gov/wac/default.aspx?cite=480-15-660",
  usGuide: "https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartD",
  usForms: "https://www.fmcsa.dot.gov/protect-your-move/blank-document-warning",
  usRule:
    "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-D/section-375.401",
  usBinding:
    "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-D/section-375.403",
  usOpen:
    "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-D/section-375.405",
};

// The first two questions have no default. An uncertain route skips the
// timing question and never receives rules for a named jurisdiction.
export const start = { title: "first", note: "scope", options: ["wa", "us", "other"] };
export const timing = {
  wa: { title: "waWhen", note: "waHint", options: ["waBefore", "waStarted", "waUnknown"] },
  us: { title: "usWhen", note: "usHint", options: ["usBefore", "usPart", "usAfter", "usUnknown"] },
};
export const moments = {
  waBefore: { note: "waCheckBefore", ask: "waBeforeAsk" },
  waStarted: { note: "waCheckStarted", ask: "waStartedAsk" },
  waUnknown: { note: "waCheckUnknown", ask: "waUnknownAsk" },
  usBefore: { note: "usCheckBefore", ask: "usBeforeAsk" },
  usPart: { note: "usCheckPart", ask: "usPartAsk" },
  usAfter: { note: "usCheckAfter", ask: "usAfterAsk" },
  usUnknown: { note: "usCheckUnknown", ask: "usUnknownAsk" },
  other: { note: "otherCheck", ask: "otherAsk" },
};
const reasons = {
  items: { notes: ["itemsCheck"], ask: "itemsAsk" },
  paperwork: { notes: ["paperCheck"], ask: "paperAsk" },
  size: { notes: ["sizeCheck"], ask: "sizeAsk" },
  requested: { notes: ["requestCheck"], ask: "requestedAsk" },
  required: { notes: ["accessCheck"], ask: "requiredAsk" },
  bill: { notes: ["billCheck"], ask: "billAsk" },
  unknown: { notes: ["unknownCheck"], ask: "unknownAsk" },
};
export const topics = Object.keys(reasons);
const interstate = {
  items: { notes: ["usItems"], ask: "usItemsAsk" },
  paperwork: { notes: ["usPaper"], ask: "paperAsk" },
  size: { notes: ["usVolume", "sizeCheck"], ask: "usSizeAsk" },
  requested: { notes: ["usRequest"], ask: "requestedAsk" },
  required: { notes: ["usNotice", "usLater"], ask: "requiredAsk" },
};
export function outcome(trip, topic) {
  if (!start.options.includes(trip) || !topics.includes(topic)) return null;
  const rule =
    trip === "wa" ? ["waStandard", "waRates"] : trip === "us" ? ["usStandard"] : ["otherScope"];
  const specific = (trip === "us" && interstate[topic]) || reasons[topic];
  const sites =
    trip === "wa"
      ? ["waRule"]
      : trip === "us"
        ? ["usGuide", "usForms", "usRule", "usBinding", "usOpen"]
        : [];
  return { notes: [...rule, ...specific.notes], ask: specific.ask, sites };
}

function step(picks) {
  if (!picks.length) return start;
  if (picks.length === 1 && timing[picks[0]]) return timing[picks[0]];
  const at = moments[picks.at(-1)];
  if (at) return { title: "reason", note: at.note, options: topics };
  const moment = moments[picks.at(-2)];
  const result = outcome(picks[0], picks.at(-1));
  return {
    title: "result",
    note: moment.note,
    options: [],
    notes: result.notes,
    sites: result.sites,
    script: [moment.ask, result.ask, "only"],
  };
}
// Replay only fixed keys, in order. Unknown scope means a real choice.
// Missing, invalid or extra keys never imply consent or pick a rule.
export function review(picks) {
  if (!Array.isArray(picks) || picks.length > 3) return null;
  let page = start;
  const path = [];
  for (const pick of picks) {
    if (!page.options.includes(pick)) return null;
    path.push(pick);
    page = step(path);
  }
  return { ...page, path };
}

export function language(lang) {
  return (key) => words[key][lang === "es" ? 1 : 0];
}
