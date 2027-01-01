import * as Listing from "./listing.mjs";

// Public, temporary worksheet. No book, network, storage or contact dependency.
// Keep both editions in sync with kit/make-identity.mjs and mover-identity.json.
export const sites = {
  waList: "https://www.utc.wa.gov/companies?exposed_select_industry=568&page=0",
  waHelp: "https://www.utc.wa.gov/hiring-mover",
  federalList: "https://www.fmcsa.dot.gov/protect-your-move/search-mover",
  federalHelp: "https://www.fmcsa.dot.gov/protect-your-move/faq",
  federalFlags: "https://www.fmcsa.dot.gov/protect-your-move/red-flags",
};
export const words = {
  title: ["Check a mover", "Verificar una empresa de mudanzas"],
  agency: ["Find the right record", "Busca el registro correcto"],
  compare: ["Compare the details", "Compara los datos"],
  call: ["Call the office", "Llama a la oficina"],
  follow: ["What to check next", "Qué falta por verificar"],
  another: ["Start over", "Empezar de nuevo"],
  close: ["Close and clear", "Cerrar y borrar"],
  back: ["Back", "Atrás"],
  next: ["Continue", "Continuar"],
  review: ["Review", "Revisar"],
  intro: [
    "Before sending a deposit, check who made the offer. Someone can copy a real company’s name and registration.",
    "Antes de enviar un depósito, verifica quién hizo la oferta. Alguien podría copiar el nombre y el registro de una empresa real.",
  ],
  privacy: [
    "This check stays here. Homer clears it when you close it. Agency links open outside the check without your entries.",
    "Los datos se quedan aquí. Homer los borra cuando cierras esta consulta. Los enlaces oficiales se abren aparte sin tus datos.",
  ],
  signs: ["Warning signs before you pay", "Señales de alerta antes de pagar"],
  officeFlag: [
    "No name on the call or street address on the website?",
    "¿Contestan sin identificarse o falta la dirección en su página?",
  ],
  officeAsk: [
    "Ask the regulator to confirm the carrier’s name, office address and phone.",
    "Pide al organismo regulador que confirme el nombre, la dirección y el teléfono del transportista.",
  ],
  priceFlag: ["A price without seeing your things?", "¿Te dieron un precio sin ver tus cosas?"],
  priceAsk: [
    "Ask for a written estimate listing services and charges, and the consumer guides for your trip. Don’t sign blank forms.",
    "Pide un presupuesto con los servicios y cargos por escrito y las guías para consumidores que te correspondan. No firmes en blanco.",
  ],
  advanceFlag: ["Cash or a large deposit now?", "¿Exigen efectivo o un anticipo grande ahora?"],
  advanceAsk: [
    "Pause. Ask the office to confirm who gets paid and the refund terms in writing.",
    "Haz una pausa. Pide a la oficina que confirme por escrito quién cobra y cómo funcionan los reembolsos.",
  ],
  insuranceFlag: ["“Everything is covered”?", "¿Dicen que «el seguro cubre todo»?"],
  insuranceAsk: [
    "Ask for the limits, exclusions and claim instructions in writing.",
    "Pide por escrito los límites, las exclusiones y los pasos para presentar un reclamo.",
  ],
  federalFlags: [
    "FMCSA · Warning signs between states",
    "FMCSA · Señales de alerta en mudanzas entre estados (en inglés)",
  ],
  route: ["Where will the goods travel?", "¿Por dónde irán tus pertenencias?"],
  unknown: ["Not sure", "No lo sé"],
  wa: ["Entirely within Washington", "Solo en el estado de Washington"],
  us: ["Between US states", "Entre estados de EE. UU."],
  other: ["Other route or service", "Otra ruta u otro servicio"],
  role: ["What does the offer say this company does?", "Según la oferta, ¿qué hace esta empresa?"],
  carrier: ["Moves the goods (carrier)", "Hace el traslado (transportista)"],
  broker: ["Arranges the move (broker)", "Organiza el traslado (intermediario)"],
  guidance: [
    "Consider the whole shipment, including storage and later trips. For rentals, labor only, other routes or doubt about coverage, ask the relevant state transportation or consumer protection office which rules apply.",
    "Ten en cuenta todo el traslado, incluido el almacenamiento y los viajes posteriores. Si es un alquiler, solo mano de obra u otra ruta, o si tienes dudas, consulta a la oficina estatal de transporte o protección al consumidor.",
  ],
  useWA: [
    "For a household move entirely within Washington, find the company through Washington UTC. Open the company detail and look for Household Goods Carriers (207) under Permits. Check the permit itself, even if the account says Active.",
    "Para una mudanza doméstica solo en Washington, busca la empresa en Washington UTC. En la ficha, busca Household Goods Carriers (207) en Permits. Verifica el permiso en sí, aunque la cuenta diga Active.",
  ],
  phoneWA: [
    "Call Washington UTC at 1-888-333-9882 to ask about the permit, any conditions and complaint history.",
    "Llama a Washington UTC al 1-888-333-9882 para preguntar por el permiso, sus condiciones y el historial de quejas.",
  ],
  useUS: [
    "For a household move between US states, use FMCSA’s mover search. Look up each USDOT number. Check the business type, current authority for this service, phone and complaint history.",
    "Para una mudanza doméstica entre estados, usa el buscador de FMCSA. Busca cada número USDOT. Verifica el tipo de empresa, la autorización vigente para este servicio, el teléfono y el historial de quejas.",
  ],
  separate: [
    "Check one company at a time. Use Start over for a different offer or to check the actual carrier separately. Changing the route or role clears the details.",
    "Verifica una empresa a la vez. Usa Empezar de nuevo para otra oferta o para verificar por separado al transportista. Cambiar la ruta o la función borra los datos.",
  ],
  independent: [
    "Go straight to the regulator. Avoid links, screenshots and phone numbers supplied by the seller.",
    "Consulta directamente al organismo regulador. Evita enlaces, capturas y teléfonos que te dé quien vende el servicio.",
  ],
  waList: ["Washington UTC · Company directory", "Washington UTC · Directorio de empresas"],
  waHelp: ["Washington UTC · Hiring advice", "Washington UTC · Consejos para contratar"],
  federalList: ["FMCSA · Search for a mover", "FMCSA · Buscar una empresa"],
  federalHelp: ["FMCSA · Movers and brokers", "FMCSA · Transportistas e intermediarios"],
  external: ["opens separately", "se abre aparte"],
  optional: [
    "Use the legal names and business numbers. Leave anything you don’t know blank. Skip personal details.",
    "Usa los nombres legales y los números de la empresa. Deja en blanco lo que no sepas. Omite los datos personales.",
  ],
  offer: ["On the offer", "En la oferta"],
  registry: ["In the regulator’s record", "En el registro oficial"],
  name: ["Legal name", "Nombre legal"],
  phone: ["US phone", "Teléfono de EE. UU."],
  permit: ["Permit (HG or THG)", "Permiso (HG o THG)"],
  dot: ["USDOT number", "Número USDOT"],

  pasteWA: ["Use a UTC listing", "Usar una ficha de UTC"],
  pasteUS: ["Use an FMCSA listing", "Usar una ficha de FMCSA"],
  selectWA: [
    "Open one company in the UTC directory. Copy the table text from “Basic Information” through the last row under “Permits / Industry”, including the headings.",
    "Abre una empresa en el directorio de UTC. Copia las tablas desde «Basic Information» hasta la última fila de «Permits / Industry», con los encabezados.",
  ],
  selectUS: [
    "Open one result in FMCSA’s mover search. Copy from the sentence with “(U.S. DOT#” through “Telephone”, including the headings.",
    "Abre un resultado en el buscador de mudanzas de FMCSA. Copia desde la frase que incluye «(U.S. DOT#» hasta «Telephone», con los encabezados.",
  ],
  recordHint: [
    "Use the English listing you opened yourself. A copy can be altered or out of date. Check it against the live page. Only the details below stay in this check.",
    "Usa la ficha en inglés que abriste por tu cuenta. La copia podría estar alterada o desactualizada. Cotéjala con la página oficial. En esta consulta solo quedan los datos que se muestran abajo.",
  ],
  target: ["Paste the listing here", "Pega aquí la ficha"],
  preview: ["Check these copied details", "Revisa estos datos de la copia"],
  useListing: [
    "Use the copy for blank fields below",
    "Usar la copia para los campos vacíos de abajo",
  ],
  forgetListing: ["Remove copy", "Quitar copia"],
  dataDay: ["Date on copied data", "Fecha de los datos copiados"],
  dataCurrent: [
    "The record may have changed. Check current authority for this job directly with FMCSA.",
    "El registro puede haber cambiado. Confirma con FMCSA la autorización vigente para este trabajo.",
  ],
  dataFuture: [
    "This date is later than today on this device. Check the clock and the original FMCSA record before relying on the copy.",
    "La fecha es posterior al día de hoy en este dispositivo. Revisa el reloj y el registro original de FMCSA antes de confiar en la copia.",
  ],
  dataMissing: [
    "This copy has no date for the data. Ask FMCSA when it was updated and check current authority.",
    "La copia no incluye la fecha de los datos. Pregunta a FMCSA cuándo se actualizaron y confirma la autorización vigente.",
  ],
  dataInvalid: [
    "The copied date is not a calendar day. Check the original FMCSA record. You can’t fill blanks from this copy.",
    "La fecha copiada no existe en el calendario. Revisa el registro original de FMCSA. No puedes llenar los campos con esta copia.",
  ],
  several: ["More than one 207 permit row", "Hay varias filas de permisos 207"],
  severalIntro: [
    "Compare the full permit on the paperwork. The prefix and every zero matter. Nothing was filled in.",
    "Compara el permiso completo del documento. Importan el prefijo y cada cero. No se llenó ningún campo.",
  ],
  severalHeading: [
    "From your copy · number, status and term",
    "De tu copia · número, estado y plazo",
  ],
  severalPaper: [
    "Check the document for an HG, THG or CC number. A UTC ID, UBI or USDOT is a different number.",
    "Busca en el documento un número HG, THG o CC. El UTC ID, el UBI o el USDOT son números distintos.",
  ],
  severalAbsent: [
    "No row here has that exact number. Check the company and the full number on the original page.",
    "Ninguna fila tiene ese número exacto. Verifica la empresa y el número completo en la página oficial.",
  ],
  severalConflict: [
    "That number appears more than once. Ask UTC about each row before relying on either status.",
    "Ese número aparece más de una vez. Consulta cada fila con UTC antes de confiar en un estado.",
  ],
  severalRestricted: [
    "The paperwork points to a row that does not say Active. Another row cannot answer for it.",
    "El documento corresponde a una fila que no dice Active (activo). El estado de otra fila no se aplica.",
  ],
  severalFound: [
    "One row has that number. The copy cannot confirm who contacted you or whether the permit covers this job.",
    "Una fila tiene ese número. La copia no confirma quién te contactó ni si el permiso cubre este trabajo.",
  ],
  severalAsk: [
    "Before paying or handing over goods, ask UTC directly. “Does this exact permit cover this legal name, carrier, service and move date?”",
    "Antes de pagar o entregar tus cosas, pregunta directamente a UTC. «¿Este permiso cubre esta razón social, este transportista, este servicio y la fecha de mi mudanza?»",
  ],
  severalPending: [
    "More than one 207 row needs review. Check the complete permit and dates directly with UTC before paying or handing over goods.",
    "Hay varias filas 207 por revisar. Confirma el permiso completo y las fechas directamente con UTC antes de pagar o entregar tus cosas.",
  ],
  writtenMark: ["Number on paperwork", "Número del documento"],
  noListing: [
    "Couldn’t separate one complete listing. Recheck the name, phone, number and authority on the official page. Enter the details by hand or paste again.",
    "No se pudo leer una sola ficha completa. Revisa el nombre, teléfono, número y autorización en la página oficial. Escribe los datos a mano o vuelve a pegarlos.",
  ],
  permitText: ["Household goods permit · 207", "Permiso de mudanzas · 207"],
  carrierText: [
    "Text mentions authority to transport",
    "El texto menciona autorización para transportar",
  ],
  brokerText: [
    "Text mentions authority to arrange the move",
    "El texto menciona autorización para organizar la mudanza",
  ],
  mixedText: [
    "Text mentions transport or arranging a move",
    "El texto menciona transportar u organizar la mudanza",
  ],
  negativeText: [
    "Text says the company lacks authority",
    "El texto indica que la empresa carece de autorización",
  ],
  noOffice: [
    "No single office number to use. Check the phone yourself.",
    "No se pudo obtener un solo teléfono de la oficina. Compruébalo por tu cuenta.",
  ],
  inactiveAccount: [
    "The copied UTC account is not marked active. Check the company and permit with UTC.",
    "La cuenta de UTC de la copia no figura como activa. Verifica la empresa y el permiso con UTC.",
  ],
  listingBlock: [
    "The copied text indicates a restriction or lack of authority. Contact the regulator before paying or handing over goods.",
    "El texto copiado indica una restricción o falta de autorización. Consulta al organismo antes de pagar o entregar tus cosas.",
  ],
  listingDispute: [
    "The copy and the other details disagree. Recheck the legal name, number and phone on the official page.",
    "La copia y los demás datos se contradicen. Vuelve a revisar el nombre legal, el número de registro y el teléfono en la página oficial.",
  ],
  listingRole: [
    "The copied description and the role you entered differ. Confirm who will move your goods and who can arrange the move.",
    "La descripción copiada y la función que indicaste difieren. Confirma quién transportará tus cosas y quién puede organizar la mudanza.",
  ],
  checkScope: [
    "The copied statement leaves the role open. Confirm the specific authority for this job with FMCSA.",
    "El texto copiado no aclara la función. Confirma con FMCSA la autorización específica para este trabajo.",
  ],
  unused: [
    "The copy did not fill any blanks. Check each entry on the official page.",
    "La copia no completó campos vacíos. Revisa cada dato en la página oficial.",
  ],
  oneLine: [
    "Paste one complete field at a time, without line breaks. Check the original.",
    "Pega un solo dato completo a la vez, sin saltos de línea. Revisa el original.",
  ],
  row: ["Optional UTC permit row", "Fila del permiso de UTC (opcional)"],
  rowHint: [
    "Paste just the 207 row. Homer can read the permit if you leave that field blank. A pasted row only gives you details to check.",
    "Pega solo la fila 207. Si dejas en blanco el campo del permiso, Homer puede leerlo de la fila. Comprueba los datos de la fila por tu cuenta.",
  ],
  pasted: ["From your paste", "Del texto que pegaste"],
  active: ["Active", "Activo"],
  inactive: ["Inactive", "Inactivo"],
  canceled: ["Canceled", "Cancelado"],
  revoked: ["Revoked", "Revocado"],
  suspended: ["Suspended", "Suspendido"],
  permanent: ["Permanent", "Permanente"],
  temporary: ["Temporary", "Temporal"],
  invalidRow: [
    "Couldn’t read a single permit row. Check it on the UTC site and enter the permit by hand.",
    "No se pudo leer una sola fila del permiso. Verifícala en el sitio de UTC y escribe el permiso a mano.",
  ],
  changed: [
    "The details changed. Check the source and repeat the call for this offer.",
    "Los datos cambiaron. Verifica la fuente y repite la llamada para esta oferta.",
  ],
  source: ["I checked the regulator’s record myself", "Consulté el registro oficial por mi cuenta"],
  authority: ["What did the regulator confirm?", "¿Qué confirmó el organismo regulador?"],
  carrierActive: ["Current authority as a carrier", "Autorización vigente como transportista"],
  brokerActive: ["Current authority as a broker", "Autorización vigente como intermediario"],
  restricted: ["Restricted, inactive or denied", "Restringida, inactiva o denegada"],
  complaints: ["Complaint history", "Historial de quejas"],
  open: ["Not checked yet", "Aún sin verificar"],
  checked: ["I reviewed it", "Lo revisé"],
  concern: ["I have a concern", "Hay algo que me preocupa"],
  script: [
    "“I received an estimate in your company’s name. Did your office issue it? Are you the carrier or a broker? Who will pick up and deliver? Who should receive payment and how? Can you confirm this in writing?”",
    "«Recibí un presupuesto a nombre de su empresa. ¿Lo emitió su oficina? ¿Son transportistas o intermediarios? ¿Quién recogerá y entregará mis cosas? ¿A quién se le paga y cómo? ¿Me lo confirman por escrito?»",
  ],
  safeCall: [
    "Dial the office number you found through the regulator. If it’s missing, ask the regulator for help. Don’t share codes or payment details.",
    "Marca el teléfono de la oficina que encontraste a través del organismo regulador. Si falta, pide ayuda al organismo. No compartas códigos ni datos de pago.",
  ],
  response: ["What did that office confirm?", "¿Qué confirmó esa oficina?"],
  waiting: ["No answer or incomplete", "Sin respuesta o respuesta parcial"],
  confirmed: ["Estimate, crew and payee", "Presupuesto, equipo y destinatario del pago"],
  denied: ["They disputed a detail", "Negaron algún dato"],
  pause: ["Pause before paying", "Espera antes de pagar"],
  questions: ["Still to confirm", "Falta confirmar"],
  pairHeading: ["Details you compared", "Datos que comparaste"],
  copyDiff: ["The copy conflicts", "La copia no coincide"],
  same: ["Entries agree", "Los datos coinciden"],
  different: ["Entries differ", "Los datos difieren"],
  missing: ["Incomplete", "Faltan datos"],
  invalid: ["Check the format", "Revisa el formato"],
  denial: [
    "The office disputed the offer, crew or payee. Keep the messages and ask the regulator for help before sending money or handing over goods.",
    "La oficina negó algún dato de la oferta, el equipo o el pago. Guarda los mensajes y pide ayuda al organismo regulador antes de pagar o entregar tus cosas.",
  ],
  block: [
    "You noted a restriction or inactive status. Ask the regulator whether this company may do this job on your dates.",
    "Anotaste una restricción o un estado inactivo. Pregunta al organismo si la empresa puede hacer este trabajo en tus fechas.",
  ],
  mismatch: [
    "The roles differ. Get each company’s role and authority in writing before handing over goods.",
    "Las funciones difieren. Pide por escrito la función y autorización de cada empresa antes de entregar tus cosas.",
  ],
  rowDispute: [
    "The pasted permit conflicts with another entry. Reopen the UTC permit and check the company, number and role.",
    "El permiso pegado contradice otro dato. Vuelve a consultar el permiso de UTC y verifica la empresa, el número y la función.",
  ],
  prior: [
    "An earlier answer raised a concern. A change here cannot resolve it. Check the original with the regulator.",
    "Una respuesta anterior indicó un problema. Cambiar los datos aquí no lo resuelve. Revisa el original con el organismo regulador.",
  ],
  nameDiff: [
    "The names differ. Ask the regulator to connect any trade name to the legal company.",
    "Los nombres difieren. Pide al organismo que confirme la relación entre el nombre comercial y el nombre legal.",
  ],
  numberDiff: [
    "The identifiers differ. Look up each number and ask who is responsible for your move.",
    "Los números de registro difieren. Busca cada uno y pregunta quién responde por tu mudanza.",
  ],
  phoneDiff: [
    "The phones differ. Call only the independently listed office and ask about the offer.",
    "Los teléfonos difieren. Llama solo a la oficina que verificaste por tu cuenta y pregunta por la oferta.",
  ],
  complaintIssue: [
    "Ask the regulator about the complaints that concerned you and how they were handled.",
    "Pregunta al organismo por las quejas que te preocupan y cómo se atendieron.",
  ],
  needRoute: [
    "Ask which agency covers the entire service before relying on a registration.",
    "Averigua qué organismo supervisa todo el servicio antes de confiar en un registro.",
  ],
  needRole: [
    "Ask who arranges the move and who will physically transport the goods.",
    "Pregunta quién organiza la mudanza y quién transportará tus cosas.",
  ],
  needCarrier: [
    "Ask for the carrier’s legal name and number. Check that carrier separately before pickup.",
    "Pide el nombre legal y el número del transportista. Verifícalo por separado antes de la recogida.",
  ],
  needSource: [
    "Find the record directly through the regulator and compare it with the original offer.",
    "Consulta el registro directamente con el organismo y compáralo con la oferta original.",
  ],
  needTerm: [
    "The row says Temporary. Confirm the dates, scope and conditions directly with UTC.",
    "La fila dice Temporary (temporal). Confirma las fechas, el alcance y las condiciones con UTC.",
  ],
  needName: [
    "Check both full legal names including suffixes. Compare unusual lettering manually.",
    "Verifica ambos nombres legales completos, incluidos los sufijos. Revisa a mano las letras poco comunes.",
  ],
  needPermit: [
    "Check both HG or THG permits, including zeros. A UTC account or UBI alone won’t do.",
    "Verifica los dos permisos HG o THG, incluidos los ceros. Un número de cuenta de UTC o UBI por sí solo no basta.",
  ],
  needDOT: [
    "Compare the USDOT numbers directly. An MC number is a different identifier.",
    "Compara los números USDOT directamente. Un número MC es un identificador distinto.",
  ],
  needPhone: [
    "Compare both US numbers without extensions. Ask the regulator if the phone is missing.",
    "Compara ambos teléfonos de EE. UU. sin extensiones. Si falta el teléfono, consulta al organismo.",
  ],
  needAuthority: [
    "Ask the regulator about current authority for this role and route. A number alone cannot establish it.",
    "Pregunta al organismo por la autorización vigente para esta función y ruta. El número por sí solo no la demuestra.",
  ],
  needHistory: [
    "Check complaint history with the regulator before deciding.",
    "Consulta el historial de quejas con el organismo antes de decidir.",
  ],
  needCall: [
    "Use the independent office number to confirm the estimate, who will come and who gets paid.",
    "Usa el teléfono que verificaste por tu cuenta para confirmar el presupuesto, quién vendrá y a quién se le paga.",
  ],
  reminder: [
    "Matching details cannot prove who contacted you. Recheck any change of crew or payee. Keep written terms and receipts.",
    "Aunque los datos coincidan, no prueban quién te contactó. Vuelve a verificar cualquier cambio de equipo o destinatario del pago. Guarda el acuerdo escrito y los recibos.",
  ],
};

export const choices = {
  route: ["unknown", "wa", "us", "other"],
  role: ["unknown", "carrier", "broker"],
  authority: ["unknown", "carrierActive", "brokerActive", "restricted"],
  complaints: ["open", "checked", "concern"],
  response: ["waiting", "confirmed", "denied"],
};
export const detailFields = [
  "offerName",
  "offerNumber",
  "offerPhone",
  "registryName",
  "registryNumber",
  "registryPhone",
  "row",
];
export function blank() {
  return {
    route: "unknown",
    role: "unknown",
    ...Object.fromEntries(detailFields.map((key) => [key, ""])),
    source: false,
    authority: "unknown",
    complaints: "open",
    response: "waiting",
    changed: false,
    prior: false,
    listing: null,
    multiple: null,
    pasted: false,
    usingListing: false,
  };
}

function concerns(d) {
  const current = [];
  if (d.multiple) current.push("severalPending");
  if (d.response === "denied") current.push("denial");
  if (d.complaints === "concern") current.push("complaints");
  if (d.authority === "restricted") current.push("restricted");
  if (d.route === "wa" && permitRow(d.row)?.active === false) current.push("waRestriction");
  if (
    (d.role === "carrier" && d.authority === "brokerActive") ||
    (d.role === "broker" && d.authority === "carrierActive")
  )
    current.push("role");
  for (const issue of listingIssues(d)) {
    if (
      issue !== "listingDispute" ||
      d.source ||
      d.authority !== "unknown" ||
      d.response !== "waiting"
    )
      current.push(issue);
  }
  return current;
}
// Remember a finding when it disappears, even if another one is still visible.
// Merely reviewing an unchanged, visible warning adds no second warning.
function keepHistory(d, next) {
  const current = concerns(next);
  next.prior = d.prior || concerns(d).some((key) => !current.includes(key));
  return next;
}
function reset(d) {
  return {
    ...blank(),
    route: d.route,
    role: d.role,
    prior: d.prior,
    changed:
      d.changed ||
      d.source ||
      d.authority !== "unknown" ||
      d.complaints !== "open" ||
      d.response !== "waiting",
  };
}
// A revision to the source or the compared details invalidates earlier answers.
// An explicit denial stays visible, even after correcting a transcription.
export function change(d, key, value) {
  if (Object.hasOwn(choices, key)) {
    if (!choices[key].includes(value)) return d;
  } else if (key === "source") {
    if (typeof value !== "boolean") return d;
  } else if (!detailFields.includes(key) || typeof value !== "string") return d;
  if (value === d[key]) return d;
  if (key === "route" || key === "role") return keepHistory(d, { ...reset(d), [key]: value });
  if (detailFields.includes(key) || key === "source") {
    const next = freshReview(d);
    next[key] = value;
    if (key === "source" && value) {
      next.changed = false;
      if (d.response === "denied") next.response = "denied";
      if (d.complaints === "concern") next.complaints = "concern";
      if (d.authority === "restricted") next.authority = "restricted";
    }
    return keepHistory(d, next);
  }
  const updated = { ...d, [key]: value };
  if (key === "authority" && d.response !== "waiting") {
    updated.response = "waiting";
    updated.changed = d.response !== "waiting" || d.changed;
    if (d.response === "denied") updated.prior = true;
  }
  if (key === "response" && value !== "waiting" && d.source) updated.changed = false;
  return keepHistory(d, updated);
}
export const patterns = {
  rawName: "^[A-Za-zÀ-ÖØ-öø-ÿ0-9 ,.&’'()–\u0300-\u036f-]+$",
  name: "^[A-Za-zÀ-ÖØ-öø-ÿ0-9 ,.&’'()–-]+$",
  letter: "[A-Za-zÀ-ÖØ-öø-ÿ]",
  domain: "(?:www\\.|\\.(?:com|net|org|gov|io|us|co|biz|info|app|me|tv|xyz)(?:[^a-z]|$))",
  wa: "^(T?HG)[ -]?#?([0-9]{3,12})$",
  us: "^(?:(?:US ?)?DOT[ ]?#?[ ]?)?([0-9]{1,10})$",
  phone:
    "^(?:\\+?1[ .-]?)?(?:\\(([2-9][0-9]{2})\\) ?|([2-9][0-9]{2})[ .-]?)([2-9][0-9]{2})[ .-]?([0-9]{4})$",
  row: "^207 HOUSEHOLD GOODS CARRIERS (ACTIVE|CANCELED|CANCELLED|INACTIVE|REVOKED|SUSPENDED) (?:[0-9]{1,10} )?(T?HG[0-9]{3,12}) (PERMANENT|TEMPORARY)$",
};
function clean(value) {
  return value
    .normalize("NFC")
    .replace(/^ +| +$/g, "")
    .replace(/ +/g, " ");
}
export function canonical(key, raw) {
  if (typeof raw !== "string" || raw.length > 256 || /[\p{Cc}\p{Cf}\p{Zl}\p{Zp}]/u.test(raw))
    return null;
  const s = clean(raw);
  if (!s) return "";
  if (key === "name") {
    if (
      !new RegExp(patterns.rawName).test(raw) ||
      !new RegExp(patterns.name).test(s) ||
      !new RegExp(patterns.letter).test(s) ||
      new RegExp(patterns.domain).test(s.toLowerCase())
    )
      return null;
    return s.toLowerCase();
  }
  if (/[^ -~]/.test(raw)) return null;
  const groups = new RegExp(patterns[key]).exec(s.toUpperCase());
  if (!groups) return null;
  if (key === "phone") return (groups[1] || groups[2]) + groups[3] + groups[4];
  if (!/[1-9]/.test(groups.at(-1))) return null;
  return groups.slice(1).join("");
}
export function permitRow(raw) {
  if (typeof raw !== "string" || raw.length > 400 || /[^\t -~]/.test(raw)) return null;
  let line = clean(raw);
  const sep = line.includes("|") ? "|" : line.includes("\t") ? "\t" : null;
  if (sep) {
    const columns = line.split(sep).map(clean);
    if (
      columns.length !== 6 ||
      columns[0] !== "207" ||
      columns[1].toUpperCase() !== "HOUSEHOLD GOODS CARRIERS" ||
      !/^[0-9]{0,10}$/.test(columns[3]) ||
      [2, 4, 5].some((i) => !columns[i] || columns[i].includes(" "))
    )
      return null;
    line = clean(columns.join(" "));
  }
  const row = new RegExp(patterns.row).exec(line.toUpperCase());
  if (!row || !/[1-9]/.test(row[2])) return null;
  return {
    active: row[1] === "ACTIVE",
    status: row[1] === "CANCELLED" ? "canceled" : row[1].toLowerCase(),
    permit: row[2],
    temporary: row[3] === "TEMPORARY",
  };
}
function comparison(key, fromOffer, fromRegistry) {
  const a = canonical(key, fromOffer),
    b = canonical(key, fromRegistry);
  if (a === null || b === null) return "invalid";
  if (!a || !b) return "missing";
  return a === b ? "same" : "different";
}

// Never write a pasted value to a manual field. Removal, replacement or a
// route change cannot leave the last company's details in a later comparison.
export function readListing(route, raw) {
  return selectListing(route, raw)?.record ?? null;
}
export function selectListing(route, raw) {
  return Listing.select(route, raw, canonical, permitRow);
}
export const comparePermits = Listing.comparePermits;
export const dataDate = Listing.dataDate;
export function displayAlert(d, key) {
  return d.multiple && key === "noListing" ? "severalPending" : key;
}
function freshReview(d) {
  const next = reset(d);
  for (const field of detailFields) next[field] = d[field];
  next.listing = d.listing;
  next.multiple = d.multiple;
  next.pasted = d.pasted;
  next.usingListing = d.usingListing;
  return next;
}
export function paste(d, raw) {
  if (d.route !== "wa" && d.route !== "us") return d;
  const next = freshReview(d);
  const selection = selectListing(d.route, raw);
  next.listing = selection?.record ?? null;
  next.multiple = selection?.multiple ?? null;
  next.pasted = true;
  next.usingListing = false;
  return keepHistory(d, next);
}
export function removeListing(d) {
  if (!d.pasted) return d;
  return keepHistory(d, {
    ...freshReview(d),
    pasted: false,
    listing: null,
    multiple: null,
    usingListing: false,
  });
}
export function useListing(d, on) {
  if (
    !d.listing ||
    d.listing.stamp?.kind === "impossible" ||
    typeof on !== "boolean" ||
    d.usingListing === on
  )
    return d;
  return keepHistory(d, { ...freshReview(d), usingListing: on });
}
export function fromListing(d, field) {
  // Use only valid, empty entries. Invalid transcriptions still need a check.
  if (
    !d.listing ||
    d.listing.stamp?.kind === "impossible" ||
    !d.usingListing ||
    !/^ *$/.test(d[field])
  )
    return "";
  if (field === "registryName") return d.listing.name;
  if (field === "registryPhone") return d.listing.phone ?? "";
  if (field === "registryNumber" && !(d.route === "wa" && permitRow(d.row)))
    return d.listing.number;
  return "";
}
export function copyConflicts(d) {
  const copy = d.listing,
    keys = new Set();
  if (!copy) return keys;
  const row = d.route === "wa" ? permitRow(d.row) : null;
  function differs(type, raw, value) {
    return value && /[^ ]/.test(raw) && canonical(type, raw) !== canonical(type, value);
  }
  if (
    d.route === "wa" &&
    row &&
    (row.permit !== copy.number ||
      row.status !== copy.permit?.status ||
      row.temporary !== copy.permit?.temporary)
  )
    keys.add("permit");
  for (const [key, suffix, candidate] of [
    ["name", "Name", copy.name],
    [d.route, "Number", copy.number],
    ["phone", "Phone", copy.phone],
  ]) {
    if (
      differs(key, d[`registry${suffix}`], candidate) ||
      (!d.usingListing && differs(key, d[`offer${suffix}`], candidate))
    )
      keys.add(key === "wa" ? "permit" : key === "us" ? "dot" : key);
  }
  return keys;
}
export function listingIssues(d) {
  const l = d.listing;
  if (!l) return [];
  const alerts = [];
  if (l.kind === "negativeText" || l.permit?.active === false) alerts.push("listingBlock");
  if (l.accountInactive) alerts.push("inactiveAccount");
  if (l.stamp?.kind === "impossible") alerts.push("dataInvalid");
  if (
    ((l.kind === "carrierText" || l.kind === "permitText") &&
      (d.role === "broker" || d.authority === "brokerActive")) ||
    (l.kind === "brokerText" && (d.role === "carrier" || d.authority === "carrierActive"))
  )
    alerts.push("listingRole");
  if (copyConflicts(d).size) alerts.push("listingDispute");
  return alerts;
}

export function previewIssues(d) {
  if (!d.listing) return [];
  const findings = listingIssues({ ...d, usingListing: true });
  const keys = [
    ["name", d.offerName, d.listing.name, "nameDiff"],
    [d.route, d.offerNumber, d.listing.number, "numberDiff"],
    ["phone", d.offerPhone, d.listing.phone, "phoneDiff"],
  ];
  for (const [key, typed, copy, issue] of keys) {
    if (copy && comparison(key, typed, copy) === "different") findings.push(issue);
  }
  return findings;
}

export function report(d) {
  const wa = d.route === "wa",
    federal = d.route === "us";
  const row = wa ? permitRow(d.row) : null;
  const manual = wa ? canonical("wa", d.registryNumber) : "";
  const pairs = {
    name: comparison("name", d.offerName, fromListing(d, "registryName") || d.registryName),
  };
  if (wa || federal) {
    pairs[wa ? "permit" : "dot"] = comparison(
      d.route,
      d.offerNumber,
      row && manual === "" ? row.permit : fromListing(d, "registryNumber") || d.registryNumber,
    );
  }
  pairs.phone = comparison(
    "phone",
    d.offerPhone,
    fromListing(d, "registryPhone") || d.registryPhone,
  );
  for (const key of copyConflicts(d)) if (pairs[key] === "same") pairs[key] = "copyDiff";
  const alerts = [],
    tasks = [];
  if (d.response === "denied") alerts.push("denial");
  if (d.authority === "restricted" || row?.active === false) alerts.push("block");
  if (
    (d.role === "carrier" && d.authority === "brokerActive") ||
    (d.role === "broker" && d.authority === "carrierActive")
  )
    alerts.push("mismatch");
  if (
    row &&
    ((manual && manual !== row.permit) ||
      d.authority === "brokerActive" ||
      (row.active && d.authority === "restricted") ||
      (!row.active && d.authority === "carrierActive"))
  )
    alerts.push("rowDispute");
  const issues = listingIssues(d);
  if (issues.includes("listingRole") && alerts.includes("mismatch"))
    alerts.splice(alerts.indexOf("mismatch"), 1);
  alerts.push(...issues);
  if (d.pasted && !d.listing) alerts.push("noListing");
  if (d.prior) alerts.push("prior");
  if (pairs.name === "different") alerts.push("nameDiff");
  if (pairs.permit === "different" || pairs.dot === "different") alerts.push("numberDiff");
  if (pairs.phone === "different") alerts.push("phoneDiff");
  if (d.complaints === "concern") alerts.push("complaintIssue");
  if (d.changed) tasks.push("changed");
  if (!wa && !federal) tasks.push("needRoute");
  if (d.role === "unknown") tasks.push("needRole");
  if (d.role === "broker" || d.authority === "brokerActive" || d.listing?.kind === "brokerText")
    tasks.push("needCarrier");
  if (!d.source) tasks.push("needSource");
  if (wa && /[^ \t]/.test(d.row) && !row) tasks.push("invalidRow");
  if (row?.temporary || d.listing?.permit?.temporary) tasks.push("needTerm");
  if (d.listing?.kind === "mixedText") tasks.push("checkScope");
  if (d.listing && !d.usingListing) tasks.push("unused");
  for (const [key, task] of Object.entries({
    name: "needName",
    permit: "needPermit",
    dot: "needDOT",
    phone: "needPhone",
  })) {
    if (["missing", "invalid"].includes(pairs[key])) tasks.push(task);
  }
  if (!d.source || d.authority === "unknown" || (wa && d.authority === "brokerActive"))
    tasks.push("needAuthority");
  if (!d.source || d.complaints === "open") tasks.push("needHistory");
  if (d.response !== "denied" && (!d.source || d.response === "waiting")) tasks.push("needCall");
  return { row, pairs, alerts, tasks };
}
