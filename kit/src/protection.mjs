// The example is temporary. No book, address, claim, attachment or vendor enters here.
export const sites = {
  utc: "https://www.utc.wa.gov/MovingCompanies",
  waHelp: "https://www.utc.wa.gov/hiring-mover",
  federal:
    "https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/are-you-moving/liability-protection",
  states:
    "https://www.fmcsa.dot.gov/consumer-protection/protect-your-move/who-regulates-local-movers",
};
export const choices = {
  route: ["unsure", "washington", "interstate", "another"],
  kind: ["unclear", "weight", "replacement", "different"],
};
export const words = {
  title: ["Loss and damage", "Pérdidas y daños"],
  subtitle: ["Before you sign", "Antes de firmar"],
  openGuide: ["Compare loss protection", "Comparar la protección por pérdidas"],
  done: ["Done", "Listo"],
  close: ["Close this check", "Cerrar esta consulta"],
  intro: [
    "Find the valuation section of the agreement. It describes the mover’s responsibility if something goes missing or breaks. A shipping rate per pound tells you the transport price.",
    "Busca la sección de valoración (valuation) del contrato. Explica la responsabilidad de la empresa si algo se pierde o se rompe. Una tarifa de envío por libra indica el precio del transporte.",
  ],
  privacy: [
    "This check stays here and clears when you close it. It changes no records.",
    "Esta consulta se borra al cerrarla y no modifica tus registros.",
  ],
  route: ["Where does the whole shipment travel?", "¿Por dónde pasa todo el envío?"],
  unsure: ["Unsure or another service", "No lo sé u otro servicio"],
  washington: ["Entirely within Washington", "Solo dentro de Washington"],
  interstate: ["Between US states", "Entre estados de EE. UU."],
  another: ["Entirely within another US state", "Solo dentro de otro estado de EE. UU."],
  routes: [
    "Check the full trip, including storage and any later legs. Two addresses in one state can still involve interstate transport. For rentals, loading only, storage alone or international moves, ask which contract and rules apply.",
    "Verifica todo el trayecto, incluso el almacenamiento y los tramos posteriores. Dos direcciones en un estado pueden implicar transporte interestatal. Para alquiler, solo carga, solo almacenamiento o mudanzas internacionales, pregunta qué contrato y normas se aplican.",
  ],
  waBasic: [
    "For household goods within Washington, compare Basic Value Protection, which limits responsibility by weight, with replacement cost options with or without a deductible.",
    "Para bienes del hogar dentro de Washington, compara la protección básica (Basic Value Protection), que limita la responsabilidad por peso, con las opciones de costo de reposición con o sin deducible.",
  ],
  waCheck: [
    "Ask for the applicable UTC tariff, contract type and date. Washington examples show different rates. If figures conflict, check with the UTC before relying on one. Find the initialed choice and the declared shipment value.",
    "Pide la tarifa de la UTC aplicable, el tipo de contrato y la fecha. Los ejemplos de Washington muestran tarifas distintas. Si las cifras no coinciden, consulta a la UTC. Busca la opción con tus iniciales y el valor declarado del envío.",
  ],
  usFull: [
    "For a covered interstate move, Full Value Protection is the default. Under it, a mover may repair, replace or settle in cash. Check the charge and any deductible.",
    "Para una mudanza interestatal sujeta a estas normas, se aplica por defecto la protección del valor total (Full Value Protection). La empresa puede reparar, reemplazar o pagar una compensación. Verifica el costo y el deducible.",
  ],
  usWeight: [
    "Released Value requires a specific signed agreement. It adds no charge but limits responsibility to 60¢ per pound per article. Check the signed bill of lading or contract.",
    "La opción Released Value requiere un acuerdo específico firmado. No añade un cargo pero limita la responsabilidad a 60 centavos por libra por artículo. Revisa el conocimiento de embarque (bill of lading) o el contrato firmado.",
  ],
  usSpecial: [
    "An item worth over $100 per pound can have special limits. Ask how to list it in writing before pickup.",
    "Un artículo que vale más de $100 por libra puede estar sujeto a límites especiales. Pregunta cómo declararlo por escrito antes de la recogida.",
  ],
  otherRules: [
    "Ask the state regulator which options apply to this service. Check how the contract calculates a loss and whether special items need a separate list.",
    "Consulta al organismo regulador del estado sobre las opciones para este servicio. Pregunta cómo se calcula una pérdida y si hay que declarar ciertos artículos por separado.",
  ],
  kind: ["What does the paperwork offer?", "¿Qué ofrecen los documentos?"],
  unclear: ["Unclear, blank or several options", "Sin aclarar, en blanco o varias opciones"],
  weight: ["Limit per pound per article", "Límite por libra por artículo"],
  replacement: ["Full value or replacement cost", "Valor total o costo de reposición"],
  different: ["Other protection or insurance", "Otra protección o seguro"],
  askSheet: [
    "Ask for a completed copy. Which option is included, which needs a signature, and what would the others cost? Check any revision before signing.",
    "Pide una copia completa. ¿Qué opción se incluye, cuál requiere firma y cuánto cuestan las demás? Revisa los cambios antes de firmar.",
  ],
  askWeight: [
    "Ask whose weight record counts and whether the limit applies to a single article or a packed carton. Confirm exclusions and the claims process in writing.",
    "Pregunta de quién se acepta el registro del peso y si el límite se aplica a un artículo o a una caja empacada. Confirma por escrito las exclusiones y cómo reclamar.",
  ],
  askFull: [
    "Compare the declared value for the whole load, any minimum, the deductible you pay and limits for owner-packed boxes. Ask who decides between repair and replacement.",
    "Compara el valor declarado de toda la carga, el mínimo, el deducible a tu cargo y los límites para las cajas que empacaste. Pregunta quién decide entre reparar y reemplazar.",
  ],
  askOther: [
    "Ask whether this is separate insurance. Request the policy and the provider’s claims contact. Check what the mover still owes under the moving contract.",
    "Pregunta si se trata de un seguro aparte. Pide la póliza y los datos de contacto para reclamos. Verifica qué responsabilidad conserva la empresa según el contrato.",
  ],
  recordNote: [
    "Recording a term in Homer does not select an option with the mover. Keep the signed page and any later changes.",
    "Registrar una condición en Homer no elige una opción con la empresa. Guarda la página firmada y cualquier cambio posterior.",
  ],
  optional: ["Try one article", "Probar con un artículo"],
  one: [
    "I have a written limit per pound per article and the weight of one article.",
    "Tengo un límite escrito por libra por artículo y el peso de un solo artículo.",
  ],
  oneHint: [
    "Use a single item, not a set, carton contents or the entire shipment. You can compare an offered option before signing.",
    "Usa un solo artículo. Evita el peso de un juego, del contenido de una caja o de toda la carga. Puedes comparar una oferta antes de firmar.",
  ],
  rate: ["Cents per pound", "Centavos por libra"],
  centsTip: [
    "Enter cents. For example, $0.60 is 60 cents. Use the written limit, not the freight rate.",
    "Usa centavos. Por ejemplo, $0.60 son 60 centavos. Usa el límite escrito y no la tarifa de transporte.",
  ],
  waUnits: [
    "Enter the number of cents in the applicable terms. Convert dollars to cents by multiplying by 100.",
    "Usa el número de centavos de las condiciones aplicables. Multiplica los dólares por 100 para obtener centavos.",
  ],
  exact: ["Weight in pounds", "Peso en libras"],
  range: ["Use a weight range", "Usar un intervalo de peso"],
  light: ["Lower weight in pounds", "Peso mínimo en libras"],
  heavy: ["Upper weight in pounds", "Peso máximo en libras"],
  price: ["Replacement price in USD · optional", "Precio de reposición en USD · opcional"],
  decimal: [
    "Use up to two decimal places. Leave out currency signs and thousands separators.",
    "Usa hasta dos decimales. Omite los signos monetarios y los separadores de miles.",
  ],
  calculate: ["Compare amounts", "Comparar cantidades"],
  checkOne: [
    "First check the one article statement. Ask for the missing terms or weight if you need them.",
    "Primero verifica la declaración sobre un solo artículo. Pide las condiciones o el peso si te faltan.",
  ],
  checkRate: [
    "Use 1 to 10,000 cents per pound. Confirm the unit on the document.",
    "Usa entre 1 y 10 000 centavos por libra. Verifica la unidad en el documento.",
  ],
  differentRate: [
    "This differs from the federal 60¢ Released Value example. Check the units, route, selected option and current guidance before calculating.",
    "Esta cifra difiere del ejemplo federal de 60 centavos para Released Value. Verifica las unidades, la ruta, la opción y las normas vigentes antes de calcular.",
  ],
  checkLow: [
    "Enter a positive weight up to 10,000 lb for one article.",
    "Indica un peso mayor que cero y de hasta 10 000 lb para un artículo.",
  ],
  checkHigh: [
    "Enter a second weight up to 10,000 lb, at least as high as the first.",
    "Indica un segundo peso igual o mayor al primero y de hasta 10 000 lb.",
  ],
  checkPrice: [
    "Enter a price from $0.01 to $9,999,999.99 or leave it blank.",
    "Escribe un precio de $0.01 a $9,999,999.99 o deja el campo vacío.",
  ],
  example: ["One article · weight illustration", "Un artículo · ejemplo por peso"],
  formula: [
    "Cents per pound × pounds ÷ 100 = dollars",
    "Centavos por libra × libras ÷ 100 = dólares",
  ],
  rounding: [
    "A fraction of a cent is shown between the surrounding cents.",
    "Para las fracciones de centavo se muestran los límites redondeados hacia fuera.",
  ],
  gap: ["Replacement price above illustration", "Cuánto supera el precio al ejemplo"],
  reaches: [
    "The illustration reaches or exceeds the price. It does not promise a replacement.",
    "El ejemplo alcanza o supera el precio. No garantiza la reposición.",
  ],
  priceNone: [
    "Add a replacement price to compare it with this amount.",
    "Añade un precio de reposición para compararlo con esta cifra.",
  ],
  limits: [
    "This only illustrates the weight formula. Actual loss, exclusions and the signed terms can change the outcome. It predicts no payment and creates no claim.",
    "Esto solo ilustra la fórmula por peso. La pérdida real, las exclusiones y el contrato firmado pueden cambiar el resultado. No predice un pago ni presenta una reclamación.",
  ],
  links: ["Check the current rules", "Consultar las normas vigentes"],
  utc: ["Washington UTC · tariff and updates", "UTC de Washington · tarifa y cambios"],
  waHelp: ["Washington UTC · hiring a mover", "UTC de Washington · contratar una mudanza"],
  federal: ["FMCSA · liability and protection", "FMCSA · responsabilidad y protección"],
  states: ["FMCSA · find your state regulator", "FMCSA · consultar al regulador de tu estado"],
};
export const routes = {
  unsure: { steps: ["routes"], links: ["states", "federal", "utc"] },
  washington: { steps: ["waBasic", "waCheck"], links: ["utc", "waHelp"] },
  interstate: { steps: ["usFull", "usWeight", "usSpecial"], links: ["federal"] },
  another: { steps: ["otherRules"], links: ["states"] },
};
export const ask = {
  unclear: "askSheet",
  weight: "askWeight",
  replacement: "askFull",
  different: "askOther",
};

export function empty() {
  return {
    route: "unsure",
    kind: "unclear",
    one: false,
    range: false,
    rate: "",
    low: "",
    high: "",
    price: "",
  };
}
export function eligible(d) {
  return choices.route.includes(d.route) && d.route !== "unsure" && d.kind === "weight";
}
// Decimal ASCII is converted before multiplication. Even the largest
// supported product (1e12) fits exactly in both Int64 and JS safe integers.
function hundredths(str, max) {
  if (typeof str !== "string" || str.length > 32) return null;
  const m = /^ *([0-9]{1,7})(?:[.,]([0-9]{1,2}))? *$/u.exec(str);
  if (!m || m[0].length !== str.length) return null;
  const x = Number(m[1]) * 100 + Number((m[2] ?? "").padEnd(2, "0"));
  return x > 0 && x <= max ? x : null;
}
export function assess(d) {
  if (!eligible(d)) return { state: "guide" };
  if (d.one !== true) return { state: "checkOne" };
  const rate = hundredths(d.rate, 1_000_000);
  if (rate === null || rate < 100) return { state: "checkRate" };
  if (d.route === "interstate" && rate !== 6000) return { state: "differentRate" };
  const low = hundredths(d.low, 1_000_000);
  if (low === null) return { state: "checkLow" };
  const high = d.range === true ? hundredths(d.high, 1_000_000) : low;
  if (high === null || high < low) return { state: "checkHigh" };
  const price =
    typeof d.price === "string" &&
    d.price.length <= 32 &&
    /^ *$/u.test(d.price) &&
    !/[\r\n]/u.test(d.price)
      ? null
      : (hundredths(d.price, 999_999_999) ?? 0);
  if (price === 0) return { state: "checkPrice" };
  const min = Math.floor((low * rate) / 10_000);
  const max = Math.ceil((high * rate) / 10_000);
  return {
    state: "example",
    example: {
      rate,
      low,
      high,
      min,
      max,
      price,
      gapMin: price === null ? null : Math.max(0, price - max),
      gapMax: price === null ? null : Math.max(0, price - min),
      rounded: (low * rate) % 10_000 !== 0 || (high * rate) % 10_000 !== 0,
    },
  };
}
