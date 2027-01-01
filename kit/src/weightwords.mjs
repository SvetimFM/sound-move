// Wording and decisions shared by the offline guide and iPhone. Keep prices
// out of this file. See docs/architecture/weight-tickets.md before updating.
const federalBase =
  "https://www.ecfr.gov/current/title-49/subtitle-B/chapter-III/subchapter-B/part-375/subpart-E";
const tariffBase =
  "https://www.utc.wa.gov/sites/default/files/2026-06/TV-250890%20-%20Tariff%2015-C%20-%20Effective%2020260101.pdf";
export const links = {
  usRules: federalBase,
  usWindow: `${federalBase}/section-375.517`,
  usRecords: `${federalBase}/section-375.519`,
  usNotice: `${federalBase}/section-375.521`,
  usHelp: "https://www.fmcsa.dot.gov/protect-your-move/how-to/subpartE",
  waHelp: "https://www.utc.wa.gov/MovingGuide",
  waWeight: `${tariffBase}#page=42`,
  waAgain: `${tariffBase}#page=48`,
  waLatest: "https://www.utc.wa.gov/MovingCompanies",
  waOrder: "https://www.utc.wa.gov/casedocket/2026/261001/orders",
};
export const words = {
  open: ["Check a weight ticket", "Revisar un comprobante de peso"],
  heading: ["Shipment weight", "Peso del envío"],
  live: [
    "Weight changed? Ask before unloading.",
    "¿Cambió el peso? Pregunta antes de la descarga.",
  ],
  lead: [
    "A request to weigh again can be time-sensitive. Ask the carrier now about the weight, charges and procedure. You can start without a ticket.",
    "Puede haber poco tiempo para pedir otro pesaje. Pregunta ya al transportista por el peso, los cargos y el procedimiento. Puedes empezar sin un comprobante.",
  ],
  trip: ["Which move is this?", "¿Qué tipo de mudanza es?"],
  typeHelp: [
    "Check the full trip and your written terms. A local pickup can be part of an interstate shipment.",
    "Revisa todo el trayecto y las condiciones escritas. Una recogida local puede ser parte de un envío entre estados.",
  ],
  unsure: ["Other or unsure", "Otra o no lo sé"],
  us: [
    "Between US states · nonbinding estimate by weight",
    "Entre estados de EE. UU. · presupuesto no vinculante por peso",
  ],
  wa: [
    "Within Washington · 56 miles or more by weight",
    "Dentro de Washington · 56 millas o más, por peso",
  ],
  unknownHelp: [
    "For a Washington move of 55 miles or less, check the hourly terms. For rentals, binding terms or an uncertain route, verify the method and rules directly. Ask about any fees before agreeing to a service.",
    "Para una mudanza de hasta 55 millas dentro de Washington, verifica las condiciones por hora. Si es un alquiler, un precio vinculante o una ruta incierta, consulta el método y las reglas. Pregunta por los cargos antes de aceptar un servicio.",
  ],
  usTime: [
    "For an individual’s covered household move by truck, if weighed at origin, you can demand another weighing after you are told the billing weight and total charges and before unloading starts.",
    "En una mudanza particular cubierta en camión, si se pesó en origen, puedes exigir otro pesaje tras conocer el peso facturado y los cargos totales y antes de que empiece la descarga.",
  ],
  usCost: [
    "FMCSA says the mover cannot charge for that reweigh. Its result replaces the original weight for billing. Charges can go up or down.",
    "Según la FMCSA, la empresa no puede cobrar ese nuevo pesaje. El resultado sustituye el peso original para facturar. Los cargos pueden subir o bajar.",
  ],
  waTime: [
    "For a covered Washington household move of 56 miles or more, request a reweigh before delivery. Check the mileage basis and ask what it will cost first.",
    "Para una mudanza cubierta en Washington de 56 millas o más, pide otro pesaje antes de la entrega. Verifica cómo miden la distancia y pregunta primero cuánto costará.",
  ],
  waCost: [
    "The UTC tariff puts the scale fee on the customer. The carrier must give you a copy of the scale receipt. Additional charges may depend on the difference in weights. The carrier must tell you the cost before reweighing. Check the tariff in effect for your move.",
    "Según la tarifa de la UTC, el cliente paga la báscula. El transportista debe darte copia del recibo de la báscula. Los cargos adicionales pueden depender de la diferencia de peso. El transportista debe indicar el costo antes del nuevo pesaje. Consulta la tarifa vigente para tu mudanza.",
  ],
  method: ["How was this shipment weighed?", "¿Cómo se pesó este envío?"],
  timing: ["What has happened so far?", "¿Qué ha ocurrido hasta ahora?"],
  unknown: ["I’m not sure", "No lo sé"],
  origin: ["At origin · tare before loading", "En origen · tara antes de cargar"],
  destination: ["At destination · tare after unloading", "En destino · tara después de descargar"],
  alternative: ["Platform scale or another method", "Báscula de plataforma u otro método"],
  pending: [
    "Before unloading · still waiting for weight or total",
    "Antes de descargar · falta el peso o el total",
  ],
  disclosed: [
    "Before unloading · I have the billing weight and total charges",
    "Antes de descargar · ya tengo el peso facturado y los cargos totales",
  ],
  before: ["Still before delivery", "Aún no se ha hecho la entrega"],
  started: [
    "Unloading has started or delivery is over",
    "La descarga ya empezó o terminó la entrega",
  ],
  records: ["Ask for the records", "Pide los comprobantes"],
  actual: ["Ask for the actual figures", "Pide las cifras reales"],
  act: ["If you want a reweigh, ask now", "Si deseas otro pesaje, pídelo ahora"],
  cost: ["Ask the price before deciding", "Pregunta el precio antes de decidir"],
  verify: ["Check which rule applies", "Confirma qué regla se aplica"],
  demand: [
    "I request a reweigh before unloading begins. Please tell me where and when it will take place so I can observe it. Please give me copies of the tickets and the revised charges in writing.",
    "Solicito otro pesaje antes de que empiece la descarga. Indíqueme dónde y cuándo se hará para poder observarlo. Entrégueme copias de los comprobantes y los cargos revisados por escrito.",
  ],
  waiting: [
    "When will I get the billing weight and total charges? If available, please give them to me before unloading. How and where is the shipment weighed? I would like to observe the weighing and have copies of the tickets.",
    "¿Cuándo recibiré el peso facturado y los cargos totales? Si ya están disponibles, indíquemelos antes de descargar. ¿Cómo y dónde se pesa el envío? Me gustaría observar el pesaje y tener copias de los comprobantes.",
  ],
  prices: [
    "Before delivery, please tell me in writing the cost of another weighing, including scale fees and any other charges. How can I observe it? This question does not authorize any service or fee.",
    "Antes de la entrega, indíqueme por escrito cuánto costaría otro pesaje, incluida la báscula y cualquier otro cargo. ¿Cómo puedo observarlo? Esta consulta no autoriza ningún servicio ni cargo.",
  ],
  papers: [
    "Please provide copies of the weight records and an itemized bill. How was the billing weight determined? Please identify any minimum, added weight or adjustment and the terms used.",
    "Entrégueme copias de los comprobantes de peso y una factura detallada. ¿Cómo determinaron el peso facturado? Indiquen los mínimos, pesos adicionales o ajustes y las condiciones aplicadas.",
  ],
  ask: [
    "How is this move priced? Please explain the weight or volume used and show me the records. What options and costs apply if I question the weight?",
    "¿Cómo se calcula el precio de esta mudanza? Explíqueme el peso o volumen utilizado y muéstreme los documentos. ¿Qué opciones y costos hay si cuestiono el peso?",
  ],
  after: [
    "Keep the original tickets, bill, estimate and messages. Ask the regulator promptly about disputed figures or timing.",
    "Guarda los comprobantes originales, la factura, el presupuesto y los mensajes. Consulta cuanto antes al regulador si hay dudas sobre las cifras o los plazos.",
  ],
  backWeigh: [
    "A destination weighing reverses the order. The truck is weighed with the shipment and again after unloading. Ask to observe both. The federal reweigh window above concerns origin weighing.",
    "Al pesar en destino se invierte el orden. Se pesa el camión con el envío y después de descargarlo. Pide observar ambos pesajes. El plazo federal anterior se refiere al pesaje en origen.",
  ],
  platform: [
    "For 3,000 lb or less, a certified platform or warehouse scale may be used before loading or after unloading. Ask how a container or trailer was weighed. Do not combine unlike readings.",
    "Para 3,000 lb o menos puede usarse una báscula certificada de plataforma o almacén antes de cargar o después de descargar. Pregunta cómo pesaron el contenedor o remolque. No combines mediciones distintas.",
  ],
  check: ["What to check on the tickets", "Qué revisar en los comprobantes"],
  common: [
    "Match the carrier, shipment, vehicle or container, date and units. Check other loads, equipment, fuel and people. An axle reading or truck capacity is not a shipment weight.",
    "Compara el transportista, envío, vehículo o contenedor, fecha y unidades. Revisa otras cargas, equipo, combustible y personas. El peso de un eje o la capacidad del camión no indican el peso del envío.",
  ],
  observe: [
    "You can observe each weighing. Ask where and when, with time to attend. Choosing to skip observing a reweigh requires a written waiver. Review anything you are asked to sign.",
    "Puedes observar cada pesaje. Pide el lugar y la hora con tiempo para asistir. Renunciar a observar un nuevo pesaje requiere hacerlo por escrito. Revisa todo lo que te pidan firmar.",
  ],
  usCheck: [
    "Check the certified scale’s full name and location, each date, tare, gross or net labels, vehicle ID, your last name as on the bill of lading, shipment or bill number and weighmaster’s signature. One ticket can show both readings on the same scale. Ask for copies with a bill based on weight.",
    "Verifica nombre y ubicación de la báscula certificada, fechas, indicación de tara, bruto o neto, identificación del vehículo, apellido según la carta de porte, número de envío o de la carta y firma del responsable. Una báscula puede dar un solo comprobante con ambas mediciones. Pide las copias junto con la factura por peso.",
  ],
  conditions: [
    "Check that all moving equipment was on board both times. Everyone steps off. Check that fuel tanks were full both times or, for a tare-first origin weighing, that no fuel was added in between.",
    "El equipo va en el vehículo en ambos pesajes. Todas las personas deben bajar. Verifica que los tanques estuvieran llenos ambas veces o, si primero se pesó la tara en origen, que no se añadiera combustible entre pesajes.",
  ],
  notice: [
    "Paying on delivery? Ask in advance for the actual weight or volume and charges, and give the carrier an address or phone number to reach you separately. Normally you must receive notice at least 24 hours before delivery is offered, excluding Saturdays, Sundays and federal holidays. Exceptions include destination weighing and certain agreements. Check 49 CFR 375.521.",
    "¿Pagas al recibir? Solicita por adelantado el peso o volumen real y los cargos, y da al transportista una dirección o teléfono por separado. Por lo general debes recibir el aviso al menos 24 horas antes de que se ofrezca la entrega, sin contar sábados, domingos ni feriados federales. Hay excepciones por pesaje en destino y ciertos acuerdos. Consulta 49 CFR 375.521.",
  ],
  waCheck: [
    "Ask to witness the weighing and to be told the weight and charges. Check the customer and carrier names, the certified weighing and the records with the bill of lading. Ask how the net weight and any additions were determined.",
    "Pide observar el pesaje y que te indiquen el peso y los cargos. Verifica nombres del cliente y del transportista, el pesaje certificado y los documentos de la carta de porte. Pregunta cómo se determinaron el peso neto y los adicionales.",
  ],
  volume: [
    "Only cubic feet shown? Ask for the basis of any conversion in writing. Never compare volume directly with pounds.",
    "¿Solo aparecen pies cúbicos? Pide por escrito la base de cualquier conversión. Nunca compares volumen directamente con libras.",
  ],
  conversions: [
    "Please explain any conversion from volume to weight in writing.",
    "Explique por escrito cualquier conversión de volumen a peso.",
  ],
  official: ["Official sources", "Fuentes oficiales"],
  usRules: [
    "Federal weighing rules · 49 CFR 375, Subpart E",
    "Reglas federales de pesaje · 49 CFR 375, parte E",
  ],
  usWindow: ["Reweighing · 375.517", "Nuevo pesaje · 375.517"],
  usRecords: ["Weight tickets · 375.519", "Comprobantes · 375.519"],
  usNotice: ["Advance notice · 375.521", "Aviso previo · 375.521"],
  usHelp: ["FMCSA guide", "Guía de la FMCSA"],
  waHelp: ["UTC moving guide", "Guía de mudanzas de la UTC"],
  waWeight: [
    "UTC tariff (2026) · item 115, weighing",
    "Tarifa de la UTC (2026) · punto 115, pesaje",
  ],
  waAgain: [
    "UTC tariff (2026) · item 180, reweighing",
    "Tarifa de la UTC (2026) · punto 180, nuevo pesaje",
  ],
  waOrder: [
    "UTC rate order · December 23, 2026",
    "Orden de tarifas de la UTC · 23 de diciembre de 2026",
  ],
  waLatest: ["UTC carrier information and updates", "Información y actualizaciones de la UTC"],

  checkedOn: [
    "Reviewed December 28, 2026. Check current rules and tariff supplements for your dates. Links need internet.",
    "Revisado el 28 de diciembre de 2026. Consulta las normas y suplementos tarifarios vigentes para tus fechas. Los enlaces requieren internet.",
  ],
  switchLang: ["Español", "English"],
  closeSheet: ["Close", "Cerrar"],
  back: ["Back", "Atrás"],
  goRead: ["Check the figures", "Revisar las cifras"],
  askQuestion: ["Review a question", "Revisar una pregunta"],
  seeSlip: ["Check your documents", "Revisa tus documentos"],
  enter: ["Readings in pounds", "Mediciones en libras"],
  format: [
    "Use pounds only. Write 1,250.50 for one thousand two hundred fifty and a half. Keep missing figures blank.",
    "Usa solo libras. Escribe 1,250.50 para mil doscientas cincuenta libras y media. Deja en blanco lo que falte.",
  ],
  first: ["First weighing", "Primer pesaje"],
  second: ["Reweigh", "Nuevo pesaje"],
  twoWays: [
    "Enter gross and tare together, the net printed on the ticket, or all three. Use a separate section for a reweigh.",
    "Anota juntos el peso bruto y la tara, el peso neto impreso en el comprobante o los tres. Usa otra sección si hubo un nuevo pesaje.",
  ],
  gross: ["Gross · with your shipment", "Bruto · con tu envío"],
  tare: ["Tare · without your shipment", "Tara · sin tu envío"],
  printed: ["Net shown on ticket", "Neto en el comprobante"],
  offer: ["Weight on offer or estimate", "Peso en oferta o presupuesto"],
  bill: ["Weight on bill or request", "Peso en factura o solicitud"],
  optional: ["Compare with other papers", "Comparar con otros documentos"],
  countOnly: [
    "Use the full shipment weight. Leave out rates per 100 lb, estimated truck capacity and separate adjustments.",
    "Usa el peso de todo el envío. Excluye tarifas por 100 lb, capacidad estimada del camión y ajustes por separado.",
  ],
  samePair: [
    "I checked the originals. All figures refer to this shipment in pounds. Each pair uses the same vehicle or container with other loads and conditions accounted for.",
    "Revisé los originales. Todas las cifras son de este envío en libras. Cada par corresponde al mismo vehículo o contenedor y tiene en cuenta otras cargas y condiciones.",
  ],
  addSecond: ["Add a reweigh", "Añadir otro pesaje"],
  dropSecond: ["Remove reweigh", "Quitar nuevo pesaje"],
  forgetSecond: [
    "Remove all reweigh readings from this check?",
    "¿Quitar las cifras del nuevo pesaje de esta revisión?",
  ],
  whyTare: [
    "The truck can carry other loads. Subtract only the matching tare, even if measured last. Ask the carrier about any difference in equipment, fuel or other goods.",
    "El camión puede llevar otras cargas. Resta solo la tara correspondiente aunque se midiera al final. Consulta al transportista sobre cambios de equipo, combustible u otros bienes.",
  ],
  run: ["Compare weights", "Comparar pesos"],
  usePrevious: ["Use linked offer", "Usar oferta vinculada"],
  useReported: ["Use recorded request", "Usar solicitud registrada"],
  useHelp: [
    "These are reported figures from that extra request and its linked offer. Check the source and dates. Your entries here will not change them.",
    "Estas cifras proceden de esa solicitud de pago adicional y su oferta vinculada. Revisa el origen y las fechas. Tus anotaciones aquí no modificarán esas cifras.",
  ],
  noPounds: [
    "A linked figure has no usable pounds. Check the units on the original.",
    "Una de las cifras vinculadas no tiene un valor utilizable en libras. Revisa las unidades del original.",
  ],
  clearFirst: [
    "To use this reading, clear the existing field first.",
    "Para usar esta cifra, borra antes el contenido del campo.",
  ],
  required: [
    "Enter a matching gross and tare, or just the net on this ticket.",
    "Escribe el peso bruto y la tara correspondientes o solo el neto de este comprobante.",
  ],
  invalid: [
    "Enter 0.01 to 2,000,000 lb with up to two decimal places. Use a period for decimals.",
    "Usa entre 0.01 y 2,000,000 lb con hasta dos decimales. Usa un punto para los decimales.",
  ],
  both: [
    "Enter both gross and tare for this weighing, or clear both and use the printed net alone.",
    "Anota el peso bruto y la tara de este pesaje o borra ambos y usa solo el neto impreso.",
  ],
  reversed: [
    "Gross must be higher than tare. Check the labels and the vehicle.",
    "El peso bruto debe superar la tara. Revisa los rótulos y el vehículo.",
  ],
  confirmPairs: [
    "Check the originals, units and matching readings before comparing.",
    "Revisa los originales, las unidades y los pares de cifras antes de comparar.",
  ],
  dismiss: ["Discard the unsaved weight check?", "¿Descartar la revisión de peso sin guardar?"],
  fresh: ["Start over", "Empezar de nuevo"],
  // Pasted content never becomes a shipment detail.
  scan: ["Read ticket lines", "Leer líneas del comprobante"],
  pasteLabel: ["Weight lines from one ticket", "Líneas de peso de un comprobante"],
  pasteHint: [
    "Paste just the labeled lines in pounds. Use one per line, like Gross 13,120 lb. Leave out names, IDs and private details.",
    "Pega solo las líneas de peso rotuladas en libras. Usa una por línea, como Bruto 13,120 lb. Omite nombres, identificadores y datos privados.",
  ],
  onDevice: [
    "Read here on this device. Only matching numbers are offered. Check every digit against the original.",
    "Se lee en este dispositivo. Solo se muestran cifras con el formato indicado. Verifica cada dígito con el original.",
  ],
  readLines: ["Read these lines", "Leer estas líneas"],
  reviewLines: ["Which figures should I use?", "¿Qué cifras uso?"],
  unusable: [
    "I couldn’t separate these readings safely. Use one ticket, include lb on every weight line or enter the figures yourself.",
    "No pude distinguir bien las cifras. Usa un solo comprobante e incluye lb en cada línea de peso o escribe las cifras a mano.",
  ],
  keepExisting: [
    "Already filled · your entry stays",
    "Ya hay una cifra · se conserva tu anotación",
  ],
  chooseNumber: [
    "Select an available figure you checked, or go back to enter one.",
    "Elige una cifra disponible que hayas verificado o vuelve para anotarla.",
  ],
  takeReadings: ["Use selected figures", "Usar cifras elegidas"],
  changedReadings: [
    "The ticket or fields changed. Read the lines again.",
    "El comprobante o los campos cambiaron. Vuelve a leer las líneas.",
  ],
  // Results and compact wording for the reviewed private note.
  result: ["Weight comparison", "Comparación de pesos"],
  computed: ["Gross minus tare", "Bruto menos tara"],
  onlyNet: [
    "Printed net only · no subtraction checked",
    "Solo neto impreso · sin comprobar la resta",
  ],
  netGap: ["Printed minus calculated", "Impreso menos calculado"],
  offerGap: ["First minus offer", "Primero menos oferta"],
  billGap: ["Bill or request minus first", "Factura o solicitud menos primero"],
  changeGap: ["Reweigh minus first", "Nuevo pesaje menos primero"],
  afterGap: ["Bill or request minus reweigh", "Factura o solicitud menos nuevo pesaje"],
  gaps: ["Differences in pounds", "Diferencias en libras"],
  gapHelp: [
    "A plus means the first named weight is higher. A minus means it is lower. Read each difference separately.",
    "El signo más indica que el primer peso indicado es mayor. El signo menos indica que es menor. Lee cada diferencia por separado.",
  ],
  checkNet: [
    "The printed net differs from gross minus tare.",
    "El neto impreso difiere del bruto menos la tara.",
  ],
  checkBill: [
    "The bill or request differs from a ticket figure.",
    "La factura o solicitud difiere de una cifra del comprobante.",
  ],
  checkSecond: ["The two weighings differ.", "Los dos pesajes difieren."],
  checkOffer: ["The first weight differs from the offer.", "El primer peso difiere de la oferta."],
  matches: ["The figures compared here agree.", "Las cifras comparadas aquí coinciden."],
  single: [
    "One net weight, no other figure to compare.",
    "Un peso neto, sin otra cifra para comparar.",
  ],
  arithmetic: ["Here is the calculated shipment weight.", "Este es el peso calculado del envío."],
  limits: [
    "This checks arithmetic only. Ask which weight was used and how minimums, extra items or non-weight charges affect the bill. Keep both tickets.",
    "Esto solo comprueba las cuentas. Pregunta qué peso se usó y cómo afectan a la factura los mínimos, artículos adicionales o cargos ajenos al peso. Guarda ambos comprobantes.",
  ],
  netQuestion: [
    "Please explain the difference between the printed net and gross minus tare. Can we check the original scale records together?",
    "Explique la diferencia entre el neto impreso y el bruto menos la tara. ¿Podemos revisar juntos los comprobantes originales de la báscula?",
  ],
  billQuestion: [
    "Which weight did you use for the bill? Please explain any minimums, additions or other adjustments in writing.",
    "¿Qué peso usaron para la factura? Expliquen por escrito los mínimos, adicionales u otros ajustes.",
  ],
  weighQuestion: [
    "How does the second weighing affect the bill? Please show the calculation.",
    "¿Cómo afecta el segundo pesaje a la factura? Muéstrenme el cálculo.",
  ],
  offerQuestion: [
    "Why does the weight differ from the offer? Please show the list of goods and the basis of the estimate.",
    "¿Por qué difiere el peso de la oferta? Muéstrenme la lista de bienes y la base del presupuesto.",
  ],
  missingQuestion: [
    "Please help me compare my ticket with the original scale records and the billing calculation.",
    "Ayúdenme a comparar mi comprobante con los registros originales de la báscula y el cálculo de la factura.",
  ],
  uses: [
    "Comparisons use gross minus tare when both are available. Otherwise they use the printed net.",
    "Las comparaciones usan el bruto menos la tara cuando se conocen ambos. Si faltan ambos, usan el neto impreso.",
  ],
  edit: ["Edit readings", "Editar cifras"],
  noteTitle: ["Weight check · lb", "Revisión de peso · lb"],
  formula: ["Gross − tare = net", "Bruto − tara = neto"],
  firstTag: ["First", "Primero"],
  nextTag: ["Reweigh", "Nuevo pesaje"],
  netTag: ["Printed net", "Neto impreso"],
  shownTag: ["Printed − calculated", "Impreso − calculado"],
  offerGapTag: ["First − offer", "Primero − oferta"],
  billGapTag: ["Bill or request − first", "Factura o solicitud − primero"],
  changeGapTag: ["Reweigh − first", "Nuevo pesaje − primero"],
  afterGapTag: ["Bill or request − reweigh", "Factura o solicitud − nuevo pesaje"],
  sample: ["Practice move · fictional figures", "Mudanza de práctica · cifras ficticias"],
  discardRead: ["Discard the pasted lines?", "¿Descartar las líneas pegadas?"],
  savedReweigh: [
    "You entered a reweigh. Ask which tickets were used and how the bill changed.",
    "Anotaste un nuevo pesaje. Pregunta qué comprobantes usaron y cómo cambió la factura.",
  ],
  confirmDemand: [
    "I reviewed this request. I have the billing weight and total charges, unloading has not started and I want a reweigh.",
    "Revisé la solicitud. Tengo el peso facturado y los cargos totales, la descarga no ha empezado y quiero otro pesaje.",
  ],
  loading: ["Checking current records…", "Revisando los datos actuales…"],
  cancel: ["Cancel", "Cancelar"],
  discard: ["Discard", "Descartar"],
  pasteAction: ["Paste one ticket", "Pegar un comprobante"],
  offerTag: ["Offer", "Oferta"],
  billTag: ["Bill or request", "Factura o solicitud"],
  header: ["My readings for review", "Mis cifras para revisar"],
  reviewNote: ["Review a note", "Revisar una nota"],
  privateNote: [
    "Save this as a paperwork note in this move’s history. Anyone with access to the move may see it. Nothing else changes. Keep your original documents.",
    "Guarda esta nota en los documentos del historial de la mudanza. Quien tenga acceso a la mudanza podrá verla. Nada más cambia. Conserva los originales.",
  ],
  inTab: [
    "This guide keeps the move in this tab. Save a current copy of your move to keep the note after closing it.",
    "Esta guía guarda la mudanza en esta pestaña. Guarda una copia actual de la mudanza para conservar la nota después de cerrar.",
  ],
  saveCheck: [
    "I checked these figures and want this exact note in the move.",
    "Revisé las cifras y quiero guardar esta nota exacta en la mudanza.",
  ],
  save: ["Save note", "Guardar nota"],
  saved: ["Note saved", "Nota guardada"],
  failed: [
    "No note saved. Check the move and space for notes, then try again.",
    "No se guardó la nota. Revisa la mudanza y el espacio para notas e inténtalo de nuevo.",
  ],
  stale: [
    "The move changed. Close and reopen this check to review the current records.",
    "La mudanza cambió. Cierra y vuelve a abrir esta revisión para consultar los datos actuales.",
  ],
  include: [
    "Include my checked figures and differences",
    "Incluir mis cifras y diferencias revisadas",
  ],
  question: ["Your question for the carrier", "Tu pregunta para el transportista"],
  privateCopy: [
    "I reviewed these words and any figures. I choose what to share and with whom.",
    "Revisé este texto y las cifras incluidas. Yo elijo qué compartir y con quién.",
  ],
  reviewFirst: [
    "Review the current text before continuing.",
    "Revisa el texto actual antes de continuar.",
  ],
  noSending: [
    "Homer won’t contact anyone. If timing matters, ask the carrier directly now.",
    "Homer no contactará a nadie. Si hay poco tiempo, pregunta al transportista ahora.",
  ],
  copyHelp: [
    "Other apps may read copied text. When printing, turn off headers and footers to hide the file path.",
    "Otras aplicaciones podrían leer el texto copiado. Al imprimir, desactiva los encabezados y pies para ocultar la ruta del archivo.",
  ],
  share: ["Share question", "Compartir pregunta"],
  copy: ["Copy question", "Copiar pregunta"],
  print: ["Print question", "Imprimir pregunta"],
  copied: ["Question copied. Nothing sent.", "Pregunta copiada. No se envió nada."],
  copyFailed: [
    "Copy unavailable. Select the reviewed text and copy it yourself.",
    "No se puede copiar. Selecciona el texto revisado y cópialo.",
  ],
  printFailed: ["Printing is unavailable here.", "No se puede imprimir aquí."],
  noPrint: [
    "This weight check is private. Only a reviewed question can be printed.",
    "Esta revisión de peso es privada. Solo se puede imprimir una pregunta revisada.",
  ],
  temporary: [
    "Temporary check. Closing it clears your entries.",
    "Revisión temporal. Al cerrarla se borran tus anotaciones.",
  ],
};

export function language(lang) {
  const i = lang === "es" ? 1 : 0;
  return (k) => words[k][i];
}
export const routes = {
  unsure: {
    tips: ["unknownHelp"],
    methods: [],
    moments: [],
    checks: ["common", "volume"],
    links: ["waHelp", "waLatest", "usHelp", "usRules"],
  },
  us: {
    tips: ["usTime", "usCost"],
    methods: ["unknown", "origin", "destination", "alternative"],
    moments: ["unknown", "pending", "disclosed", "started"],
    checks: ["observe", "usCheck", "common", "conditions", "notice", "volume"],
    links: ["usWindow", "usRecords", "usNotice", "usRules", "usHelp"],
  },
  wa: {
    tips: ["waTime", "waCost"],
    methods: [],
    moments: ["unknown", "before", "started"],
    checks: ["waCheck", "common", "volume"],
    links: ["waLatest", "waAgain", "waWeight", "waOrder", "waHelp"],
  },
};
export const prompts = {
  ask: "verify",
  waiting: "actual",
  demand: "act",
  prices: "cost",
  papers: "records",
};
export const methods = ["unknown", "origin", "destination", "alternative"];
export const moments = ["unknown", "pending", "disclosed", "before", "started"];
export const fields = {
  gross: "gross",
  tare: "tare",
  printed: "printed",
  againGross: "gross",
  againTare: "tare",
  againPrinted: "printed",
  offer: "offer",
  bill: "bill",
};
export const tickets = {
  first: ["gross", "tare", "printed"],
  second: ["againGross", "againTare", "againPrinted"],
};
export const questions = {
  checkNet: "netQuestion",
  checkBill: "billQuestion",
  checkSecond: "weighQuestion",
  checkOffer: "offerQuestion",
  matches: "missingQuestion",
  single: "missingQuestion",
  arithmetic: "missingQuestion",
};
// Patterns are shared with NSRegularExpression. Every candidate MUST
// consume its entire line. The loose matches below can only veto a read.
const mass = "(?:[0-9]{1,7}|[0-9]{1,3}(?:,[0-9]{3}){1,2})(?:\\.[0-9]{1,2})?";
const lb = "(?:lb[s]?\\.?|pounds?|libras?)";
const rowWord = "(gross|tare|net|bruto|tara|neto)";
const prefix = "(?:(?:peso|weight)[ \\t]+)?";
const suffix = "(?:[ \\t]+(?:wt\\.?|weight|peso))?";
const separator = "(?:[ \\t]*[:=][ \\t]*|[ \\t]+)";
const token = "(?:^|[^a-záéíóúñ])";
const end = "(?:$|[^a-záéíóúñ])";
export const patterns = {
  amountPattern: mass,
  rowPattern: `${prefix + rowWord + suffix + separator}(${mass})[ \\t]*${lb}`,
  uncertainPattern:
    token +
    "(?:gross|tare|net|neto|bruto|tara|bruta|neta|axles?|eje[s]?|capacity|capacidad|gvw[r]?|peso|weight|pounds?|libras?|lb[s]?)" +
    end,
  otherUnitsPattern:
    token +
    "(?:kg[s]?|kilos?|kilograms?|kilogramos?|g|gr[.]?|grams?|gramos?|oz|onzas?|tons?|toneladas?|tonnes?|tonne|cwt|t|cu[. \\t]*ft|cubic|pies[ \\t]+c[uú]bicos|ft[ \\t]*[³3]|cf|m[ \\t]*[³3]|volume|volumen|additive|aditivo|minimum|m[ií]nimo)" +
    end,
  ticketPattern:
    token +
    "(?:tickets?|slips?|comprobantes?|boletos?|reweigh[ -]?(?:ing)?|re[- ]?pesaje|nuevo[ \\t]+pesaje)" +
    end,
  hiddenPattern: "[\\p{Cc}\\p{Cf}\\p{Cs}\\p{Zl}\\p{Zp}]",
};
