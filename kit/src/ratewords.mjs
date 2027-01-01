// Reviewed as pairs for the two worksheets. No entries from a move.
export const words = {
  title: ["Check a rate", "Calcular una tarifa"],
  calculate: ["Calculate", "Calcular"],
  choice: ["Billed by", "Cómo te cobran"],
  clear: ["Clear rate", "Borrar tarifa"],
  close: ["Close", "Cerrar"],
  done: ["Done", "Listo"],
  language: ["Español", "English"],
  timeRule: ["Time on the bill", "Tiempo facturado"],
  lowPrice: ["Rate in USD", "Tarifa en USD"],
  highPrice: ["High rate, if different", "Tarifa máxima, si es distinta"],
  optional: ["Optional", "Opcional"],
  integer: ["Whole number", "Número entero"],
  high: ["high", "máximo"],
  optionalValue: ["optional", "opcional"],
  result: ["Calculated charge", "Cargo calculado"],
  initial: [
    "Enter the price from your agreement. No estimate is assumed.",
    "Escribe el precio del acuerdo. No se presupone ninguna tarifa.",
  ],
  rateFormat: [
    "Use a point for cents, as in $125.50. A comma groups thousands. Use only prices from your paperwork.",
    "Usa un punto para los centavos, como en $125.50. La coma separa los miles. Usa los precios que figuran en tus documentos.",
  ],
  privacy: [
    "Use your own prices. Closing clears this calculation. No trip details are required.",
    "Usa tus propios precios. Al cerrar se borra el cálculo. No hacen falta los datos del viaje.",
  ],
  changing: [
    "Changing the billing unit clears its rate and quantities.",
    "Al cambiar la unidad de cobro se borran la tarifa y las cantidades.",
  ],
  optionalHigh: [
    "High values are optional. Enter a single amount or a low and high range.",
    "Los máximos son opcionales. Escribe una sola cantidad o un mínimo y un máximo.",
  ],
  times: [
    "Enter 0 for included travel or no minimum. Count travel only once. Check separate travel rates and minimums on each shift.",
    "Pon 0 si el viaje ya está incluido o no hay mínimo. Cuenta el viaje una sola vez. Comprueba si hay otra tarifa de viaje y qué mínimo corresponde a cada turno.",
  ],
  explain: [
    "These are planning figures in USD. Totals keep partial cents until the end, rounding down at the low end and up at the high end. A company may bill differently. Ask for its actual terms in writing.",
    "Estimación en USD para planificar. Las fracciones de centavo se conservan hasta el final. El mínimo se redondea hacia abajo y el máximo hacia arriba. La empresa puede cobrar de otra manera. Pide las condiciones por escrito.",
  ],
  fixed: ["Single price", "Precio único"],
  crewTime: ["Hour for the whole crew", "Hora por cuadrilla"],
  workerTime: ["Hour per worker", "Hora por trabajador"],
  day: ["Day per unit", "Día por unidad"],
  month: ["Month per unit", "Mes por unidad"],
  mile: ["Trip · extra mile", "Viaje · milla extra"],
  dailyMiles: ["Pooled days · extra mile", "Días juntos · milla extra"],
  fuel: ["Fuel per US gallon", "Combustible por galón"],
  fixedHint: [
    "Use a single amount or range. Leave out deposits credited toward a price and anything already included in another line.",
    "Usa un precio o un intervalo. No sumes depósitos que se descuentan del precio ni cargos que ya figuran en otra partida.",
  ],
  crewTimeHint: [
    "Use one line per shift. Enter the combined hourly charge, without multiplying it by the crew size.",
    "Usa una línea por turno. Escribe el precio por hora de toda la cuadrilla. No lo multipliques por el número de trabajadores.",
  ],
  workerTimeHint: [
    "Use one line per shift at a per-person rate. Check if travel and waiting have separate rates.",
    "Usa una línea por turno con la tarifa de una persona. Pregunta si los viajes y las esperas tienen otras tarifas.",
  ],
  dayHint: [
    "Use billed days from the agreement. Count the equipment units rented at that rate.",
    "Usa los días que se cobran según el acuerdo. Cuenta las unidades de equipo alquiladas a esa tarifa.",
  ],
  monthHint: [
    "Use billed months from the agreement. Count the containers or other units at the same price.",
    "Usa los meses que se cobran según el acuerdo. Cuenta los contenedores u otras unidades al mismo precio.",
  ],
  mileHint: [
    "Include all miles expected, including a return trip. Use 0 when no miles are included.",
    "Incluye todas las millas previstas, también las de regreso. Pon 0 si la tarifa no incluye millas.",
  ],
  dailyMilesHint: [
    "Use this only if the allowance can be combined across days. For a limit that resets daily, use a separate trip allowance line per day.",
    "Úsalo solo si puedes sumar las millas incluidas de varios días. Si el límite se reinicia a diario, calcula cada día por separado con la opción por viaje.",
  ],
  fuelHint: [
    "Include all driving miles, even those included in a rental. Use whole numbers for expected miles per US gallon with the vehicle loaded.",
    "Cuenta todas las millas recorridas, incluso las que cubre el alquiler. Usa números enteros para las millas previstas por galón de EE. UU. con el vehículo cargado.",
  ],
  unspecified: ["Choose the written rule", "Elige la regla que figura por escrito"],
  nearest: ["Nearest 15 minutes", "Al cuarto de hora más cercano"],
  minute: ["By the minute", "Por minuto"],
  up: ["Round up to an increment", "Redondear al bloque superior"],
  unspecifiedHint: [
    "Check whether the company records exact minutes or rounds the total.",
    "Revisa si la empresa registra los minutos exactos o redondea el total.",
  ],
  nearestHint: [
    "Add work and extra travel once. For example, 67 minutes becomes 60 and 68 becomes 75. Then apply the stated minimum.",
    "Suma el trabajo y el viaje adicional una vez. Por ejemplo, 67 minutos se redondean a 60 y 68 a 75. Después aplica el mínimo indicado.",
  ],
  minuteHint: [
    "Use the work and extra travel minutes together. Apply the minimum once.",
    "Suma los minutos de trabajo y de viaje adicional. Aplica el mínimo una vez.",
  ],
  upHint: [
    "Only use this if the terms explicitly round up. At a 15-minute increment, 61 minutes becomes 75.",
    "Úsalo solo si el acuerdo dice que se redondea hacia arriba. Con bloques de 15 minutos, 61 minutos pasan a 75.",
  ],
  units: ["Units", "Unidades"],
  workers: ["Workers", "Trabajadores"],
  work: ["Work minutes", "Minutos de trabajo"],
  days: ["Billed days", "Días facturados"],
  months: ["Billed months", "Meses facturados"],
  driven: ["Total miles driven", "Total de millas recorridas"],
  travel: ["Extra travel minutes", "Minutos adicionales de viaje"],
  minimum: ["Minimum minutes", "Mínimo de minutos"],
  increment: ["Billing increment in minutes", "Duración del bloque de cobro en minutos"],
  allowance: ["Miles included in trip", "Millas incluidas en el viaje"],
  perDay: ["Miles included per day", "Millas incluidas por día"],
  mpg: ["Miles per gallon", "Millas por galón"],
  questions: ["Questions for a hired mover", "Preguntas para la empresa de mudanzas"],
  shipment: ["Whole shipment", "Trayecto completo de la mudanza"],
  unknown: ["Route unclear", "No lo sé"],
  washington: ["Within Washington", "Dentro de Washington"],
  interstate: ["Between US states", "Entre estados de EE. UU."],
  otherState: ["Within another state", "Dentro de otro estado"],
  distance: ["Mover’s billing distance in miles", "Distancia que cobra la empresa, en millas"],
  badDistance: [
    "Use the mover’s whole billing miles, or leave blank.",
    "Usa la distancia que cobra la empresa en millas enteras o deja el campo en blanco.",
  ],
  waGuide: ["Washington UTC moving guide", "Guía de mudanzas de la UTC de Washington"],
  waTariff: ["UTC tariffs and time options", "Tarifas y opciones de registro de tiempo de la UTC"],
  usGuide: ["FMCSA mover guide", "Guía de la FMCSA para mudanzas"],
  online: ["opens an external site", "abre un sitio externo"],
  shortWA: [
    "For a household mover within Washington up to 55 miles, ask how crew size, hours and hourly rates determine the price. Check the bill of lading for travel, breaks and the minimum. Ask whether the mover uses the nearest 15 minutes or has filed to record each minute. Ask for the written overtime estimate and your advance approval.",
    "Para una mudanza de hasta 55 millas dentro de Washington, pregunta cómo influyen el número de trabajadores, las horas y la tarifa por hora. Revisa en el documento de transporte los viajes, las pausas y el mínimo. Pregunta si redondean al cuarto de hora más cercano o si declararon que registran cada minuto. Para las horas extra, pide el presupuesto por escrito y la constancia de tu autorización previa.",
  ],
  longWA: [
    "For 56 miles or more within Washington, ask for the shipment weight and hauling distance used to price the move.",
    "Si son 56 millas o más dentro de Washington, pregunta qué peso de la carga y qué distancia de transporte usaron para calcular el precio.",
  ],
  checkWA: [
    "Confirm the mileage basis and current tariff with the mover or UTC. These questions don’t set rental or labor-only prices.",
    "Confirma con la empresa o la UTC cómo cuentan las millas y cuál es la tarifa vigente. Esto no determina el precio de un alquiler ni de un servicio de mano de obra sin transporte.",
  ],
  checkUS: [
    "For a shipment between states, check FMCSA’s guidance on estimates. Ask which charges depend on weight, volume, added services or actual work.",
    "Si la mudanza es entre estados, consulta las indicaciones de la FMCSA sobre presupuestos. Pregunta qué cargos dependen del peso, el volumen, los servicios adicionales o el trabajo realizado.",
  ],
  checkRoute: [
    "Confirm the route and regulator first. Ask how the company measures time, distance or weight and what its price includes.",
    "Confirma primero el trayecto y qué organismo lo regula. Pregunta cómo mide la empresa el tiempo, la distancia o el peso y qué incluye el precio.",
  ],
  badRate: [
    "Enter the written rate in USD. A high rate must be at least the low rate.",
    "Escribe la tarifa indicada en USD. La máxima debe ser igual o mayor que la mínima.",
  ],
  badMoney: [
    "Use a USD amount up to $9,999,999.99 with no more than two decimal places.",
    "Usa un importe en USD de hasta $9,999,999.99 con un punto y hasta dos decimales. Por ejemplo, escribe 125.50 para 125 dólares con 50 centavos.",
  ],
  badHigh: [
    "The high rate must be at least the low rate.",
    "La tarifa máxima debe ser igual o mayor que la mínima.",
  ],
  badLow: [
    "Enter a single rate or the lower rate in USD.",
    "Escribe la tarifa única o la mínima en USD.",
  ],
  badWhole: [
    "Use whole numbers for counts, minutes, miles and fuel economy.",
    "Usa números enteros para las cantidades, los minutos, las millas y el rendimiento del combustible.",
  ],
  needInteger: ["Enter {0} as a whole number.", "Escribe un número entero en «{0}»."],
  badTime: [
    "Enter 1–10,080 work minutes and 0–10,080 extra travel minutes. Check both ranges.",
    "Indica de 1 a 10,080 minutos de trabajo y de 0 a 10,080 minutos de viaje adicional. Revisa los dos intervalos.",
  ],
  badRecording: [
    "Choose how the company records time and check the increment.",
    "Elige cómo registra el tiempo la empresa y revisa la duración de cada bloque.",
  ],
  badZero: [
    "This rounds to zero minutes. Check the minimum or ask how short jobs are billed.",
    "El resultado se redondea a cero minutos. Revisa el mínimo o pregunta cómo se cobran los trabajos cortos.",
  ],
  badMinimum: ["Enter a minimum of 0–10,080 minutes.", "Indica un mínimo de 0 a 10,080 minutos."],
  badIncrement: [
    "Use a minimum that’s a multiple of your billing increment (1–1,440 minutes).",
    "Usa un mínimo múltiplo del bloque de cobro (de 1 a 1,440 minutos).",
  ],
  badSingle: [
    "For a one-minute increment choose By the minute.",
    "Si el bloque dura un minuto, elige «Por minuto».",
  ],
  badWorkers: ["Enter 1–100 workers or units.", "Indica de 1 a 100 trabajadores o unidades."],
  badPeriod: ["Enter 1–366 days or 1–120 months.", "Indica de 1 a 366 días o de 1 a 120 meses."],
  badMileage: [
    "Enter 0–100,000 driven and included miles. Use 1–366 billed days.",
    "Indica de 0 a 100,000 millas recorridas e incluidas. Usa de 1 a 366 días facturados.",
  ],
  badFuel: [
    "Enter 0–100,000 total miles and 1–150 mpg. Check the range.",
    "Indica de 0 a 100,000 millas en total y de 1 a 150 millas por galón. Revisa el intervalo.",
  ],
  badFields: [
    "Review the calculation. Some inputs are missing or belong to another billing method.",
    "Revisa el cálculo. Faltan datos o hay datos de otra unidad de cobro.",
  ],
  badLimit: [
    "Check the units. Keep each option at or below $9,999,999.99.",
    "Revisa las unidades. El importe máximo de cada opción es $9,999,999.99.",
  ],
  badBand: ["Check the low and high quantities.", "Revisa las cantidades mínima y máxima."],
  badChoice: ["Choose the billing unit.", "Elige la unidad de cobro."],
  fixedMethod: ["{0} as a single amount.", "{0} como importe único."],
  timeMethod: [
    "{0} min work + {1} min travel. {2} min {3}. Minimum {4} min. {5} {6} × {7} billed min ÷ 60.",
    "{0} min de trabajo + {1} min de viaje. {2} min {3}. Mínimo de {4} min. {5} {6} × {7} min facturados ÷ 60.",
  ],
  roundedNearest: [
    "rounded to the nearest 15 minutes",
    "redondeados al cuarto de hora más cercano",
  ],
  roundedUp: [
    "rounded up in {0}-minute increments",
    "redondeados hacia arriba en bloques de {0} min",
  ],
  recordMinute: ["by the minute", "con registro por minuto"],
  crewPrice: ["per hour for the crew", "por hora para toda la cuadrilla"],
  oneWorker: ["per worker per hour × 1 worker", "por hora por trabajador × 1 trabajador"],
  manyWorkers: ["per worker per hour × {0} workers", "por hora por trabajador × {0} trabajadores"],
  perPeriod: ["{0} per {1} × {2} billed {3} × {4} {5}.", "{0} por {1} × {2} {3} × {4} {5}."],
  aDay: ["day", "día"],
  aMonth: ["month", "mes"],
  oneDay: ["day", "día facturado"],
  manyDays: ["days", "días facturados"],
  oneMonth: ["month", "mes facturado"],
  manyMonths: ["months", "meses facturados"],
  oneUnit: ["unit", "unidad"],
  manyUnits: ["units", "unidades"],
  mileMethod: [
    "{0} mi driven less {1}. {2} per extra mile × {3} mi.",
    "{0} mi recorridas menos {1}. {2} por milla adicional × {3} mi.",
  ],
  included: ["{0} mi included", "{0} mi incluidas"],
  pooled: ["{0} mi/day × {1} days pooled", "{0} mi/día × {1} días acumulados"],
  onePooled: ["{0} mi/day × 1 day pooled", "{0} mi/día × 1 día"],
  fuelMethod: [
    "{0} mi driven ÷ {1} mpg × {2} per US gallon. The lower cost uses the higher mpg.",
    "{0} mi recorridas ÷ {1} millas por galón × {2} por galón de EE. UU. El menor costo usa el mayor rendimiento.",
  ],
  badOther: [
    "Check the billing method. Some fields belong to another unit.",
    "Revisa la unidad de cobro. Algunos campos pertenecen a otra unidad.",
  ],
  badOtherStep: [
    "Check the recording rule and remove the extra increment.",
    "Revisa la regla de registro y retira el bloque adicional.",
  ],
  badOtherRate: [
    "Only an hourly rate can have a time rule.",
    "Solo las tarifas por hora admiten una regla de registro de tiempo.",
  ],
  badAll: ["Check the inputs for this rate.", "Revisa los datos de esta tarifa."],
  badQuarter: [
    "Check the nearest-quarter recording method.",
    "Revisa cómo se redondea al cuarto de hora más cercano.",
  ],
  blankMinutes: [
    "Enter all required quantities. Use 0 for included travel or no minimum.",
    "Completa las cantidades obligatorias. Pon 0 si el viaje ya está incluido o no hay mínimo.",
  ],
  total: ["See charge", "Ver cargo"],
  unitsHint: [
    "Enter whole numbers for counts, minutes and miles.",
    "Usa números enteros para las cantidades, los minutos y las millas.",
  ],
  openOptions: [
    "Use Compare costs to keep several prices in a plan.",
    "Para guardar varios precios en un plan, usa «Compare costs» en inglés.",
  ],
};
export function say(key, lang = "en") {
  return words[key][lang === "es" ? 1 : 0];
}

// Slots come only from validated numbers or fixed phrases.
export function phrase(key, lang, ...args) {
  return say(key, lang).replace(/\{([0-9])\}/g, (_, i) => String(args[Number(i)]));
}
export const units = {
  fixed: "fixed",
  crew_time: "crewTime",
  worker_time: "workerTime",
  day: "day",
  month: "month",
  mile: "mile",
  daily_miles: "dailyMiles",
  fuel: "fuel",
};
export const rules = { "": "unspecified", nearest: "nearest", minute: "minute", up: "up" };
export function choices(source, lang) {
  return Object.fromEntries(Object.entries(source).map(([k, key]) => [k, say(key, lang)]));
}
