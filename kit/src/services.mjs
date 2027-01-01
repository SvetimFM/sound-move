// Used by the portable guide and by kit/make-services.mjs to generate
// Swift. References, assumptions and review dates in utility-days.md.
export const sites = {
  scamSource: "https://seattle.gov/city-light/start-or-stop-service/scams",
  billHelp:
    "https://seattle.gov/utilities/your-services/discounts-and-incentives/utility-bill-assistance",
  cityPortal: "https://myutilities.seattle.gov/",
  electricitySource: "https://www.seattle.gov/city-light/start-or-stop-service",
  ownerSource:
    "https://www.seattle.gov/utilities/your-services/accounts-and-payments/start-or-stop-services/new-to-the-area",
  movingSource:
    "https://seattle.gov/utilities/your-services/accounts-and-payments/start-or-stop-services",
};
export const phone = "206-684-3000";
export const choices = {
  role: ["unsure", "renter", "owner"],
  electric: ["unsure", "cityLight", "another"],
  payer: ["unsure", "direct", "shared"],
  water: ["unsure", "spu", "another"],
};
export const words = {
  launch: ["Utilities & suspicious bills", "Servicios y cobros sospechosos"],
  title: ["Power, water & bills", "Luz, agua y facturas"],
  close: ["Close", "Cerrar"],
  old: ["Old home", "Vivienda anterior"],
  new: ["New home", "Nueva vivienda"],
  checkOld: ["Check the old home", "Revisar la vivienda anterior"],
  checkNew: ["Check the new home", "Revisar la nueva vivienda"],
  switchNotice: [
    "Switching homes clears these answers.",
    "Al cambiar de vivienda se borran estas respuestas.",
  ],
  scam: ["A caller threatens a shutoff?", "¿Te llaman y amenazan con cortar el servicio?"],
  pause: [
    "Hang up. Don’t follow a link, share a code or pay by app or prepaid card. City Light won’t call demanding immediate payment or financial details.",
    "Cuelga. No abras enlaces, no compartas códigos ni pagues por aplicación o tarjeta prepagada. City Light no te llamará para exigir un pago inmediato ni datos financieros.",
  ],
  callback: [
    "Check with your provider using a trusted bill. For Seattle City Light or SPU, call the city directly.",
    "Verifica con tu proveedor usando una factura de confianza. Para Seattle City Light o SPU, llama directamente a la Ciudad.",
  ],
  customerService: ["Seattle customer service", "Atención al cliente de Seattle"],
  scamSource: ["City Light scam alerts", "Alertas de fraude de City Light"],
  billHelp: ["Seattle bill assistance", "Ayuda de Seattle para pagar facturas"],
  support: [
    "Ask Seattle customer service for free language help, a payment plan or information on the Utility Discount Program.",
    "Pide a la Ciudad atención gratuita en tu idioma, un plan de pagos o información sobre el programa de descuentos Utility Discount Program.",
  ],
  cityPortal: ["Seattle · start or stop service", "Seattle · iniciar o terminar el servicio"],
  electricitySource: ["City Light · change of occupancy", "City Light · cambio de ocupantes"],
  ownerSource: ["SPU · owner and renter accounts", "SPU · cuentas de propietarios e inquilinos"],
  movingSource: ["Seattle · moving and final bills", "Seattle · mudanza y facturas finales"],
  opens: ["opens in a new tab", "se abre en otra pestaña"],
  privacy: [
    "Check a bill or ask the building manager. A city name alone can’t identify the provider. Leave account and payment details with the provider.",
    "Consulta una factura o pregunta a la administración. El nombre de la ciudad no basta para identificar al proveedor. Da los datos de cuenta y pago solo al proveedor.",
  ],
  temporary: ["Answers clear when you close.", "Las respuestas se borran al cerrar."],
  role: ["At this home, are you…", "En esta vivienda, ¿eres…?"],
  unsure: ["Not sure", "No lo sé"],
  renter: ["A renter", "Inquilino o inquilina"],
  owner: ["An owner", "Propietario o propietaria"],
  electric: ["Who supplies electricity?", "¿Quién suministra la electricidad?"],
  cityLight: ["Seattle City Light", "Seattle City Light"],
  another: ["Another provider", "Otro proveedor"],
  payer: ["Who holds the electricity account?", "¿Quién es titular de la cuenta de luz?"],
  direct: ["Me or my household", "Mi hogar o yo"],
  shared: ["Another party, like the building", "Otra persona o el edificio"],
  water: [
    "Does Seattle Public Utilities (SPU) handle water, sewer or waste here?",
    "¿Gestiona Seattle Public Utilities (SPU) el agua, el alcantarillado o los residuos aquí?",
  ],
  spu: ["SPU for at least one service", "SPU para uno o más"],
  checklist: ["See my checklist", "Ver mi lista"],
  change: ["Change answers", "Cambiar respuestas"],
  leaving: ["Before you leave", "Antes de irte"],
  arriving: ["Before you move in", "Antes de mudarte"],
  ask: ["What to ask", "Qué preguntar"],
  askOld: [
    "“When does my responsibility end? What reading is needed, who gets the final bill and how can I confirm the account is closed or transferred?”",
    "«¿Cuándo termina mi responsabilidad? ¿Qué lectura hace falta, quién recibe la última factura y cómo confirmo que se cerró o transfirió la cuenta?»",
  ],
  askNew: [
    "“When does my responsibility start? How do we keep service on? What fees apply and when should I expect the first bill?”",
    "«¿Desde cuándo soy responsable? ¿Cómo evitamos un corte? ¿Qué cargos hay y cuándo llegará la primera factura?»",
  ],
  powerHeading: ["Electricity", "Electricidad"],
  waterHeading: ["Water, sewer & waste", "Agua, alcantarillado y residuos"],
  finish: ["Before you hang up", "Antes de colgar"],
  verifyPower: [
    "Find the provider on a trusted bill or ask the manager. Call its published number to confirm who needs to report the change.",
    "Identifica al proveedor en una factura de confianza o pregunta a la administración. Llama al número oficial para confirmar quién debe avisar del cambio.",
  ],
  reportPower: [
    "Notify City Light promptly. It asks both owners and tenants to report occupancy or ownership changes within 10 business days.",
    "Avisa cuanto antes a City Light. Pide tanto a propietarios como a inquilinos que informen de cambios de ocupación o propiedad en un plazo de 10 días hábiles.",
  ],
  otherPower: [
    "Check the electricity provider’s own notice period and how to report the move.",
    "Consulta al proveedor de luz con qué antelación debes avisar y cómo informar de la mudanza.",
  ],
  endDirect: [
    "Confirm the last day on your account and where the final bill will go. Give a forwarding address only through a verified channel.",
    "Confirma el último día de tu cuenta y adónde llegará la última factura. Da tu dirección de reenvío solo por un medio verificado.",
  ],
  startDirect: [
    "Ask the provider to confirm the start day in writing. Check the first bill against that day.",
    "Pide al proveedor que confirme por escrito el día de inicio. Compara esa fecha con la primera factura.",
  ],
  othersAccount: [
    "Ask the account holder how your share is calculated and for which days. Leave changes to their account to them.",
    "Pregunta al titular cómo se calcula tu parte y por qué días. Deja que esa persona haga los cambios en su cuenta.",
  ],
  findPayer: [
    "Check the lease or agreement before opening or closing anything. Who handles the account, and who pays?",
    "Revisa el contrato antes de abrir o cerrar una cuenta. ¿Quién la gestiona y quién paga?",
  ],
  verifyWater: [
    "Check each service separately with the property manager or a recent bill. Ask which charges are included and how to confirm your dates.",
    "Verifica cada servicio por separado con la administración o en una factura reciente. Pregunta qué cargos están incluidos y cómo confirmar tus fechas.",
  ],
  tenantWater: [
    "Only owners can open SPU residential water, sewer and waste accounts. If asked to open one, pause and check with SPU. Your lease may still assign charges to you.",
    "Solo los propietarios pueden abrir cuentas residenciales de agua, alcantarillado y residuos con SPU. Si te piden abrir una, consulta primero a SPU. El contrato puede asignarte cargos.",
  ],
  tenantOld: [
    "Ask the owner for an itemized final share and the dates covered. If you had online access, ask SPU about removing it.",
    "Pide al propietario el desglose de tu última parte y las fechas que cubre. Si tenías acceso en línea, pregunta a SPU cómo retirarlo.",
  ],
  tenantNew: [
    "Ask the owner to explain the bill split and request a copy for you from SPU.",
    "Pide al propietario que te explique el reparto de cargos y que solicite a SPU una copia para ti.",
  ],
  ownerWater: [
    "Confirm which SPU residential accounts you handle as owner. Check with the association if the building has a shared bill.",
    "Confirma qué cuentas residenciales de SPU gestionas como propietario. Consulta con la asociación si el edificio comparte la factura.",
  ],
  ownerOld: [
    "If ownership changes, confirm the effective day with SPU, any final reading and the forwarding address. If you still own the home, ask what needs updating.",
    "Si cambia la propiedad, confirma con SPU la fecha efectiva, la lectura final y la dirección de reenvío. Si sigues siendo titular de la propiedad, pregunta qué debes actualizar.",
  ],
  ownerNew: [
    "Confirm the opening or transfer day, any fees and the waste collection arrangements.",
    "Confirma la fecha de apertura o transferencia, los cargos y cómo se recogerán los residuos.",
  ],
  unsureWater: [
    "SPU residential water, sewer and waste accounts are opened by owners. Check with SPU and the property manager before making a change.",
    "Los propietarios abren las cuentas residenciales de agua, alcantarillado y residuos de SPU. Antes de cambiar algo, consulta con SPU y la administración.",
  ],
  otherWater: [
    "Ask each provider or manager who handles the account, which days you pay for and how the charges are split.",
    "Pregunta a cada proveedor o a la administración quién gestiona la cuenta, qué días te corresponden y cómo se dividen los cargos.",
  ],
  split: [
    "For services outside SPU, check directly with each provider.",
    "Para servicios ajenos a SPU, consulta directamente a cada proveedor.",
  ],
  proof: [
    "Request written confirmation of the dates. Keep it with your bills. Check gas, internet and any other service separately.",
    "Pide confirmación escrita de las fechas y guárdala con las facturas. Consulta aparte el gas, internet y los demás servicios.",
  ],
  cityHeading: ["Seattle contacts", "Contactos de Seattle"],
  disclaimer: [
    "Homer has not contacted a provider.",
    "Homer no se ha comunicado con ningún proveedor.",
  ],
  printSteps: ["Print this checklist", "Imprimir esta lista"],
  dateHeading: ["Utility date", "Fecha de servicios"],
  dateIntro: [
    "Choose the day responsibility changes at this home. It can differ from the truck date. For a separate service day, add an ordinary reminder.",
    "Elige el día en que cambia la responsabilidad en esta vivienda. Puede ser distinto del día del camión. Para otra fecha, añade un recordatorio aparte.",
  ],
  timing: [
    "Homer suggests starting 14 calendar days ahead. Check the provider's own deadlines now.",
    "Homer sugiere empezar 14 días naturales antes. Consulta ahora los plazos del proveedor.",
  ],
  fallback: [
    "Without a utility date, the early reminder uses the first planned truck day at this home, if known.",
    "Sin fecha de servicios, el aviso anticipado se basa en el primer día previsto del camión en esta vivienda, si se conoce.",
  ],
  dateSeparate: [
    "Homer keeps the home, day and earlier versions on your timeline. This reopens the utility check for this home. No answers go with it.",
    "Homer guarda la vivienda, la fecha y las versiones anteriores en tu cronología. Se reabre la revisión de servicios de esta vivienda. No se guardan tus respuestas.",
  ],
  conflict: [
    "There are competing dates. Check them on the timeline before editing.",
    "Hay fechas en conflicto. Revísalas en la cronología antes de editar.",
  ],
  previousDate: ["Current utility date", "Fecha de servicios actual"],
  day: ["Utility date to keep", "Fecha de servicios para guardar"],
  chooseDate: ["Choose a day", "Elegir el día"],
  editDate: ["Change the date", "Cambiar la fecha"],
  clearDate: ["Clear", "Borrar"],
  reviewDate: ["Review date", "Revisar fecha"],
  reminder: ["Suggested start", "Inicio sugerido"],
  startNow: ["Start now", "Empieza ahora"],
  loadDay: ["First pickup day", "Primer día de recogida"],
  unloadDay: ["First delivery day", "Primer día de entrega"],
  saveDay: ["Save date to timeline", "Guardar en la cronología"],
  beginDay: ["Add a utility date", "Añadir fecha de servicios"],
  back: ["Back", "Volver"],
  saved: [
    "Utility date saved. Check the service with the provider.",
    "Fecha guardada. Confirma el servicio con el proveedor.",
  ],
  saveCopy: [
    "Save a new copy to keep this change.",
    "Guarda una copia nueva para conservar este cambio.",
  ],
  invalid: [
    "Choose a different, real date from 1900 to 2199.",
    "Elige una fecha válida distinta entre 1900 y 2199.",
  ],
  failure: [
    "Couldn’t save this reminder. Check the timeline before trying again.",
    "No se pudo guardar este recordatorio. Revisa la cronología antes de volver a intentarlo.",
  ],
  stale: [
    "This plan changed. Open the latest timeline first.",
    "El plan cambió. Abre la cronología actualizada.",
  ],
};

export const rules = [
  [{ home: "old" }, "ask", "askOld"],
  [{ home: "new" }, "ask", "askNew"],
  [{ electric: "unsure" }, "power", "verifyPower"],
  [{ electric: "cityLight" }, "power", "reportPower"],
  [{ electric: "another" }, "power", "otherPower"],
  [{ payer: "direct", home: "old" }, "power", "endDirect"],
  [{ payer: "direct", home: "new" }, "power", "startDirect"],
  [{ payer: "shared" }, "power", "othersAccount"],
  [{ payer: "unsure" }, "power", "findPayer"],
  [{ water: "unsure" }, "water", "verifyWater"],
  [{ water: "another" }, "water", "otherWater"],
  [{ water: "spu", role: "renter" }, "water", "tenantWater"],
  [{ water: "spu", role: "renter", home: "old" }, "water", "tenantOld"],
  [{ water: "spu", role: "renter", home: "new" }, "water", "tenantNew"],
  [{ water: "spu", role: "owner" }, "water", "ownerWater"],
  [{ water: "spu", role: "owner", home: "old" }, "water", "ownerOld"],
  [{ water: "spu", role: "owner", home: "new" }, "water", "ownerNew"],
  [{ water: "spu", role: "unsure" }, "water", "unsureWater"],
  [{ water: "spu" }, "water", "split"],
  [{ electric: "cityLight" }, "links", "electricitySource"],
  [{ water: "spu" }, "links", "ownerSource"],
];
export const cityLinks = ["movingSource", "cityPortal"];
export function plan(answers) {
  const result = { ask: [], power: [], water: [], links: [] };
  for (const [condition, section, word] of rules) {
    if (Object.entries(condition).every(([key, value]) => answers[key] === value))
      result[section].push(word);
  }
  if (result.links.length) result.links.push(...cityLinks);
  return result;
}
export function text(lang) {
  return Object.fromEntries(
    Object.entries(words).map(([k, pair]) => [k, pair[lang === "es" ? 1 : 0]]),
  );
}
